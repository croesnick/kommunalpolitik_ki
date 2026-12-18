-- Mathlib is built for Lean's module system; Lake warns about every file that
-- imports it without being a `module` itself.
module

public import Mathlib.Data.Set.Lattice.Bounded
public import Mathlib.Logic.Relation
public import Mathlib.Order.UpperLower.Basic

/-!
# The RFC 0003 calculus (R.5.1, R.5.2, R.5.4–R.5.6, Anhang A)

Labels are sets of bindings, ordered by `⊆` with `∪` as join (R.5.1): Mathlib's
lattice on `Set B`. Recipient sets are sets of observers. On top of that:
R_Γ(L) (R.5.1), Erlaubt (R.5.2), monotonicity (A.2), the rules for Aufnahme
(R.5.4), Erzeugen (R.5.5), Übergabe and Speicherung (R.5.6), preservation
along paths and its corollary (A.3), and V_o (A.5).
-/

-- `public`: visible to importing files. `@[expose]`: with their bodies, so
-- proofs elsewhere can unfold `recipients` and `Permitted`.
@[expose] public section

namespace KomkiSpec

open Set

/-- The parts of a fixed Regelstand Γ that R.5.1 needs: the observer space 𝒪
and each binding's Empfängerkreis R_b. `B` plays the bindings ℬ; 𝒪 is a set in
the larger type `O`. `recipients` stays inside 𝒪, so Erlaubt fails for any
situation with a recipient outside 𝒪. -/
structure Rules (B O : Type*) where
  observers : Set O
  readers : B → Set O

variable {B O : Type*}

/-- R.5.1 requires R_b ⊆ 𝒪 for every binding. -/
def Rules.WellFormed (Γ : Rules B O) : Prop := ∀ b, Γ.readers b ⊆ Γ.observers

/-! ## Recipient sets (R.5.1) -/

/-- R_Γ(L) = ⋂_{b ∈ L} R_b with R_Γ(∅) = 𝒪 (R.5.1). Intersecting with 𝒪
makes the empty case fall out of the general formula. -/
def recipients (Γ : Rules B O) (L : Set B) : Set O :=
  Γ.observers ∩ ⋂ b ∈ L, Γ.readers b

@[simp] theorem mem_recipients {Γ : Rules B O} {L : Set B} {o : O} :
    o ∈ recipients Γ L ↔ o ∈ Γ.observers ∧ ∀ b ∈ L, o ∈ Γ.readers b := by
  simp [recipients]

/-- The recipient test splits per binding: ρ ⊆ R_Γ(L) iff ρ ⊆ 𝒪 and ρ ⊆ R_b
for every b ∈ L. -/
theorem subset_recipients {Γ : Rules B O} {L : Set B} {ρ : Set O} :
    ρ ⊆ recipients Γ L ↔ ρ ⊆ Γ.observers ∧ ∀ b ∈ L, ρ ⊆ Γ.readers b := by
  simp only [recipients, subset_inter_iff, subset_iInter₂_iff]

/-- The empty label: R_Γ(∅) = 𝒪. -/
@[simp] theorem recipients_empty (Γ : Rules B O) : recipients Γ ∅ = Γ.observers := by
  simp [recipients]

/-- The RFC's case split agrees with the uniform formula: for a non-empty
label, R_Γ(L) is the plain intersection of the R_b. -/
theorem recipients_of_nonempty {Γ : Rules B O} (wf : Γ.WellFormed)
    {L : Set B} (hL : L.Nonempty) : recipients Γ L = ⋂ b ∈ L, Γ.readers b :=
  let ⟨_, hb⟩ := hL
  inter_eq_right.2 ((biInter_subset_of_mem hb).trans (wf _))

/-- Joining two labels (L₁ ⊔ L₂ = L₁ ∪ L₂, R.5.1) intersects their recipient sets. -/
@[simp] theorem recipients_union (Γ : Rules B O) (L₁ L₂ : Set B) :
    recipients Γ (L₁ ∪ L₂) = recipients Γ L₁ ∩ recipients Γ L₂ := by
  unfold recipients
  rw [biInter_union, inter_inter_distrib_left]

/-! ## Erlaubt (R.5.2) -/

