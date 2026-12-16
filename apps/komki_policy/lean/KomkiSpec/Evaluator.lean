import KomkiSpec.JVal

/-!
# The three-valued B.4 evaluator

Mirrors `KomkiPolicy.Evaluator` (CONTRACT.md § 3) on compiled expressions and
type-checked facts, the only inputs it ever sees after `Registry.compile/1`
and `Context.validate_snapshot/2`.
-/

namespace KomkiSpec

/-- The restricted policy language of B.4. -/
inductive Expr where
  | tt
  | ff
  | eq (field : String) (lit : JVal)
  | member (field : String) (lits : List JVal)
  | subset (field : String) (lits : List JVal)
  | atMost (field : String) (bound : Int)
  | all (cs : List Expr)
  | any (cs : List Expr)
  deriving Repr

/-- Reads a compiled expression. `none` for anything outside B.4, which
`Registry.compile/1` rejects. -/
def Expr.ofJVal : JVal → Option Expr
  | .bool true => some .tt
  | .bool false => some .ff
  | .obj [("eq", .arr [.str f, lit])] => some (.eq f lit)
  | .obj [("member", .arr [.str f, .arr lits])] => some (.member f lits)
  | .obj [("subset", .arr [.str f, .arr lits])] => some (.subset f lits)
  | .obj [("at_most", .arr [.str f, .int b])] => some (.atMost f b)
  | .obj [("all", .arr cs)] => (cs.mapM Expr.ofJVal).map .all
  | .obj [("any", .arr cs)] => (cs.mapM Expr.ofJVal).map .any
  | _ => none

/-- Referenced field names, in AST order (`Registry.expression_fact_refs/1`
sorts and deduplicates them). -/
def Expr.fields : Expr → List String
  | .tt | .ff => []
  | .eq f _ | .member f _ | .subset f _ | .atMost f _ => [f]
  | .all cs | .any cs => (cs.map Expr.fields).flatten

/-- The three verdicts of CONTRACT.md § 3, Elixir's `true | false | :unknown`.
`.true` is `Verdict.true`, not `Bool`'s `true`. -/
inductive Verdict where
  | true
  | false
  | unknown
  deriving DecidableEq, Repr

/-- Snapshot facts; `none` is a missing fact. -/
abbrev Facts := String → Option JVal

def ofBool : Bool → Verdict
  | true => .true
  | false => .false

/-- `all`: known `false` beats `unknown`; empty `all` is `true`. -/
def allVerdict (vs : List Verdict) : Verdict :=
  if vs = [] then .true
  else if Verdict.false ∈ vs then .false
  else if Verdict.unknown ∈ vs then .unknown
  else .true

/-- `any`: known `true` beats `unknown`; empty `any` is `false`. -/
def anyVerdict (vs : List Verdict) : Verdict :=
  if vs = [] then .false
  else if Verdict.true ∈ vs then .true
  else if Verdict.unknown ∈ vs then .unknown
  else .false

/-- `fact_value/2`: a missing fact is `unknown`, otherwise `k` decides. -/
def onFact (facts : Facts) (field : String) (k : JVal → Verdict) : Verdict :=
  match facts field with
  | none => .unknown
  | some v => k v

/-- Evaluation of a condition (CONTRACT.md § 3); a missing fact gives `unknown`.
A fact of the wrong type gives `false`; Elixir never sees one, because
`Context.validate_snapshot/2` type-checks every fact. -/
def eval (facts : Facts) : Expr → Verdict
  | .tt => .true
  | .ff => .false
  | .eq f lit => onFact facts f fun v => ofBool (v == lit)
  | .member f lits => onFact facts f fun v => ofBool (lits.contains v)
  | .subset f lits => onFact facts f fun
      | .arr xs => ofBool (xs.all lits.contains)
      | _ => .false
  | .atMost f bound => onFact facts f fun
      | .int i => ofBool (decide (i ≤ bound))
      | _ => .false
  | .all cs => allVerdict (cs.map (eval facts))
  | .any cs => anyVerdict (cs.map (eval facts))

/-- Information order: `v ⊑ w` when `w` knows at least what `v` knows.
`unknown` may become anything, a known verdict stays. -/
def Refines (v w : Verdict) : Prop := v = .unknown ∨ v = w

