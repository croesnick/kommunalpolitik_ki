import KomkiSpec.Verify

/-!
# `derive`, the normal branch (CONTRACT.md § 4.3–§ 4.5, § 4.7, § 4.8)

Mirrors `KomkiPolicy.Derive.decide/3` for `admit`, `emit`, `store` and
`transfer`: the premises in their fixed order, each yielding blockers (known
false) or missing evidence (unknown), the decision by § 4.4, and on `permit`
the proof tree of § 2.5. Not modelled: the remedy catalog (§ 2.8) and the
release branches (§ 4.6, § 4.9). Of the input errors, the model has the
ones `derive` raises after `Context`'s schema checks: an unknown environment
and the snapshot prerequisites of the output rules.
-/

namespace KomkiSpec

/-- A blocker of a `deny` (§ 2.4); `outside` only for `recipient_not_allowed` (#417). -/
structure Blocker where
  code : String
  binding : Option String := none
  condition : Option String := none
  outside : Option (List String) := none

/-- Missing evidence of an `indeterminate` (§ 2.4). -/
structure Evidence where
  code : String
  fact : Option String
  binding : Option String := none

/-- What one premise contributes to the decision. -/
structure Findings where
  blockers : List Blocker := []
  evidence : List Evidence := []

inductive Decision where
  | permit (proof : Proof)
  | deny (blockers : List Blocker)
  | indeterminate (evidence : List Evidence)

inductive Derived where
  | decision (d : Decision)
  | inputError (code : String)
  /-- A rule branch without an implementation, e.g. `start`: never a `deny` (§ 1). -/
  | unsupported

def blocking (b : Blocker) : Findings := { blockers := [b] }
def lacking (e : Evidence) : Findings := { evidence := [e] }
def holds : Findings := {}

/-! ## The premises -/

/-- `fact_state/2`: a present value counts by Elixir truthiness. -/
def factState (snapshot : Snapshot) (n : String) : Verdict :=
  match snapshot.fact? n with
  | none => .unknown
  | some (.bool false) | some .null => .false
  | some _ => .true

/-- `admit` P1: only `quarantine` blocks, as in `premise_quarantine/1`. -/
def quarantineFindings (snapshot : Snapshot) : Findings :=
  if snapshot.classification == "quarantine"
      then blocking { code := "object_quarantine" } else holds

def workspaceFindings (snapshot : Snapshot) : Findings :=
  if snapshot.workspaceValid then holds else blocking { code := "workspace_invalid" }

/-- `premise_basis_fact/2`: false blocks, missing lacks evidence. -/
def basisFindings (snapshot : Snapshot) (n : String) : Findings :=
  match factState snapshot n with
  | .true => holds
  | .false =>
    if n == "audit_path_ready" then blocking { code := "audit_path_not_ready", condition := some n }
    else blocking { code := "basis_right_false", condition := some n }
  | .unknown => lacking { code := "missing_fact", fact := some n }

/-- `premise_env_flag/1`: an unproven observer list is missing evidence,
never a blocker (§ 4.3 item 6). -/
def envFindings (snapshot : Snapshot) : Findings :=
  if factState snapshot "environment_observers_complete" == .true then holds
  else lacking { code := "recipients_unproven", fact := some "environment_observers_complete" }

/-- `Calculus.labels_subset?/2`. -/
def subsetOf (xs ys : List String) : Bool := xs.all ys.contains

def labelInclusionFindings (snapshot : Snapshot) (checked : List String) : Findings :=
  if subsetOf snapshot.objectLabels checked then holds
      else blocking { code := "label_not_included" }

def labelPreservationFindings (snapshot : Snapshot) (checked : List String) : Findings :=
  if subsetOf snapshot.workspaceBindings checked then holds
      else blocking { code := "label_not_preserved" }

/-- `premise_recipient_inclusion/1`: ρ_Γ(c) -- R_Γ(checked label). -/
def recipientFindings (registry : Registry) (rho checked : List String) : Findings :=
  let allowed := allowedRecipients registry checked
  match rho.filter fun o => !allowed.contains o with
  | [] => holds
  | outside => blocking { code := "recipient_not_allowed", outside := some outside }

mutual
/-- `locate_field/3`: the first field, in evaluation order, of a clause
with the verdict `kind`. -/
def locate (facts : Facts) (kind : Verdict) : Expr → Option String
  | .tt | .ff => none
  | .eq f _ | .member f _ | .subset f _ | .atMost f _ => some f
  | .all cs | .any cs => locateFirst facts kind cs

def locateFirst (facts : Facts) (kind : Verdict) : List Expr → Option String
  | [] => none
  | c :: cs =>
    if eval facts c == kind then (locate facts kind c).orElse fun _ => locateFirst facts kind cs
    else locateFirst facts kind cs
end

/-- `premise_binding_conditions/3` for one binding. A missing rule blocks
(B.4); so does an expression outside B.4, which `Registry.compile/1` never
lets through. -/
def conditionFindings (registry : Registry) (snapshot : Snapshot) (rule b : String) : Findings :=
  match (registry.ruleExpr? b rule).bind Expr.ofJVal with
  | none => blocking { code := "missing_operation_rule", binding := some b }
  | some e =>
    match eval snapshot.fact? e with
    | .true => holds
    | .false =>
      blocking { code := "binding_condition_false", binding := some b,
                 condition := locate snapshot.fact? .false e }
    | .unknown =>
      lacking { code := "missing_fact", fact := locate snapshot.fact? .unknown e,
                binding := some b }

/-- ρ_Γ(c), sorted. -/
def actualRecipients (registry : Registry) (snapshot : Snapshot) : List String :=
  sortStrings ((registry.environment? snapshot.environment).getD [])

/-- The premises of `run_admit/3`, `run_emit/3` and `run_handover/4`, in order. -/
def premiseFindings (registry : Registry) (snapshot : Snapshot) (rule : String) : List Findings :=
  let checked := checkedLabel rule snapshot
  let recipient := recipientFindings registry (actualRecipients registry snapshot) checked
  let conditions := checked.map (conditionFindings registry snapshot rule)
  if rule == "admit" then
    [quarantineFindings snapshot, workspaceFindings snapshot,
     basisFindings snapshot "has_operation_right",
     basisFindings snapshot "has_object_access_right", basisFindings snapshot "audit_path_ready",
     envFindings snapshot,
     labelInclusionFindings snapshot checked, recipient] ++ conditions
  else if rule == "emit" then
    [workspaceFindings snapshot, basisFindings snapshot "has_operation_right",
     basisFindings snapshot "audit_path_ready", envFindings snapshot, recipient] ++ conditions
  else
    [workspaceFindings snapshot, basisFindings snapshot "has_operation_right",
     basisFindings snapshot "audit_path_ready", envFindings snapshot,
     labelPreservationFindings snapshot checked,
     recipient] ++ conditions

/-! ## The proof tree (§ 2.5) -/

def mkPremise (name kind : String) (extra : List (String × JVal)) : Premise :=
  { name, kind, value := true,
    fields := [("name", .str name), ("kind", .str kind), ("value", .bool true)] ++ extra }

def basisPremise (snapshot : Snapshot) (n : String) : Premise :=
  let src := (snapshot.factSources.lookup n).getD ("", "")
  mkPremise n "fact" [("fact", .str n), ("source", .str src.1), ("source_kind", .str src.2)]

def conditionPremise (registry : Registry) (rule b : String) : Premise :=
  let j := (registry.ruleExpr? b rule).getD .null
  let refs := match Expr.ofJVal j with
    | some e => sortDedup e.fields
    | none => []
  mkPremise "binding_condition" "condition"
    [("binding", .str b), ("expression", j), ("fact_refs", strs refs)]

/-- `build_proof/4`: the premises in the order of § 4.3, § 4.5 and § 4.7;
`label_assignment` closes the `emit` tree. -/
def proofPremises (registry : Registry) (snapshot : Snapshot) (rule : String) : List Premise :=
  let checked := checkedLabel rule snapshot
  let workspace := mkPremise "workspace_contract_valid" "fact"
    [("fact", .str "workspace_contract_valid"), ("source", .str "workspace.valid")]
  let recipient := mkPremise "recipient_inclusion" "computed"
    [("actual_recipients", strs (actualRecipients registry snapshot)),
     ("allowed_recipients", strs (allowedRecipients registry checked))]
  let conditions := checked.map (conditionPremise registry rule)
  if rule == "admit" then
    [mkPremise "not_quarantine" "object_check"
       [("object", .str snapshot.objectRef), ("classification", .str "classified")],
     workspace, basisPremise snapshot "has_operation_right",
     basisPremise snapshot "has_object_access_right",
     basisPremise snapshot "audit_path_ready",
     basisPremise snapshot "environment_observers_complete",
     mkPremise "label_inclusion" "computed"
       [("object_labels", strs snapshot.objectLabels), ("checked_label", strs checked)],
     recipient] ++ conditions
  else if rule == "emit" then
    [workspace, basisPremise snapshot "has_operation_right",
     basisPremise snapshot "audit_path_ready",
     basisPremise snapshot "environment_observers_complete", recipient] ++ conditions ++
    [mkPremise "label_assignment" "computed"
       [("assigned_label", strs checked), ("checked_label", strs checked)]]
  else
    [workspace, basisPremise snapshot "has_operation_right",
     basisPremise snapshot "audit_path_ready",
     basisPremise snapshot "environment_observers_complete",
     mkPremise "label_preservation" "computed"
       [("workspace_bindings", strs snapshot.workspaceBindings), ("checked_label", strs checked)],
     recipient] ++ conditions

def buildProof (registry : Registry) (snapshot : Snapshot) (intent : Intent) : Proof :=
  { rule := intent.operation, conclusion := "permit", registryRef := registry.registryId,
    snapshotRef := snapshot.snapshotId, intentRef := intent.intentId,
    checkedLabel := checkedLabel intent.operation snapshot, premises :=
        proofPremises registry snapshot intent.operation }

/-! ## The decision (§ 4.4) -/

def blockersOf (fs : List Findings) : List Blocker := (fs.map (·.blockers)).flatten
def evidenceOf (fs : List Findings) : List Evidence := (fs.map (·.evidence)).flatten

/-- Known false beats unknown beats permit. -/
def decideRule (registry : Registry) (snapshot : Snapshot) (intent : Intent) : Decision :=
  let fs := premiseFindings registry snapshot intent.operation
  if !(blockersOf fs).isEmpty then .deny (blockersOf fs)
  else if !(evidenceOf fs).isEmpty then .indeterminate (evidenceOf fs)
  else .permit (buildProof registry snapshot intent)

/-- `decide/3`: `start` is unsupported before the snapshot is read; the
snapshot's environment must exist (`unknown_environment`); the output rules
need their prerequisites (#628). -/
def derive (registry : Registry) (snapshot : Snapshot) (intent : Intent) : Derived :=
  if !proofRules.contains intent.operation then .unsupported
  else if (registry.environment? snapshot.environment).isNone then .inputError "unknown_environment"
  else if outputOperations.contains intent.operation &&
      (snapshot.facts.lookup "output_content_digest").isNone then .inputError "emit_digest_missing"
  else if outputOperations.contains intent.operation && snapshot.classification != "classified" then
    .inputError "emit_object_not_classified"
  else .decision (decideRule registry snapshot intent)

end KomkiSpec
