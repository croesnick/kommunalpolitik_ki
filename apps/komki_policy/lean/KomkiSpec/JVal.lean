/-!
# JSON values as `verify.ex` sees them

`KomkiPolicy.JSON.parse` yields Elixir terms; `verify.ex` compares them with
`==`, claimed expressions strictly with `!==` (#626). Objects here are
key-sorted lists with unique keys, so structural equality is Elixir's map
equality, with floats kept apart from integers. `JVal.beq` writes it out:
for this nested type `deriving BEq` would be opaque to proofs and
`deriving DecidableEq` fails, but proofs about concrete trees need to
compute `==`. The soundness theorems for `verify` never unfold it; every
check they rely on matches on patterns instead of comparing with `==`.
`derive_verifies` needs that a value equals itself (`JVal.beq_refl`).
-/

namespace KomkiSpec

inductive JVal where
  | null
  | bool (b : Bool)
  | int (i : Int)
  /-- Kept apart from `int`, so `3.0` never equals `3`: CONTRACT.md § 5
  compares claimed expressions structurally (`!==` in `verify.ex`, #626). -/
  | float (mantissa : Int) (exponent : Nat)
  | str (s : String)
  | arr (xs : List JVal)
  | obj (kvs : List (String × JVal))
  deriving Repr, Inhabited

/-- Structural equality, as `deriving BEq` defines it, but by structural
recursion, so `decide` and `simp` can evaluate it. -/
def JVal.beq : JVal → JVal → Bool
  | .null, .null => true
  | .bool a, .bool b => a == b
  | .int a, .int b => a == b
  | .float m e, .float m' e' => m == m' && e == e'
  | .str a, .str b => a == b
  | .arr xs, .arr ys => elems xs ys
  | .obj xs, .obj ys => entries xs ys
  | _, _ => false
where
  elems : List JVal → List JVal → Bool
    | [], [] => true
    | x :: xs, y :: ys => JVal.beq x y && elems xs ys
    | _, _ => false
  entries : List (String × JVal) → List (String × JVal) → Bool
    | [], [] => true
    | (k, x) :: xs, (k', y) :: ys => k == k' && JVal.beq x y && entries xs ys
    | _, _ => false

instance : BEq JVal := ⟨JVal.beq⟩

mutual
/-- Every value equals itself. -/
theorem JVal.beq_refl : (j : JVal) → JVal.beq j j = true
  | .null => rfl
  | .bool _ => by simp [JVal.beq]
  | .int _ => by simp [JVal.beq]
  | .float _ _ => by simp [JVal.beq]
  | .str _ => by simp [JVal.beq]
  | .arr xs => by simp only [JVal.beq]; exact JVal.beq_elems_refl xs
  | .obj kvs => by simp only [JVal.beq]; exact JVal.beq_entries_refl kvs

theorem JVal.beq_elems_refl : (xs : List JVal) → JVal.beq.elems xs xs = true
  | [] => by simp [JVal.beq.elems]
  | x :: xs => by
    simp only [JVal.beq.elems, JVal.beq_refl x, JVal.beq_elems_refl xs, Bool.and_self]

theorem JVal.beq_entries_refl : (kvs : List (String × JVal)) → JVal.beq.entries kvs kvs = true
  | [] => by simp [JVal.beq.entries]
  | (k, v) :: kvs => by
    simp only [JVal.beq.entries, beq_self_eq_true, JVal.beq_refl v, JVal.beq_entries_refl kvs,
      Bool.and_self]
end

/-- `simp` may rewrite `j == j` to `true`. -/
instance : ReflBEq JVal := ⟨JVal.beq_refl _⟩

/-- `map[key]`: `none` where Elixir's `Map.get` returns `nil`. -/
def JVal.get? : JVal → String → Option JVal
  | .obj kvs, k => kvs.lookup k
  | _, _ => none

/-- A list of strings as the JSON array Elixir compares against. -/
def strs (xs : List String) : JVal := .arr (xs.map .str)

/-- `Enum.sort/1` on strings: bytewise, which is code-point order, Lean's `<` on
`String`. `mergeSort` takes `≤` as a `Bool`; `!decide (b < a)` is `a ≤ b`. -/
def sortStrings (xs : List String) : List String :=
  xs.mergeSort fun a b => !decide (b < a)

/-- `Enum.sort(Enum.uniq(xs))`. -/
def sortDedup (xs : List String) : List String :=
  (sortStrings xs).eraseDups

end KomkiSpec