@[inherit_doc] scoped infix:50 " ⊑ " => Refines

/-- Information order on facts: `f ⊑ g` when `g` has every fact of `f`, with
the same value, and possibly more. -/
def Extends (f g : Facts) : Prop := ∀ k v, f k = some v → g k = some v

@[inherit_doc] scoped infix:50 " ⊑ " => Extends
-- `⊑` stands for both orders; Lean picks by type, so its operands need known types.

theorem onFact_mono {f g : Facts} (h : f ⊑ g) (field : String) (k : JVal → Verdict) :
    onFact f field k ⊑ onFact g field k := by
  unfold onFact
  cases hf : f field with
  | none => exact Or.inl rfl
  | some v => rw [h field v hf]; exact Or.inr rfl

section Connectives

variable {α : Type} {cs : List α} {p q : α → Verdict}

/-- Where `p` knows every child, `q` agrees with it. -/
theorem map_eq_of_known (h : ∀ c ∈ cs, p c ⊑ q c) (hk : Verdict.unknown ∉ cs.map p) :
    cs.map p = cs.map q :=
  List.map_congr_left fun c hc =>
    (h c hc).resolve_left fun hu => hk (List.mem_map.2 ⟨c, hc, hu⟩)

/-- A known child verdict of `p` is also a child verdict of `q`. -/
theorem mem_map_of_known {v : Verdict} (hv : v ≠ .unknown) (h : ∀ c ∈ cs, p c ⊑ q c)
    (hm : v ∈ cs.map p) : v ∈ cs.map q := by
  obtain ⟨c, hc, rfl⟩ := List.mem_map.1 hm
  exact List.mem_map.2 ⟨c, hc, ((h c hc).resolve_left hv).symm⟩

/-- `all` respects the information order. With every child known, both sides
see the same children. Otherwise the left side is `unknown`, unless a known
`false` decides both sides. -/
theorem allVerdict_mono (h : ∀ c ∈ cs, p c ⊑ q c) :
    allVerdict (cs.map p) ⊑ allVerdict (cs.map q) := by
  by_cases hu : Verdict.unknown ∈ cs.map p
  · by_cases hf : Verdict.false ∈ cs.map p
    · have hf' := mem_map_of_known (by decide) h hf
      right
      simp [allVerdict, hf, hf', List.ne_nil_of_mem hf, List.ne_nil_of_mem hf']
    · left
      simp [allVerdict, hf, hu, List.ne_nil_of_mem hu]
  · right
    rw [map_eq_of_known h hu]

/-- `any` respects the information order, as `all` does, with a known `true`
deciding both sides. -/
theorem anyVerdict_mono (h : ∀ c ∈ cs, p c ⊑ q c) :
    anyVerdict (cs.map p) ⊑ anyVerdict (cs.map q) := by
  by_cases hu : Verdict.unknown ∈ cs.map p
  · by_cases ht : Verdict.true ∈ cs.map p
    · have ht' := mem_map_of_known (by decide) h ht
      right
      simp [anyVerdict, ht, ht', List.ne_nil_of_mem ht, List.ne_nil_of_mem ht']
    · left
      simp [anyVerdict, ht, hu, List.ne_nil_of_mem hu]
  · right
    rw [map_eq_of_known h hu]

end Connectives

/-- More facts never flip a known verdict (R.5.2: a missing fact is not true). -/
theorem eval_mono {f g : Facts} (h : f ⊑ g) : ∀ e, eval f e ⊑ eval g e
  | .tt | .ff => by simp only [eval]; exact Or.inr rfl
  | .eq .. | .member .. | .subset .. | .atMost .. => by simp only [eval]; exact onFact_mono h _ _
  | .all cs => by simp only [eval]; exact allVerdict_mono fun c _ => eval_mono h c
  | .any cs => by simp only [eval]; exact anyVerdict_mono fun c _ => eval_mono h c

/-- A `true` condition stays `true` under every extension of the facts: no
permit rests on a fact that was missing. -/
theorem eval_true_stable {f g : Facts} (h : f ⊑ g) {e : Expr}
    (ht : eval f e = .true) : eval g e = .true := by
  rcases eval_mono h e with hu | he
  · rw [ht] at hu; cases hu
  · rw [← he, ht]

end KomkiSpec
