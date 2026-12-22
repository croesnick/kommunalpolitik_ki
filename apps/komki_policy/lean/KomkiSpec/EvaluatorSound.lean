import KomkiSpec.Evaluator

/-!
# What a condition means (CONTRACT.md § 3)

`Holds` states § 3 clause by clause, without `eval` and without the `==` of
`JVal`. `eval_true_iff` proves that `eval` answers `true` exactly there. The
premise `binding_condition(b)` is stated through `Holds` (Soundness.lean), so
the main theorems speak about § 3 and not about the evaluator: a wrong clause
in `eval` breaks this proof, even if `evaluator.ex` has the same mistake.
-/

namespace KomkiSpec

mutual
/-- The `==` of `JVal` is equality. -/
theorem JVal.eq_of_beq : {a b : JVal} → JVal.beq a b = true → a = b
  | .arr xs, .arr ys, h => by
    rw [JVal.eq_of_beq_elems (xs := xs) (ys := ys) (by simpa [JVal.beq] using h)]
  | .obj xs, .obj ys, h => by
    rw [JVal.eq_of_beq_entries (xs := xs) (ys := ys) (by simpa [JVal.beq] using h)]
  | .null, b, h | .bool _, b, h | .int _, b, h | .float _ _, b, h | .str _, b, h => by
    cases b <;> simp_all [JVal.beq]

theorem JVal.eq_of_beq_elems : {xs ys : List JVal} → JVal.beq.elems xs ys = true → xs = ys
  | [], ys, h => by cases ys <;> simp_all [JVal.beq.elems]
  | x :: xs, [], h => by simp [JVal.beq.elems] at h
  | x :: xs, y :: ys, h => by
    simp only [JVal.beq.elems, Bool.and_eq_true] at h
    rw [JVal.eq_of_beq h.1, JVal.eq_of_beq_elems h.2]

theorem JVal.eq_of_beq_entries : {xs ys : List (String × JVal)} →
    JVal.beq.entries xs ys = true → xs = ys
  | [], ys, h => by cases ys <;> simp_all [JVal.beq.entries]
  | (k, x) :: xs, [], h => by simp [JVal.beq.entries] at h
  | (k, x) :: xs, (k', y) :: ys, h => by
    simp only [JVal.beq.entries, Bool.and_eq_true, beq_iff_eq] at h
    rw [h.1.1, JVal.eq_of_beq h.1.2, JVal.eq_of_beq_entries h.2]
end

/-- Only here: elsewhere `simp` would turn `==` into `=`, and `decide` cannot
compute `=` on `JVal` (Examples.lean). -/
local instance : LawfulBEq JVal := ⟨JVal.eq_of_beq⟩

/-- The condition is known to be true on the facts (§ 3). A missing fact makes
no clause true. -/
def Holds (facts : Facts) : Expr → Prop
  | .tt => True
  | .ff => False
  | .eq field lit => facts field = some lit
  | .member field lits => ∃ v ∈ lits, facts field = some v
  | .subset field lits => ∃ xs, facts field = some (.arr xs) ∧ ∀ x ∈ xs, x ∈ lits
  | .atMost field bound => ∃ i, facts field = some (.int i) ∧ i ≤ bound
  | .all cs => ∀ c ∈ cs, Holds facts c
  | .any cs => ∃ c, ∃ _ : c ∈ cs, Holds facts c

theorem ofBool_true {b : Bool} : ofBool b = .true ↔ b = true := by cases b <;> simp [ofBool]

theorem allVerdict_true {vs : List Verdict} : allVerdict vs = .true ↔ ∀ v ∈ vs, v = .true := by
  unfold allVerdict
  constructor
  · intro h v hv
    cases v <;> grind
  · grind

theorem anyVerdict_true {vs : List Verdict} : anyVerdict vs = .true ↔ .true ∈ vs := by
  grind [anyVerdict]

/-- `eval` answers `true` exactly when the condition holds as § 3 reads it. -/
theorem eval_true_iff (facts : Facts) : ∀ e, eval facts e = .true ↔ Holds facts e
  | .tt | .ff => by simp [eval, Holds]
  | .eq f _ | .member f _ => by
    cases h : facts f <;> simp [eval, Holds, onFact, h, ofBool_true]
  | .subset f _ | .atMost f _ => by
    rcases h : facts f with _ | v
    · simp [eval, Holds, onFact, h]
    · cases v <;> simp [eval, Holds, onFact, h, ofBool_true]
  | .all cs => by
    simp only [eval, Holds, allVerdict_true, List.forall_mem_map]
    exact forall₂_congr fun c _ => eval_true_iff facts c
  | .any cs => by
    simp only [eval, Holds, anyVerdict_true, List.mem_map, exists_prop]
    exact exists_congr fun c => and_congr_right fun _ => eval_true_iff facts c

end KomkiSpec
