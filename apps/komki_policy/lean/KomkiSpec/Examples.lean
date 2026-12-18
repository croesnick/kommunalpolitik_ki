import KomkiSpec.Derive
import KomkiSpec.Release
import KomkiSpec.Soundness

/-!
# Examples: trees `verify` accepts, and manipulated trees it rejects

Every theorem about `verify` reads "if `verify` says `valid`, then …". A model
that never says `valid` would satisfy all of them, so this file shows a tree it
accepts for each operation.
Against the same world it replays the forged trees of the audit (#477, #479,
#480), built as in `lean_spec_test.exs`, and manipulated trees for `emit`,
`store` and `transfer`. On the same worlds `derive` permits, and `verify`
accepts its trees. The release branches permit what the normal branch
denies, refuse manipulated releases, and refuse a release once `advance` has
committed it. `#guard` evaluates while `lake build` runs, and a failing
guard fails the build. The last theorem shows that `verify_sound`
needs `Registry.WellFormed`.
-/

namespace KomkiSpec.Examples

/-- A fact premise as `derive` writes it. -/
def factPremise (n : String) : Premise :=
  { name := n, kind := "fact", value := true, fields := [("fact", .str n)] }

/-- `proof` with the premise named `n` changed by `f`. -/
def withPremise (proof : Proof) (n : String) (f : Premise → Premise) : Proof :=
  { proof with premises := proof.premises.map fun p => if p.name == n then f p else p }

/-- One binding `b` with Alice as its only reader; its rule for every
operation is `true`. Only Alice observes `env`, Alice and Bob observe `shared`. -/
def registry₁ : Registry where
  registryId := "r"
  observers := ["alice", "bob"]
  environments := [("env", ["alice"]), ("shared", ["alice", "bob"])]
  bindings := [("b", { readers := ["alice"], operations := [("admit", .bool true),
    ("emit", .bool true), ("store", .bool true), ("transfer", .bool true)] })]

/-- x carries λ(x) = {b}; the room W has B_W = {b} and runs in an environment
that only Alice observes; every base fact is `true`. -/
def snapshot₁ : Snapshot where
  snapshotId := "s"
  workspaceBindings := ["b"]
  workspaceValid := true
  environment := "env"
  classification := "classified"
  objectLabels := ["b"]
  facts := admitBaseFacts.map (·, .bool true)

def intent₁ : Intent := { intentId := "i", operation := "admit" }

/-- `recipient_inclusion` for an environment only Alice observes, under {b}. -/
def recipientsAlice : Premise :=
  { name := "recipient_inclusion", kind := "computed", value := true,
    fields := [("actual_recipients", strs ["alice"]), ("allowed_recipients", strs ["alice"])] }

/-- `binding_condition` for `b`, whose rule is `true`. -/
def conditionB : Premise :=
  { name := "binding_condition", kind := "condition", value := true,
    fields := [("binding", .str "b"), ("expression", .bool true), ("fact_refs", strs [])] }

/-- A tree for `registry₁`, `snapshot₁` and `intent₁` with the premises `derive`
writes; fields the model does not read are left out. -/
def proof₁ : Proof where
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

#guard verify registry₁ snapshot₁ intent₁ proof₁ == .valid

/-- `snapshot₁`, with the right to the operation `false`. -/
def snapshot₂ : Snapshot :=
  { snapshot₁ with facts := snapshot₁.facts.map fun (n, v) =>
      if n == "has_operation_right" then (n, .bool false) else (n, v) }

-- #477: `b` has no admit rule, and the tree hides that behind the expression `null`.
#guard verify { registry₁ with bindings := [("b",
                               { readers := ["alice"], operations := [] })] } snapshot₁ intent₁
    (withPremise proof₁ "binding_condition" fun p =>
      { p with fields := [("binding", .str "b"), ("expression", .null), ("fact_refs", strs [])] })
  == .invalid

-- #479: the right to the operation is `false`; its slot checks another, true fact.
#guard verify registry₁ snapshot₂ intent₁
    (withPremise proof₁ "has_operation_right" fun p =>
      { p with fields := [("fact", .str "has_object_access_right")] })
  == .invalid

-- #480: false values, mirrored faithfully.
#guard verify registry₁ snapshot₂ intent₁
    (withPremise proof₁ "has_operation_right" ({ · with value := false }))
  == .invalid
#guard verify registry₁ { snapshot₁ with workspaceValid := false } intent₁
    (withPremise proof₁ "workspace_contract_valid" ({ · with value := false }))
  == .invalid
#guard verify registry₁ snapshot₁ intent₁
    (withPremise proof₁ "not_quarantine" ({ · with value := false }))
  == .invalid

/-! ## Erzeugen, Speicherung and Übergabe -/

/-- The output y of W: it has a digest, and its label is not assigned yet
(CONTRACT.md § 4.5). -/
def snapshotₑ : Snapshot :=
  { snapshot₁ with objectLabels := [],
                   facts := snapshot₁.facts ++ [("output_content_digest", .str "d")] }

def intentₑ : Intent := { intentId := "i", operation := "emit" }