/-- A Verarbeitungssituation c, reduced to what Erlaubt reads (R.5.2): the
base check Basis_Γ(c), the observers ρ_Γ(c) the step makes information
accessible to, and each binding's condition P_b(c). `condition` takes the
binding and nothing else: R.5.2 forbids a predicate that depends on which
other bindings are checked, and here that rule is a type signature. -/
structure Situation (B O : Type*) where
  base : Prop
  actualRecipients : Set O
  condition : B → Prop

/-- Erlaubt_Γ(c, L) = Basis_Γ(c) ∧ ρ_Γ(c) ⊆ R_Γ(L) ∧ ⋀_{b ∈ L} P_b(c) (R.5.2).
Two-valued: forbidden and undecidable both mean ¬Erlaubt. The recipient test
is a conjunct of its own, so no P_b can override it. -/
def Permitted (Γ : Rules B O) (c : Situation B O) (L : Set B) : Prop :=
  c.base ∧ c.actualRecipients ⊆ recipients Γ L ∧ ∀ b ∈ L, c.condition b

/-! ## Monotonicity (A.2) -/

/-- A.2: adding bindings to a label can only shrink its recipient set, never
grow it. -/
theorem recipients_antitone (Γ : Rules B O) : Antitone (recipients Γ) :=
  fun _ _ h => inter_subset_inter_right _ (biInter_subset_biInter_left h)

/-- A.2, second half: at fixed c, Erlaubt under L₂ implies Erlaubt under L₁ ⊆ L₂.
On `Prop`, `≤` is `→`, so `Antitone` says exactly this. -/
theorem permitted_antitone (Γ : Rules B O) (c : Situation B O) :
    Antitone (Permitted Γ c) :=
  fun _ _ h ⟨hBase, hRec, hCond⟩ =>
    ⟨hBase, hRec.trans (recipients_antitone Γ h), fun b hb => hCond b (h hb)⟩

/-! ## The Aufnahme rule (R.5.4) -/

/-- W may take in x (R.5.4): W's contract is valid (Gültig_Γ(W)), λ(x) ⊆ B_W,
and Erlaubt_Γ(Aufnahme(x, W), B_W). The validation label is B_W, not λ(x). -/
structure MayAdmit (Γ : Rules B O) (validW : Prop) (lx bw : Set B)
    (c : Situation B O) : Prop where
  valid : validW
  label : lx ⊆ bw
  permitted : Permitted Γ c bw

/-! ## The Erzeugen rule (R.5.5) -/

/-- W may produce y (R.5.5): λ(y) ⊇ B_W, and Erzeugen is permitted under B_W.
R.5.5 itself states only the label; the normal assignment is λ(y) = B_W.
Erlaubt_Γ(Erzeugen(y, W), B_W) is the premise CONTRACT.md § 4.5 adds: every
step uses the permission check with its own situation and validation label
(CONTRACT.md § 4.5; RFC 0003 § 9). -/
structure MayEmit (Γ : Rules B O) (bw ly : Set B) (c : Situation B O) : Prop where
  label : bw ⊆ ly
  permitted : Permitted Γ c bw

/-! ## The rule for Übergabe and Speicherung (R.5.6) -/

/-- y may leave W, handed over to Z or stored (R.5.6):
Erlaubt_Γ(Übergabe(y, Z), λ(y)). The event carries at least B_W, even for an
unchanged payload, because it carries W's choice (R.5.6): B_W ⊆ λ(y).
Speicherung has the same form. -/
structure MayHandover (Γ : Rules B O) (bw ly : Set B) (c : Situation B O) : Prop where
  label : bw ⊆ ly
  permitted : Permitted Γ c ly

/-! ## Preservation (A.3) -/

/-- One regular step on a modelled path (A.3), from the label of its input to
the label of its output, one constructor per RFC rule. There is deliberately
no Lockerung step. -/
inductive Step (Γ : Rules B O) : Set B → Set B → Prop
  /-- Aufnahme of x into W, as R.5.4 allows it: from λ(x) to B_W. -/
  | admit {validW : Prop} {lx bw : Set B} {c : Situation B O} :
      MayAdmit Γ validW lx bw c → Step Γ lx bw
  /-- Erzeugen of y in W, as R.5.5 allows it: from B_W to λ(y). -/
  | emit {bw ly : Set B} {c : Situation B O} : MayEmit Γ bw ly c → Step Γ bw ly
  /-- Übergabe or Speicherung of y out of W, as R.5.6 allows it: from B_W to
  the label λ(y) the event carries. -/
  | handover {bw ly : Set B} {c : Situation B O} : MayHandover Γ bw ly c → Step Γ bw ly

