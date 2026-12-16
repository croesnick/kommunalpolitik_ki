import KomkiSpec.Derive
import KomkiSpec.Soundness

/-!
# Examples: trees `verify` accepts, and manipulated trees it rejects

Every theorem about `verify` reads "if `verify` says `valid`, then …". A model
that never says `valid` would satisfy all of them, so this file shows a tree it
accepts for each operation.
Against the same world it replays the forged trees of the audit (#477, #479,
#480), built as in `lean_spec_test.exs`, and manipulated trees for `emit`,
`store` and `transfer`. On the same worlds `derive` permits, and `verify`
accepts its trees. `#guard` evaluates while `lake build` runs, and a
failing guard fails the build. The last theorem shows that `verify_sound`
needs `Registry.WellFormed`.
-/

namespace KomkiSpec.Examples

/-- A fact premise as `derive` writes it. -/
def factPremise (n : String) : Premise :=
  { name := n, kind := "fact", value := true, fields := [("fact", .str n)] }

/-- `P` with the premise named `n` changed by `f`. -/
def withPremise (P : Proof) (n : String) (f : Premise → Premise) : Proof :=
  { P with premises := P.premises.map fun p => if p.name == n then f p else p }

/-- One binding `b` with Alice as its only reader; its rule for every
operation is `true`. Only Alice observes `env`, Alice and Bob observe `shared`. -/
def Γ₁ : Registry where
  registryId := "r"
  observers := ["alice", "bob"]
  environments := [("env", ["alice"]), ("shared", ["alice", "bob"])]
  bindings := [("b", { readers := ["alice"], operations := [("admit", .bool true),
    ("emit", .bool true), ("store", .bool true), ("transfer", .bool true)] })]

/-- x carries λ(x) = {b}; the room W has B_W = {b} and runs in an environment
that only Alice observes; every base fact is `true`. -/
def S₁ : Snapshot where
  snapshotId := "s"
  workspaceBindings := ["b"]
  workspaceValid := true
  environment := "env"
  classification := "classified"
  objectLabels := ["b"]
  facts := admitBaseFacts.map (·, .bool true)

def I₁ : Intent := { intentId := "i", operation := "admit" }

/-- `recipient_inclusion` for an environment only Alice observes, under {b}. -/
def recipientsAlice : Premise :=
  { name := "recipient_inclusion", kind := "computed", value := true,
    fields := [("actual_recipients", strs ["alice"]), ("allowed_recipients", strs ["alice"])] }

/-- `binding_condition` for `b`, whose rule is `true`. -/
def conditionB : Premise :=
  { name := "binding_condition", kind := "condition", value := true,
    fields := [("binding", .str "b"), ("expression", .bool true), ("fact_refs", strs [])] }

/-- A tree for Γ₁, S₁ and I₁ with the premises `derive` writes; fields the
model does not read are left out. -/
def P₁ : Proof where
  rule := "admit"
  conclusion := "permit"
  registryRef := "r"
  snapshotRef := "s"
  intentRef := "i"
  checkedLabel := ["b"]
  premises :=
    [{ name := "not_quarantine", kind := "object_check", value := true, fields := [] }] ++
    ("workspace_contract_valid" :: admitBaseFacts).map factPremise ++
    [{ name := "label_inclusion", kind := "computed", value := true,
       fields := [("object_labels", strs ["b"]), ("checked_label", strs ["b"])] },
     recipientsAlice, conditionB]

#guard verify Γ₁ S₁ I₁ P₁ == .valid

/-- S₁, with the right to the operation `false`. -/
def S₂ : Snapshot :=
  { S₁ with facts := S₁.facts.map fun (n, v) =>
      if n == "has_operation_right" then (n, .bool false) else (n, v) }

-- #477: `b` has no admit rule, and the tree hides that behind the expression `null`.
#guard verify { Γ₁ with bindings := [("b", { readers := ["alice"], operations := [] })] } S₁ I₁
    (withPremise P₁ "binding_condition" fun p =>
      { p with fields := [("binding", .str "b"), ("expression", .null), ("fact_refs", strs [])] })
  == .invalid

-- #479: the right to the operation is `false`; its slot checks another, true fact.
#guard verify Γ₁ S₂ I₁
    (withPremise P₁ "has_operation_right" fun p =>
      { p with fields := [("fact", .str "has_object_access_right")] })
  == .invalid

-- #480: false values, mirrored faithfully.
#guard verify Γ₁ S₂ I₁ (withPremise P₁ "has_operation_right" ({ · with value := false }))
  == .invalid
#guard verify Γ₁ { S₁ with workspaceValid := false } I₁
    (withPremise P₁ "workspace_contract_valid" ({ · with value := false }))
  == .invalid
#guard verify Γ₁ S₁ I₁ (withPremise P₁ "not_quarantine" ({ · with value := false }))
  == .invalid

/-! ## Erzeugen, Speicherung and Übergabe -/

/-- The output y of W: it has a digest, and its label is not assigned yet
(CONTRACT.md § 4.5). -/
def Sₑ : Snapshot :=
  { S₁ with objectLabels := [], facts := S₁.facts ++ [("output_content_digest", .str "d")] }

def Iₑ : Intent := { intentId := "i", operation := "emit" }

/-- An `emit` tree for Γ₁, Sₑ and Iₑ: it assigns λ(y) := B_W = {b}. -/
def Pₑ : Proof where
  rule := "emit"
  conclusion := "permit"
  registryRef := "r"
  snapshotRef := "s"
  intentRef := "i"
  checkedLabel := ["b"]
  premises :=
    ("workspace_contract_valid" :: outputBaseFacts).map factPremise ++
    [recipientsAlice,
     { name := "label_assignment", kind := "computed", value := true,
       fields := [("assigned_label", strs ["b"]), ("checked_label", strs ["b"])] },
     conditionB]

#guard verify Γ₁ Sₑ Iₑ Pₑ == .valid

-- R.5.5: the tree assigns y a label without `b`.
#guard verify Γ₁ Sₑ Iₑ (withPremise Pₑ "label_assignment" fun p =>
    { p with fields := [("assigned_label", strs []), ("checked_label", strs ["b"])] })
  == .invalid