/-- An `emit` tree for `registry₁`, `snapshotₑ` and `intentₑ`: it assigns
λ(y) := B_W = {b}. -/
def proofₑ : Proof where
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

#guard verify registry₁ snapshotₑ intentₑ proofₑ == .valid

-- R.5.5: the tree assigns y a label without `b`.
#guard verify registry₁ snapshotₑ intentₑ (withPremise proofₑ "label_assignment" fun p =>
    { p with fields := [("assigned_label", strs []), ("checked_label", strs ["b"])] })
  == .invalid

-- #628: no `emit` for an object in quarantine, and none without a digest.
#guard verify registry₁ { snapshotₑ with classification := "quarantine" } intentₑ
    proofₑ == .inputError
#guard verify registry₁ { snapshotₑ with facts := snapshot₁.facts } intentₑ proofₑ == .inputError

/-- y after `emit`: λ(y) = B_W = {b}, on its way to a store or target in `env`. -/
def snapshotₕ : Snapshot := { snapshotₑ with objectLabels := ["b"] }

def intentₛ : Intent := { intentId := "i", operation := "store" }
def intentₜ : Intent := { intentId := "i", operation := "transfer" }

/-- A `store` tree for `registry₁`, `snapshotₕ` and `intentₛ`, checked under
λ(y) = {b}. -/
def proofₛ : Proof where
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
def proofₜ : Proof := { proofₛ with rule := "transfer" }

#guard verify registry₁ snapshotₕ intentₛ proofₛ == .valid
#guard verify registry₁ snapshotₕ intentₜ proofₜ == .valid

-- R.5.6: a tree proves only the operation it was derived for.
#guard verify registry₁ snapshotₕ intentₜ proofₛ == .invalid