variable {Γ : Rules B O}

/-- Every regular step keeps all bindings: the A.3 proof, one rule at a time. -/
theorem Step.subset {l₁ l₂ : Set B} : Step Γ l₁ l₂ → l₁ ⊆ l₂
  | .admit h => h.label
  | .emit h => h.label
  | .handover h => h.label

/-- On labels alone, a step is label growth and nothing more: Erzeugen may
assign any superset of B_W (R.5.5), and a situation that reaches no observer
and asks for nothing permits it. The content of A.3 lies in the rules. -/
theorem step_iff_subset {l₁ l₂ : Set B} : Step Γ l₁ l₂ ↔ l₁ ⊆ l₂ :=
  ⟨Step.subset, fun h =>
    .emit (c := ⟨True, ∅, fun _ => True⟩) ⟨h, trivial, empty_subset _, fun _ _ => trivial⟩⟩

/-- A modelled path: any number of regular steps, the reflexive-transitive
closure of `Step`. `induction` on a path gives `refl` (no step) and `tail`
(a path, then one more step). -/
abbrev Path (Γ : Rules B O) : Set B → Set B → Prop := Relation.ReflTransGen (Step Γ)

/-- A.3: without Lockerung, λ(x) ⊆ λ(y) along every path. -/
theorem preservation {lx ly : Set B} (p : Path Γ lx ly) : lx ⊆ ly := by
  induction p with
  | refl => exact subset_rfl
  | tail _ s ih => exact ih.trans s.subset

/-- A.3, corollary: if o ∉ R_Γ(λ(x)), no event that depends on x may be handed
to o without a Lockerung: Erlaubt fails under every label a path reaches from
λ(x), for every situation o observes. Steps are modelled only by their effect
on labels, so this shows that the RFC's rules admit no forbidden recipient,
not that komki's operations follow those rules. -/
theorem no_forbidden_recipient (Γ : Rules B O) (c : Situation B O)
    {lx ly : Set B} {o : O}
    (hno : o ∉ recipients Γ lx) (p : Path Γ lx ly) (hobs : o ∈ c.actualRecipients) :
    ¬ Permitted Γ c ly :=
  fun ⟨_, hRec, _⟩ => hno (recipients_antitone Γ (preservation p) (hRec hobs))

/-! ## Visibility (A.5) -/

/-- V_o = {L | o ∈ R_Γ(L)}: the labels whose data o may see (A.5). -/
def visible (Γ : Rules B O) (o : O) : Set (Set B) := {L | o ∈ recipients Γ L}

@[simp] theorem mem_visible {Γ : Rules B O} {o : O} {L : Set B} :
    L ∈ visible Γ o ↔ o ∈ recipients Γ L := .rfl

/-- A.5: V_o is downward closed. -/
theorem isLowerSet_visible (Γ : Rules B O) (o : O) : IsLowerSet (visible Γ o) :=
  fun _ _ h hv => recipients_antitone Γ h hv

/-- A.5: a room whose label o may see takes in only labels o may see. -/
theorem MayAdmit.visible {validW : Prop} {lx bw : Set B} {c : Situation B O} {o : O}
    (h : MayAdmit Γ validW lx bw c) (hv : bw ∈ visible Γ o) : lx ∈ visible Γ o :=
  isLowerSet_visible Γ o h.label hv

/-- A.5, the other direction: a room whose label o may not see produces no
output o may see. -/
theorem MayEmit.visible {bw ly : Set B} {c : Situation B O} {o : O}
    (h : MayEmit Γ bw ly c) (hv : ly ∈ visible Γ o) : bw ∈ visible Γ o :=
  isLowerSet_visible Γ o h.label hv

/-- For o ∈ 𝒪, V_o is the power set of {b | o ∈ R_b}: o may see exactly the
labels made of bindings whose Empfängerkreis contains o. -/
theorem visible_eq_powerset (Γ : Rules B O) {o : O} (ho : o ∈ Γ.observers) :
    visible Γ o = 𝒫 {b | o ∈ Γ.readers b} := by
  ext L; simp [ho, subset_def]

end KomkiSpec