-- #628: no `emit` for an object in quarantine, and none without a digest.
#guard verify Γ₁ { Sₑ with classification := "quarantine" } Iₑ Pₑ == .inputError
#guard verify Γ₁ { Sₑ with facts := S₁.facts } Iₑ Pₑ == .inputError

/-- y after `emit`: λ(y) = B_W = {b}, on its way to a store or target in `env`. -/
def Sₕ : Snapshot := { Sₑ with objectLabels := ["b"] }

def Iₛ : Intent := { intentId := "i", operation := "store" }
def Iₜ : Intent := { intentId := "i", operation := "transfer" }

/-- A `store` tree for Γ₁, Sₕ and Iₛ, checked under λ(y) = {b}. -/
def Pₛ : Proof where
  rule := "store"
  conclusion := "permit"
  registryRef := "r"
  snapshotRef := "s"
  intentRef := "i"
  checkedLabel := ["b"]
  premises :=
    ("workspace_contract_valid" :: outputBaseFacts).map factPremise ++
    [{ name := "label_preservation", kind := "computed", value := true,
       fields := [("workspace_bindings", strs ["b"]), ("checked_label", strs ["b"])] },
     recipientsAlice, conditionB]

/-- The same tree for a `transfer`. -/
def Pₜ : Proof := { Pₛ with rule := "transfer" }

#guard verify Γ₁ Sₕ Iₛ Pₛ == .valid
#guard verify Γ₁ Sₕ Iₜ Pₜ == .valid

-- R.5.6: a tree proves only the operation it was derived for.
#guard verify Γ₁ Sₕ Iₜ Pₛ == .invalid

