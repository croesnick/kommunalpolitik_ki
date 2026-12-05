import KomkiSpec.Soundness

/-!
# Examples: a tree `verify` accepts, and the audit's trees it rejects

Every theorem about `verify` reads "if `verify` says `valid`, then …". A model
that never says `valid` would satisfy all of them, so this file shows a tree it
accepts.
Against the same world it replays the forged trees of the audit (#477, #479,
#480), built as in `lean_spec_test.exs`. `#guard` evaluates while `lake build`
runs, and a failing guard fails the build. The last theorem shows that
`verify_sound` needs `Registry.WellFormed`.
-/

namespace KomkiSpec.Examples

/-- A fact premise as `derive` writes it. -/
def factPremise (n : String) : Premise :=
  { name := n, kind := "fact", value := true, fields := [("fact", .str n)] }

/-- `P` with the premise named `n` changed by `f`. -/
def withPremise (P : Proof) (n : String) (f : Premise → Premise) : Proof :=
  { P with premises := P.premises.map fun p => if p.name == n then f p else p }

/-- One binding `b` with Alice as its only reader; its admit rule is `true`. -/
def Γ₁ : Registry where
  registryId := "r"
  observers := ["alice", "bob"]
  environments := [("env", ["alice"])]
  bindings := [("b", { readers := ["alice"], operations := [("admit", .bool true)] })]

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
     { name := "recipient_inclusion", kind := "computed", value := true,
       fields := [("actual_recipients", strs ["alice"]), ("allowed_recipients", strs ["alice"])] },
     { name := "binding_condition", kind := "condition", value := true,
       fields := [("binding", .str "b"), ("expression", .bool true), ("fact_refs", strs [])] }]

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
  simp [Γbad, S₁, I₁, Pbad, P₁, withPremise, factPremise, verify, referencesOk, requiredSetOk,
    premiseOk, conditionOk, hexpr, factPremiseOk, quarantineOk, labelInclusionOk,
    recipientInclusionOk, allowedRecipients, fitsSlot, conditionBindings, boundTo,
    Premise.strField?, Premise.get?, Snapshot.fact?, Registry.environment?, Registry.ruleExpr?,
    Registry.binding?, Registry.readersOf, admitBaseFacts, admitFixed, admitPremises, kindTable,
    proofRules, eval, Expr.fields, sortStrings, sortDedup, strs]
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