-- A.3: `b` was dropped from y before the store, so no condition of `b` is checked.
#guard verify registry₁ { snapshotₕ with objectLabels := [] } intentₛ
    { proofₛ with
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
#guard verify registry₁ { snapshotₕ with environment := "shared" } intentₜ
    (withPremise proofₜ "recipient_inclusion" fun p =>
      { p with fields := [("actual_recipients", strs ["alice", "bob"]),
        ("allowed_recipients", strs ["alice"])] })
  == .invalid

/-! ## `derive` on the same worlds -/

/-- The tree of a `permit`, if `derive` permits. -/
def derivedTree (registry : Registry) (snapshot : Snapshot) (intent : Intent) : Option Proof :=
  match derive registry snapshot intent with
  | .decision (.permit proof) => some proof
  | _ => none

-- `derive` permits each operation above, and `verify` accepts its tree.
#guard (derivedTree registry₁ snapshot₁ intent₁).map
    (verify registry₁ snapshot₁ intent₁) == some .valid
#guard (derivedTree registry₁ snapshotₑ intentₑ).map
    (verify registry₁ snapshotₑ intentₑ) == some .valid
#guard (derivedTree registry₁ snapshotₕ intentₛ).map
    (verify registry₁ snapshotₕ intentₛ) == some .valid
#guard (derivedTree registry₁ snapshotₕ intentₜ).map
    (verify registry₁ snapshotₕ intentₜ) == some .valid

-- Without the right to the operation, `derive` denies (#479, #480).
#guard match derive registry₁ snapshot₂ intent₁ with
  | .decision (.deny _) => true
  | _ => false

/-! ## Release branches and `advance` -/

/-- Whether a release branch permits. -/
def releasePermits : ReleaseDerived → Bool
  | .decision (.permit _) => true
  | _ => false

/-- A stand at time 5 that has consumed nothing yet. -/
def stand₁ : Stand := { standId := "st", version := 0, scope := "sc", asOf := 5, consumed := [] }

/-- An Aktionsfreigabe by Alice for the call with hash `h`, valid from 0 to 10. -/
def releaseₐ : Release :=
  { releaseId := "rel", kind := "aktionsfreigabe", callHash := "h", scope := "sc",
    authority := "alice", validFrom := 0, validUntil := 10, nonce := "n" }

/-- `snapshotₑ`, with the right to the operation `false`. -/
def snapshotₑ₂ : Snapshot :=
    { snapshotₑ with facts := snapshot₂.facts ++ [("output_content_digest", .str "d")] }

-- The normal branch denies `emit` without the right to the operation, and its
-- catalog offers an Aktionsfreigabe for the call; that release permits.
#guard match derive registry₁ snapshotₑ₂ intentₑ with
  | .decision (.deny bs) =>
    (catalogGos registry₁ (normalCatalogCtx registry₁ snapshotₑ₂ "emit" "h")
        (bs.map (·.code))).flatten.contains
      (.aktion "h")
  | _ => false
#guard releasePermits (deriveWithRelease registry₁ snapshotₑ₂ intentₑ releaseₐ stand₁ "h")

-- § 4.6 step 3: a release for another call, an expired one.
#guard !releasePermits (deriveWithRelease registry₁ snapshotₑ₂ intentₑ releaseₐ stand₁ "other")
#guard !releasePermits
    (deriveWithRelease registry₁ snapshotₑ₂ intentₑ releaseₐ { stand₁ with asOf := 11 } "h")

-- § 4.6 step 2: a GO restores no dropped binding, and for a store it replaces
-- neither the recipient test (#417) nor a proven observer list (#432).
#guard !releasePermits
    (deriveWithRelease registry₁ { snapshotₕ with objectLabels := [] } intentₛ releaseₐ stand₁ "h")
#guard !releasePermits
    (deriveWithRelease registry₁ { snapshotₕ with environment := "shared" } intentₛ
        releaseₐ stand₁ "h")
#guard !releasePermits (deriveWithRelease registry₁
    { snapshotₕ with facts := snapshotₕ.facts.filter (·.1 != "environment_observers_complete") }
        intentₛ releaseₐ stand₁ "h")

-- B.8: once `advance` has committed the consumption, the same release denies.
#guard match deriveWithRelease registry₁ snapshotₑ₂ intentₑ releaseₐ stand₁ "h" with
  | .decision (.permit proposal) =>
    match advance stand₁ proposal with
    | .ok stand' =>
        !releasePermits (deriveWithRelease registry₁ snapshotₑ₂ intentₑ releaseₐ stand' "h")
    | .refused _ => false
  | _ => false

/-- A store into `ratsprojekte-bestand@1`, which Alice and Bob observe. Only
Alice reads `b`, and she holds the Befugnis to relax `b` for the Ausgabeart
`ratsprojekte-essenz`; both read the Ziellabel `ratsprojekte@1`. -/
def registryₒ : Registry where
  registryId := "r"
  observers := ["alice", "bob"]
  environments := [("ratsprojekte-bestand@1", ["alice", "bob"])]
  bindings := [
    ("b",
      { readers := ["alice"]
        operations := [("store", .bool true)]
        befugnisse := [("alice", "readers", "ratsprojekte-essenz")] }),
    ("ratsprojekte@1", { readers := ["alice", "bob"], operations := [] })]

def snapshotₒ : Snapshot := { snapshotₕ with environment := "ratsprojekte-bestand@1" }

/-- An Offenlegungsfreigabe by Alice from λ(y) = {b} to the Ziellabel. -/
def releaseₒ : Release :=
  { releaseₐ with
    kind := "offenlegungsfreigabe"
    ausgabeart := some "ratsprojekte-essenz"
    ziellabel := ["ratsprojekte@1"] }

-- The normal branch denies the store, since Bob may not receive data under
-- `b`; its catalog offers the Offenlegungsfreigabe (#631), which permits.
#guard match derive registryₒ snapshotₒ intentₛ with
  | .decision (.deny bs) =>
    (catalogGos registryₒ (normalCatalogCtx registryₒ snapshotₒ "store" "h")
        (bs.map (·.code))).flatten.contains
      (.offenlegung "h" "ratsprojekte-essenz" ["ratsprojekte@1"])
  | _ => false
#guard releasePermits (deriveWithRelease registryₒ snapshotₒ intentₛ releaseₒ stand₁ "h")

-- § 4.9 step 6: Bob holds no Befugnis for `b`.
#guard !releasePermits
    (deriveWithRelease registryₒ snapshotₒ intentₛ { releaseₒ with authority := "bob" } stand₁ "h")
-- § 4.9: the Ziellabel is fixed by the Ausgabeart.
#guard !releasePermits
    (deriveWithRelease registryₒ snapshotₒ intentₛ { releaseₒ with ziellabel := ["b"] } stand₁ "h")
-- § 4.9: only a store.
#guard !releasePermits (deriveWithRelease registryₒ snapshotₒ intentₜ releaseₒ stand₁ "h")

/-- Not well-formed: Bob observes the room's environment, and the room's only
binding names Bob, but 𝒪 = {alice} leaves Bob out. -/
def registryBad : Registry where
  registryId := "r"
  observers := ["alice"]
  environments := [("env", ["bob"])]
  bindings := [("b", { readers := ["bob"], operations := [("admit", .bool true)] })]

/-- `proof₁`, with the recipients of `registryBad`. -/
def proofBad : Proof :=
  withPremise proof₁ "recipient_inclusion" fun p =>
    { p with fields := [("actual_recipients", strs ["bob"]), ("allowed_recipients", strs ["bob"])] }

theorem verify_registryBad : verify registryBad snapshot₁ intent₁ proofBad = .valid := by
  have hexpr : Expr.ofJVal (.bool true) = some .tt := by simp [Expr.ofJVal]
  simp [registryBad, snapshot₁, intent₁, proofBad, proof₁, recipientsAlice, conditionB, withPremise,
        factPremise, verify,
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
    ∃ registry snapshot intent proof, verify registry snapshot intent proof = .valid ∧
      ¬ Derivable registry snapshot intent.operation := by
  refine ⟨registryBad, snapshot₁, intent₁, proofBad, verify_registryBad, fun h => ?_⟩
  obtain ⟨env, henv, hsub⟩ := (h : AdmitDerivable registryBad snapshot₁).recipientInclusion
  simp [registryBad, snapshot₁, Registry.environment?] at henv
  subst henv
  have := hsub (a := "bob") (by simp)
  simp [Registry.rules, registryBad] at this

end KomkiSpec.Examples