-- A.3: `b` was dropped from y before the store, so no condition of `b` is checked.
#guard verify Γ₁ { Sₕ with objectLabels := [] } Iₛ
    { Pₛ with
      checkedLabel := []
      premises :=
        ("workspace_contract_valid" :: outputBaseFacts).map factPremise ++
        [{ name := "label_preservation", kind := "computed", value := true,
           fields := [("workspace_bindings", strs ["b"]), ("checked_label", strs [])] },
         { name := "recipient_inclusion", kind := "computed", value := true,
           fields := [("actual_recipients", strs ["alice"]),
             ("allowed_recipients", strs ["alice", "bob"])] }] }
  == .invalid

-- R.5.6: Bob observes the target, but only Alice may receive data under `b`.
#guard verify Γ₁ { Sₕ with environment := "shared" } Iₜ
    (withPremise Pₜ "recipient_inclusion" fun p =>
      { p with fields := [("actual_recipients", strs ["alice", "bob"]),
        ("allowed_recipients", strs ["alice"])] })
  == .invalid

/-! ## `derive` on the same worlds -/

/-- The tree of a `permit`, if `derive` permits. -/
def derivedTree (Γ : Registry) (S : Snapshot) (I : Intent) : Option Proof :=
  match derive Γ S I with
  | .decision (.permit P) => some P
  | _ => none

-- `derive` permits each operation above, and `verify` accepts its tree.
#guard (derivedTree Γ₁ S₁ I₁).map (verify Γ₁ S₁ I₁) == some .valid
#guard (derivedTree Γ₁ Sₑ Iₑ).map (verify Γ₁ Sₑ Iₑ) == some .valid
#guard (derivedTree Γ₁ Sₕ Iₛ).map (verify Γ₁ Sₕ Iₛ) == some .valid
#guard (derivedTree Γ₁ Sₕ Iₜ).map (verify Γ₁ Sₕ Iₜ) == some .valid

-- Without the right to the operation, `derive` denies (#479, #480).
#guard match derive Γ₁ S₂ I₁ with
  | .decision (.deny _) => true
  | _ => false

/-- Not well-formed: Bob observes the room's environment, and the room's only
binding names Bob, but 𝒪 = {alice} leaves Bob out. -/
def Γbad : Registry where
  registryId := "r"
  observers := ["alice"]
  environments := [("env", ["bob"])]
  bindings := [("b", { readers := ["bob"], operations := [("admit", .bool true)] })]

/-- P₁, with the recipients of Γbad. -/
def Pbad : Proof :=
  withPremise P₁ "recipient_inclusion" fun p =>
    { p with fields := [("actual_recipients", strs ["bob"]), ("allowed_recipients", strs ["bob"])] }

theorem verify_Γbad : verify Γbad S₁ I₁ Pbad = .valid := by
  have hexpr : Expr.ofJVal (.bool true) = some .tt := by simp [Expr.ofJVal]
  simp [Γbad, S₁, I₁, Pbad, P₁, recipientsAlice, conditionB, withPremise, factPremise, verify,
    referencesOk, requiredSetOk, premiseOk, conditionOk, hexpr, factPremiseOk, quarantineOk,
    labelInclusionOk, recipientInclusionOk, allowedRecipients, fitsSlot, conditionBindings, boundTo,
    Premise.strField?, Premise.get?, Snapshot.fact?, Registry.environment?, Registry.ruleExpr?,
    Registry.binding?, Registry.readersOf, admitBaseFacts, fixedPremises, requiredPremises,
    checkedLabel, handoverOperations, outputOperations, outputInputOk, kindTable, proofRules, eval,
    Expr.fields, sortStrings, sortDedup, strs]
  decide

/-- `verify_sound` needs `Registry.WellFormed`: without it, `verify` accepts a
tree although the operation is not derivable. -/
theorem verify_sound_needs_wellFormed :
    ∃ Γ S I P, verify Γ S I P = .valid ∧ ¬ Derivable Γ S I.operation := by
  refine ⟨Γbad, S₁, I₁, Pbad, verify_Γbad, fun h => ?_⟩
  obtain ⟨env, henv, hsub⟩ := (h : AdmitDerivable Γbad S₁).recipientInclusion
  simp [Γbad, S₁, Registry.environment?] at henv
  subst henv
  have := hsub (a := "bob") (by simp)
  simp [Registry.rules, Γbad] at this

end KomkiSpec.Examples
