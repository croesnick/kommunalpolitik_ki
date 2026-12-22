import KomkiSpec.Calculus
import KomkiSpec.EvaluatorSound
import KomkiSpec.Verify

/-!
# Soundness of `verify` (RFC 0003 A.7)

`verify_sound`: whatever tree is presented, `valid` implies that the intent's
operation is derivable under CONTRACT.md § 4.3 (`admit`), § 4.5 (`emit`),
§ 4.7 (`store`) or § 4.8 (`transfer`) from the registry and the snapshot
alone. `verify_sound_rfc` carries that over to the rules of RFC 0003: R.5.4
for Aufnahme, R.5.5 for Erzeugen, R.5.6 for Speicherung and Übergabe. The
forged trees of the audit (#477, #479, #480) and the output trees on a
quarantined object or without digest (#628) were counterexamples to exactly
this statement for the Elixir `verify`.

The proof follows the steps of CONTRACT.md § 5 in three layers:

1. `verify_eq_valid` splits a `valid` verdict into the steps.
2. Lemmas per step turn its check into the proposition it establishes
   about registry and snapshot: `*_iff` and `*_of_fitsSlot` for steps 1 and 3,
   `*_of_*Ok` for steps 4–8 and for the snapshot prerequisite of #628.
3. One lemma per premise of § 4.3, § 4.5, § 4.7 and § 4.8 names the steps
   it rests on (`*_of_steps`). A premise that several branches share has one
   lemma for all of them; the base facts share `baseFact_of_steps`.

`verify_admitDerivable`, `verify_emitDerivable` and `verify_handoverDerivable`
only assemble the layer-3 facts of their branch.

The checks in `Verify.lean` return `Bool`; a proof meets them as
`check … = true`, and `simp` turns `&&`, `==`, `.all` and `.contains` into
`∧`, `=`, `∀` and `∈`. The executable model works on lists, the calculus on
sets: a list `L` enters the calculus as the set of its elements, `{b | b ∈ L}`.
-/

namespace KomkiSpec

open Set

/-- The registry as the calculus sees it, Γ of R.5.1. -/
def Registry.rules (registry : Registry) : Rules String String where
  observers := {o | o ∈ registry.observers}
  readers b := {o | o ∈ registry.readersOf b}

theorem Registry.rules_wellFormed {registry : Registry}
    (wf : registry.WellFormed) : registry.rules.WellFormed :=
  fun b _ h => wf b _ h

/-- λ(x), the label of the object an Aufnahme takes in, as a set of bindings. -/
abbrev Snapshot.xLabel (snapshot : Snapshot) : Set String := {l | l ∈ snapshot.objectLabels}

/-- λ(y), the label of the output a `store` or `transfer` snapshot describes
(CONTRACT.md § 4.7): the same field as λ(x), read for the output. -/
abbrev Snapshot.yLabel (snapshot : Snapshot) : Set String := {l | l ∈ snapshot.objectLabels}

/-- B_W, the bindings of the workspace, as a set. -/
abbrev Snapshot.wBindings (snapshot : Snapshot) : Set String := {b | b ∈ snapshot.workspaceBindings}

/-- `recipient_inclusion` under the label `L`: the environment is registered,
and its observers ρ_Γ(σ) lie in R_Γ(L). -/
def RecipientsIncluded (registry : Registry) (snapshot : Snapshot) (L : Set String) : Prop :=
  ∃ env, registry.environment? snapshot.environment = some env ∧
      {o | o ∈ env} ⊆ recipients registry.rules L

/-- `binding_condition(b)` for the operation `a`, the P_b(σ) of R.5.2: b is
registered, it has a rule for `a` (a missing one forbids, § 4.3.9), and the
rule holds on the snapshot's facts as § 3 reads it. Stated without `eval` and
without `Registry.ruleExpr?`, which the model computes with. -/
def BindingCondition (registry : Registry) (snapshot : Snapshot) (a b : String) : Prop :=
  ∃ bd j e, registry.binding? b = some bd ∧ bd.operations.lookup a = some j ∧
    Expr.ofJVal j = some e ∧ Holds snapshot.fact? e

/-- The model computes `BindingCondition`. -/
theorem bindingCondition_iff {registry : Registry} {snapshot : Snapshot} {a b : String} :
    BindingCondition registry snapshot a b ↔
      ∃ j e, registry.ruleExpr? b a = some j ∧ Expr.ofJVal j = some e ∧
        eval snapshot.fact? e = .true := by
  simp only [BindingCondition, Registry.ruleExpr?, Option.bind_eq_some_iff, eval_true_iff]
  grind

/-- Admit is derivable (CONTRACT.md § 4.3), stated without `verify` and without
a tree: every field speaks about registry and snapshot only. One field per
premise of § 4.3; the four base facts share `baseFacts`. -/
structure AdmitDerivable (registry : Registry) (snapshot : Snapshot) : Prop where
  /-- § 4.3.1 `not_quarantine`, as step 5 checks it: `classified`, the only
  value besides `quarantine` that § 2.2 allows. -/
  notQuarantine : snapshot.classification = "classified"
  /-- § 4.3.2 `workspace_contract_valid`: Gültig_Γ(W). -/
  workspaceValid : snapshot.workspaceValid = true
  /-- § 4.3.3–6: the base facts of § 4.2 are present and `true`. -/
  baseFacts : ∀ n ∈ admitBaseFacts, snapshot.fact? n = some (.bool true)
  /-- § 4.3.7 `label_inclusion`: λ(x) ⊆ B_W. -/
  labelInclusion : snapshot.xLabel ⊆ snapshot.wBindings
  /-- § 4.3.8 `recipient_inclusion`: ρ_Γ(σ) ⊆ R_Γ(B_W). -/
  recipientInclusion : RecipientsIncluded registry snapshot snapshot.wBindings
  /-- § 4.3.9 `binding_condition(b)` for every b ∈ B_W. -/
  bindingConditions : ∀ b ∈ snapshot.wBindings, BindingCondition registry snapshot "admit" b

/-- Emit is derivable (CONTRACT.md § 4.5), stated like `AdmitDerivable`. The
assignment λ(y) := B_W (§ 4.5.7 `label_assignment`) is no condition on
registry and snapshot, so it has no field; `verify_emit_assigns` shows that
an accepted tree assigns exactly B_W. -/
structure EmitDerivable (registry : Registry) (snapshot : Snapshot) : Prop where
  /-- Snapshot prerequisite of § 4.5 (#628): the output has a content digest. -/
  digest : (snapshot.fact? "output_content_digest").isSome = true
  /-- Snapshot prerequisite of § 4.5 (#628): the object is `classified`. -/
  classified : snapshot.classification = "classified"
  /-- § 4.5.1 `workspace_contract_valid`: Gültig_Γ(W). -/
  workspaceValid : snapshot.workspaceValid = true
  /-- § 4.5.2–4: the base facts are present and `true`. -/
  baseFacts : ∀ n ∈ outputBaseFacts, snapshot.fact? n = some (.bool true)
  /-- § 4.5.5 `recipient_inclusion`: ρ_Γ(σ) ⊆ R_Γ(B_W). -/
  recipientInclusion : RecipientsIncluded registry snapshot snapshot.wBindings
  /-- § 4.5.6 `binding_condition(b)` for every b ∈ B_W. -/
  bindingConditions : ∀ b ∈ snapshot.wBindings, BindingCondition registry snapshot "emit" b

/-- Store (CONTRACT.md § 4.7) or transfer (§ 4.8) is derivable for the
operation `a`, stated like `AdmitDerivable`. Both branches have the same
premises; only the expressions of the bindings differ. -/
structure HandoverDerivable (registry : Registry) (snapshot : Snapshot) (a : String) : Prop where
  /-- Snapshot prerequisite of § 4.7 and § 4.8 (#628), as for `emit`. -/
  digest : (snapshot.fact? "output_content_digest").isSome = true
  /-- Snapshot prerequisite of § 4.7 and § 4.8 (#628), as for `emit`. -/
  classified : snapshot.classification = "classified"
  /-- 1 `workspace_contract_valid`: Gültig_Γ(W). -/
  workspaceValid : snapshot.workspaceValid = true
  /-- 2–4: the base facts are present and `true`. -/
  baseFacts : ∀ n ∈ outputBaseFacts, snapshot.fact? n = some (.bool true)
  /-- 5 `label_preservation`: B_W ⊆ λ(y). -/
  labelPreservation : snapshot.wBindings ⊆ snapshot.yLabel
  /-- 6 `recipient_inclusion`: ρ_Γ(σ) ⊆ R_Γ(λ(y)). -/
  recipientInclusion : RecipientsIncluded registry snapshot snapshot.yLabel
  /-- 7 `binding_condition(b)` for every b ∈ λ(y). -/
  bindingConditions : ∀ b ∈ snapshot.yLabel, BindingCondition registry snapshot a b

/-- Γ;S ⊢ a (A.7): the operation `a` is derivable from registry and snapshot,
by the premises of its rule branch. Any other operation is not derivable in
this model. -/
def Derivable (registry : Registry) (snapshot : Snapshot) : String → Prop
  | "admit" => AdmitDerivable registry snapshot
  | "emit" => EmitDerivable registry snapshot
  | "store" => HandoverDerivable registry snapshot "store"
  | "transfer" => HandoverDerivable registry snapshot "transfer"
  | _ => False

/-! ## Lists in the calculus -/

theorem mem_sortStrings {xs : List String} {a : String} : a ∈ sortStrings xs ↔ a ∈ xs := by
  unfold sortStrings; exact List.mem_mergeSort

/-- `allowedRecipients` computes R_Γ(L) exactly; the registry invariant
supplies the intersection with 𝒪 for a non-empty label. -/
theorem allowedRecipients_eq {registry : Registry} (wf : registry.WellFormed) (L : List String) :
    {o | o ∈ allowedRecipients registry L} = recipients registry.rules {b | b ∈ L} := by
  ext o
  cases L with
  | nil => simp [allowedRecipients, recipients, Registry.rules]
  | cons b bs =>
    simp [allowedRecipients, recipients, Registry.rules, mem_sortStrings]
    -- the only step that is not propositional logic: R_b ⊆ 𝒪
    have := wf b o
    tauto

/-- The checked label of each rule (CONTRACT.md § 2.4). -/
theorem checkedLabel_admit (snapshot : Snapshot) : checkedLabel "admit"
    snapshot = snapshot.workspaceBindings := by
  simp [checkedLabel, handoverOperations]

theorem checkedLabel_emit (snapshot : Snapshot) : checkedLabel "emit"
    snapshot = snapshot.workspaceBindings := by
  simp [checkedLabel, handoverOperations]

theorem checkedLabel_handover {snapshot : Snapshot} {a : String} (ha : a ∈ handoverOperations) :
    checkedLabel a snapshot = snapshot.objectLabels := by
  simp [checkedLabel, ha]

/-! ## Layer 1: a `valid` verdict, split into the steps of CONTRACT.md § 5 -/

section Steps

variable {registry : Registry} {snapshot : Snapshot} {intent : Intent} {proof : Proof}

/-- `verify` accepts exactly when every step passes. -/
theorem verify_eq_valid :
    verify registry snapshot intent proof = .valid ↔
      (outputOperations.contains intent.operation = true → outputInputOk snapshot = true) ∧  -- #628
      -- step 1
      referencesOk registry snapshot intent proof = true ∧
      sortStrings proof.checkedLabel = checkedLabel proof.rule snapshot ∧              -- step 2
      requiredSetOk proof.rule (checkedLabel proof.rule snapshot) proof.premises = true ∧  -- step 3
      -- steps 4–8
      proof.premises.all (premiseOk registry snapshot proof.rule) = true ∧
      proof.conclusion = "permit" := by                                     -- step 9
  unfold verify
  split_ifs <;> grind

/-! ## Layer 2: what each step establishes -/

/-- Before step 1, for an output operation (#628): the output has a digest,
and the object is `classified`. -/
theorem outputInput_of_outputInputOk (h : outputInputOk snapshot = true) :
    (snapshot.fact? "output_content_digest").isSome = true ∧
      snapshot.classification = "classified" := by
  simp_all [outputInputOk, Snapshot.fact?]

/-- Step 1: the tree names exactly these inputs, and its rule is the intent's operation. -/
theorem referencesOk_iff :
    referencesOk registry snapshot intent proof = true ↔
      proof.snapshotRef = snapshot.snapshotId ∧ proof.registryRef = registry.registryId ∧
      proof.intentRef = intent.intentId ∧ proof.rule ∈ proofRules ∧
        proof.rule = intent.operation := by
  grind [referencesOk]

/-- Step 3: every fixed slot of the rule is named, every binding of the
checked label has a condition, and every premise fits a slot. -/
theorem requiredSetOk_iff {rule : String} {B : List String} {ps : List Premise} :
    requiredSetOk rule B ps = true ↔
      (∀ n ∈ fixedPremises rule, ∃ p ∈ ps, p.name = n) ∧
      (∀ b ∈ B, b ∈ conditionBindings ps) ∧
      (∀ p ∈ ps, fitsSlot rule B p = true) := by
  grind [requiredSetOk]

theorem mem_conditionBindings {ps : List Premise} {b : String} :
    b ∈ conditionBindings ps ↔
      ∃ p ∈ ps, p.kind = "condition" ∧ p.name = "binding_condition" ∧
        p.strField? "binding" = some b := by
  grind [conditionBindings]

/-- Step 3: a fitting premise has the kind the table assigns to its name. -/
theorem kind_of_fitsSlot {rule : String} {B : List String} {p : Premise}
    (h : fitsSlot rule B p = true) : kindTable.lookup p.name = some p.kind := by
  simp_all [fitsSlot]

/-- Step 3: a fitting fact premise names the fact its slot names (#479). -/
theorem fact_of_fitsSlot {rule : String} {B : List String} {p : Premise}
    (h : fitsSlot rule B p = true) (hk : p.kind = "fact") :
    p.strField? "fact" = some p.name := by
  simp_all [fitsSlot]

variable {p : Premise}

/-- Step 4 for `workspace_contract_valid`: checked against `workspace.valid`. -/
theorem workspaceValid_of_factPremiseOk
    (hf : p.strField? "fact" = some "workspace_contract_valid")
    (h : factPremiseOk snapshot p = true) : snapshot.workspaceValid = true := by
  simp_all [factPremiseOk]

/-- Step 4 for any other fact: present in the snapshot, and `true` (#480). -/
theorem fact_of_factPremiseOk {n : String} (hf : p.strField? "fact" = some n)
    (hn : n ≠ "workspace_contract_valid") (h : factPremiseOk snapshot p = true) :
    snapshot.fact? n = some (.bool true) := by
  cases hv : snapshot.fact? n with
  | none => simp_all [factPremiseOk]
  | some v => cases v <;> simp_all [factPremiseOk]

/-- Step 5. -/
theorem classified_of_quarantineOk (h : quarantineOk snapshot p = true) :
    snapshot.classification = "classified" := by
  simp_all [quarantineOk]

/-- Step 6 for `admit`: λ(x) ⊆ B_W, recomputed from the snapshot. -/
theorem labelInclusion_of_labelInclusionOk (h : labelInclusionOk snapshot p = true) :
    snapshot.xLabel ⊆ snapshot.wBindings := by
  intro l hl
  simp_all [labelInclusionOk]

/-- Step 6 for `emit`: the claimed `assigned_label` is B_W as a set. -/
theorem assigned_of_labelAssignmentOk (h : labelAssignmentOk snapshot p = true) :
    ∃ xs ls, p.get? "assigned_label" = some (.arr xs) ∧ strings? xs = some ls ∧
      {l | l ∈ ls} = snapshot.wBindings := by
  unfold labelAssignmentOk at h
  simp only [Bool.and_eq_true] at h
  have hassign := h.1.1
  split at hassign
  · next xs hxs =>
    split at hassign
    · next ls hls =>
      refine ⟨xs, ls, hxs, hls, ?_⟩
      ext l
      rw [beq_iff_eq] at hassign
      simp [← hassign, sortDedup, List.mem_eraseDups, mem_sortStrings]
    · cases hassign
  · cases hassign

/-- Step 6 for `store` and `transfer`: B_W ⊆ λ(y), recomputed from the snapshot. -/
theorem labelPreservation_of_labelPreservationOk {rule : String}
    (h : labelPreservationOk snapshot rule p = true) : snapshot.wBindings ⊆ snapshot.yLabel := by
  intro b hb
  simp only [labelPreservationOk, checkedLabel, Bool.and_eq_true] at h
  obtain ⟨⟨⟨⟨hho, hall⟩, -⟩, -⟩, -⟩ := h
  simp only [hho, ite_true, List.all_eq_true, List.contains_iff_mem] at hall
  exact hall b hb

/-- Step 7: ρ_Γ(σ) ⊆ R_Γ(L) for the checked label L, recomputed from
registry and snapshot. -/
theorem recipientInclusion_of_recipientInclusionOk (wf : registry.WellFormed) {L : List String}
    (h : recipientInclusionOk registry snapshot L p = true) : RecipientsIncluded registry snapshot
      {b | b ∈ L} := by
  cases henv : registry.environment? snapshot.environment with
  | none => simp [recipientInclusionOk, henv] at h
  | some env =>
    refine ⟨env, henv, ?_⟩
    rw [← allowedRecipients_eq wf]
    intro o ho
    simp_all [recipientInclusionOk, mem_sortStrings]

/-- Step 8: the registry has an expression for `b` and the tree's rule, and it
evaluates to `true` on the snapshot (#477). -/
theorem condition_of_conditionOk {rule b : String} (hb : p.strField? "binding" = some b)
    (h : conditionOk registry snapshot rule p = true) : BindingCondition registry snapshot
      rule b := by
  cases hj : registry.ruleExpr? b rule with
  | none => simp [conditionOk, hb, hj] at h
  | some j =>
    cases he : Expr.ofJVal j with
    | none => simp [conditionOk, hb, hj, he] at h
    | some e => exact bindingCondition_iff.2 ⟨j, e, hj, he, by simp_all [conditionOk]⟩

end Steps

/-! ## The tables, checked by evaluation -/

theorem proofRules_cases {a : String} (h : a ∈ proofRules) :
    a = "admit" ∨ a = "emit" ∨ a = "transfer" ∨ a = "store" := by
  simpa [proofRules] using h

/-- Every rule has the slots `workspace_contract_valid` and `recipient_inclusion`. -/
theorem shared_slots : ∀ r ∈ proofRules,
    "workspace_contract_valid" ∈ fixedPremises r ∧ "recipient_inclusion" ∈ fixedPremises r := by
  decide

/-- The facts behind the base-fact premises of every rule. -/
theorem baseFacts_slots : ∀ r ∈ proofRules, ∀ n ∈ baseFacts r,
    n ∈ fixedPremises r ∧ kindTable.lookup n = some "fact" ∧ n ≠ "workspace_contract_valid" := by
  decide

theorem handover_slots : ∀ r ∈ handoverOperations,
    r ∈ proofRules ∧ r ∈ outputOperations ∧ "label_preservation" ∈ fixedPremises r ∧
      baseFacts r = outputBaseFacts := by
  decide

/-! ## Layer 3: each premise of § 4.3, § 4.5, § 4.7 and § 4.8, from the steps
that check it

Throughout this section, steps 3–8 have passed for the premises `ps` of a
tree for `rule`. -/

section Premises

variable {registry : Registry} {snapshot : Snapshot} {rule : String} {ps : List Premise}
  (hreq : requiredSetOk rule (checkedLabel rule snapshot) ps = true)
  (hall : ps.all (premiseOk registry snapshot rule) = true)
include hreq hall

/-- Step 3 hands every fixed slot to steps 4–8: the slot holds a premise of
its name, with the kind the table assigns, that passed its check. -/
theorem fixed_slot {n k : String} (hn : n ∈ fixedPremises rule)
    (hk : kindTable.lookup n = some k) :
    ∃ p ∈ ps, p.name = n ∧ p.kind = k ∧ fitsSlot rule (checkedLabel rule snapshot) p = true ∧
      premiseOk registry snapshot rule p = true := by
  obtain ⟨hfixed, -, hfit⟩ := requiredSetOk_iff.1 hreq
  obtain ⟨p, hp, hname⟩ := hfixed n hn
  have hkind : p.kind = k := by
    have := kind_of_fitsSlot (hfit p hp)
    rw [hname, hk] at this
    exact (Option.some.inj this).symm
  exact ⟨p, hp, hname, hkind, hfit p hp, List.all_eq_true.1 hall p hp⟩

/-- § 4.3.1, from steps 3 and 5. -/
theorem notQuarantine_of_steps (hr : rule = "admit") : snapshot.classification = "classified" := by
  obtain ⟨p, -, -, hk, -, hok⟩ :=
    fixed_slot hreq hall (n := "not_quarantine") (by subst hr; decide) rfl
  exact classified_of_quarantineOk (p := p) (by simpa [premiseOk, hk] using hok)

/-- § 4.3.2, § 4.5.1, § 4.7.1 and § 4.8.1, from steps 3 and 4. -/
theorem workspaceValid_of_steps (hr : rule ∈ proofRules) : snapshot.workspaceValid = true := by
  obtain ⟨p, -, hn, hk, hfit, hok⟩ :=
    fixed_slot hreq hall (n := "workspace_contract_valid") (shared_slots rule hr).1 rfl
  exact workspaceValid_of_factPremiseOk (hn ▸ fact_of_fitsSlot hfit hk)
    (by simpa [premiseOk, hk] using hok)

/-- § 4.3.3–6, § 4.5.2–4, § 4.7.2–4 and § 4.8.2–4, from steps 3 and 4. -/
theorem baseFact_of_steps (hr : rule ∈ proofRules) {n : String} (hn : n ∈ baseFacts rule) :
    snapshot.fact? n = some (.bool true) := by
  obtain ⟨hfixed, hslot, hne⟩ := baseFacts_slots rule hr n hn
  obtain ⟨p, -, hname, hk, hfit, hok⟩ := fixed_slot hreq hall hfixed hslot
  exact fact_of_factPremiseOk (hname ▸ fact_of_fitsSlot hfit hk) hne
    (by simpa [premiseOk, hk] using hok)

/-- § 4.3.7, from steps 3 and 6. -/
theorem labelInclusion_of_steps (hr : rule = "admit") : snapshot.xLabel ⊆ snapshot.wBindings := by
  obtain ⟨p, -, hn, hk, -, hok⟩ :=
    fixed_slot hreq hall (n := "label_inclusion") (by subst hr; decide) rfl
  exact labelInclusion_of_labelInclusionOk (p := p) (by simpa [premiseOk, hk, hn] using hok)

/-- § 4.5.7, from steps 3 and 6: the tree's `label_assignment` assigns B_W. -/
theorem assigned_of_steps (hr : rule = "emit") :
    ∃ p ∈ ps, p.name = "label_assignment" ∧ ∃ xs ls,
      p.get? "assigned_label" = some (.arr xs) ∧ strings? xs = some ls ∧
        {l | l ∈ ls} = snapshot.wBindings := by
  obtain ⟨p, hp, hn, hk, -, hok⟩ :=
    fixed_slot hreq hall (n := "label_assignment") (by subst hr; decide) rfl
  subst hr
  exact ⟨p, hp, hn, assigned_of_labelAssignmentOk (by simpa [premiseOk, hk, hn] using hok)⟩

/-- § 4.7.5 and § 4.8.5, from steps 3 and 6. -/
theorem labelPreservation_of_steps (hr : rule ∈ handoverOperations) : snapshot.wBindings
    ⊆ snapshot.yLabel := by
  obtain ⟨p, -, hn, hk, -, hok⟩ :=
    fixed_slot hreq hall (n := "label_preservation") (handover_slots rule hr).2.2.1 rfl
  exact labelPreservation_of_labelPreservationOk (p := p) (rule := rule)
    (by simpa [premiseOk, hk, hn] using hok)

/-- § 4.3.8, § 4.5.5, § 4.7.6 and § 4.8.6, from steps 3 and 7, under the
checked label of the rule. -/
theorem recipientInclusion_of_steps (wf : registry.WellFormed) (hr : rule ∈ proofRules) :
    RecipientsIncluded registry snapshot {b | b ∈ checkedLabel rule snapshot} := by
  obtain ⟨p, -, hn, hk, -, hok⟩ :=
    fixed_slot hreq hall (n := "recipient_inclusion") (shared_slots rule hr).2 rfl
  exact recipientInclusion_of_recipientInclusionOk (p := p) wf
    (by simpa [premiseOk, hk, hn] using hok)

/-- § 4.3.9, § 4.5.6, § 4.7.7 and § 4.8.7, from steps 3 and 8, for every
binding of the checked label. -/
theorem condition_of_steps {b : String} (hb : b ∈ checkedLabel rule snapshot) :
    BindingCondition registry snapshot rule b := by
  obtain ⟨-, hcond, -⟩ := requiredSetOk_iff.1 hreq
  obtain ⟨p, hp, hk, -, hbind⟩ := mem_conditionBindings.1 (hcond b hb)
  exact condition_of_conditionOk hbind
    (by simpa [premiseOk, hk] using List.all_eq_true.1 hall p hp)

end Premises

/-! ## Assembly -/

variable {registry : Registry} {snapshot : Snapshot} {intent : Intent} {proof : Proof}

/-- A tree `verify` accepts has the intent's operation as its rule, and an
output operation's snapshot has passed the prerequisite of #628. -/
theorem verify_rule (h : verify registry snapshot intent proof = .valid) :
    proof.rule = intent.operation ∧ intent.operation ∈ proofRules ∧
      (intent.operation ∈ outputOperations → outputInputOk snapshot = true) := by
  obtain ⟨hin, hrefs, -⟩ := verify_eq_valid.1 h
  obtain ⟨-, -, -, hmem, hop⟩ := referencesOk_iff.1 hrefs
  exact ⟨hop, hop ▸ hmem, fun ho => hin (List.contains_iff_mem.2 ho)⟩

/-- A tree `verify` accepts for an Aufnahme makes admit derivable: each premise
of § 4.3 from the steps that check it. -/
theorem verify_admitDerivable (wf : registry.WellFormed) (hop : intent.operation = "admit")
    (h : verify registry snapshot intent proof = .valid) : AdmitDerivable registry snapshot := by
  obtain ⟨-, -, -, hreq, hall, -⟩ := verify_eq_valid.1 h
  have hr : proof.rule = "admit" := (verify_rule h).1.trans hop
  rw [hr] at hreq hall
  have hrec := recipientInclusion_of_steps hreq hall wf (by decide)
  rw [checkedLabel_admit] at hrec
  exact {
    notQuarantine := notQuarantine_of_steps hreq hall rfl
    workspaceValid := workspaceValid_of_steps hreq hall (by decide)
    baseFacts := fun _ hn => baseFact_of_steps hreq hall (by decide) hn
    labelInclusion := labelInclusion_of_steps hreq hall rfl
    recipientInclusion := hrec
    bindingConditions := fun _ hb =>
      condition_of_steps hreq hall (by rw [checkedLabel_admit]; exact hb) }

/-- A tree `verify` accepts for an Erzeugen makes emit derivable: the
prerequisite of #628 and each premise of § 4.5 from the steps that check it. -/
theorem verify_emitDerivable (wf : registry.WellFormed) (hop : intent.operation = "emit")
    (h : verify registry snapshot intent proof = .valid) : EmitDerivable registry snapshot := by
  obtain ⟨-, -, -, hreq, hall, -⟩ := verify_eq_valid.1 h
  obtain ⟨hr, -, hin⟩ := verify_rule h
  have hpre := outputInput_of_outputInputOk (hin (by rw [hop]; decide))
  rw [hr, hop] at hreq hall
  have hrec := recipientInclusion_of_steps hreq hall wf (by decide)
  rw [checkedLabel_emit] at hrec
  exact {
    digest := hpre.1
    classified := hpre.2
    workspaceValid := workspaceValid_of_steps hreq hall (by decide)
    baseFacts := fun _ hn => baseFact_of_steps hreq hall (by decide) hn
    recipientInclusion := hrec
    bindingConditions := fun _ hb =>
      condition_of_steps hreq hall (by rw [checkedLabel_emit]; exact hb) }

/-- A tree `verify` accepts for a Speicherung or Übergabe makes store or
transfer derivable: the prerequisite of #628 and each premise of § 4.7 or
§ 4.8 from the steps that check it. -/
theorem verify_handoverDerivable (wf : registry.WellFormed)
    (hop : intent.operation ∈ handoverOperations)
    (h : verify registry snapshot intent proof = .valid) : HandoverDerivable registry snapshot
      intent.operation := by
  obtain ⟨-, -, -, hreq, hall, -⟩ := verify_eq_valid.1 h
  obtain ⟨hr, hmem, hin⟩ := verify_rule h
  obtain ⟨-, hout, -, hbase⟩ := handover_slots _ hop
  have hpre := outputInput_of_outputInputOk (hin hout)
  rw [hr] at hreq hall
  have hrec := recipientInclusion_of_steps hreq hall wf hmem
  rw [checkedLabel_handover hop] at hrec
  exact {
    digest := hpre.1
    classified := hpre.2
    workspaceValid := workspaceValid_of_steps hreq hall hmem
    baseFacts := fun _ hn => baseFact_of_steps hreq hall hmem (hbase ▸ hn)
    labelPreservation := labelPreservation_of_steps hreq hall hop
    recipientInclusion := hrec
    bindingConditions := fun _ hb =>
      condition_of_steps hreq hall (by rw [checkedLabel_handover hop]; exact hb) }

/-- Main theorem (A.7): whatever tree is presented, if `verify` accepts it, the
intent's operation is derivable from registry and snapshot alone. -/
theorem verify_sound (wf : registry.WellFormed)
    (h : verify registry snapshot intent proof = .valid) :
    Derivable registry snapshot intent.operation := by
  obtain ⟨-, hmem, -⟩ := verify_rule h
  rcases proofRules_cases hmem with hop | hop | hop | hop
  · rw [hop]; exact verify_admitDerivable wf hop h
  · rw [hop]; exact verify_emitDerivable wf hop h
  · have := verify_handoverDerivable wf (by rw [hop]; decide) h
    rw [hop] at this ⊢; exact this
  · have := verify_handoverDerivable wf (by rw [hop]; decide) h
    rw [hop] at this ⊢; exact this

/-- What an accepted tree says about itself holds: it names exactly these
inputs, its rule is the intent's operation, it concludes `permit`, and the
label it checked is the checked label of that operation: B_W for `admit` and
`emit`, λ(y) for `store` and `transfer`. -/
theorem verify_valid_tree (h : verify registry snapshot intent proof = .valid) :
    proof.registryRef = registry.registryId ∧ proof.snapshotRef = snapshot.snapshotId ∧
    proof.intentRef = intent.intentId ∧ proof.rule = intent.operation ∧
      proof.conclusion = "permit" ∧
    {b | b ∈ proof.checkedLabel} = {b | b ∈ checkedLabel intent.operation snapshot} := by
  obtain ⟨-, hrefs, hlab, -, -, hconcl⟩ := verify_eq_valid.1 h
  obtain ⟨hsnap, hreg, hint, -, hop⟩ := referencesOk_iff.1 hrefs
  refine ⟨hreg, hsnap, hint, hop, hconcl, ?_⟩
  ext b
  simp [← hop, ← hlab, mem_sortStrings]

/-- R.5.5 for `emit`: an accepted tree assigns λ(y) := B_W. Its
`label_assignment` premise names B_W as the assigned label, as a set. -/
theorem verify_emit_assigns (hop : intent.operation = "emit")
    (h : verify registry snapshot intent proof = .valid) :
    ∃ p ∈ proof.premises, p.name = "label_assignment" ∧ ∃ xs ls,
      p.get? "assigned_label" = some (.arr xs) ∧ strings? xs = some ls ∧
        {l | l ∈ ls} = snapshot.wBindings := by
  obtain ⟨-, -, -, hreq, hall, -⟩ := verify_eq_valid.1 h
  exact assigned_of_steps hreq hall ((verify_rule h).1.trans hop)

/-! ## From CONTRACT.md § 4 to the rules of RFC 0003 R.5.4–R.5.6 -/

/-- The Verarbeitungssituation Aufnahme(x, W) of R.5.4, read from the snapshot.
Basis_Γ(σ) collects what § 4.3 checks besides the recipient test and the
conditions: x is not in quarantine (R.5.4), Gültig_Γ(W), the base facts of
§ 4.2, and a known environment (unknown recipients are missing evidence,
not ∅, R.5.1). ρ_Γ(σ) is that environment's observers. P_b(σ): b's admit rule
holds; a binding without one fails (CONTRACT.md § 2.1). -/
def admitSituation (registry : Registry) (snapshot : Snapshot) : Situation String String where
  base := snapshot.classification = "classified" ∧ snapshot.workspaceValid = true ∧
    (∀ n ∈ admitBaseFacts, snapshot.fact? n = some (.bool true)) ∧
    ∃ env, registry.environment? snapshot.environment = some env
  actualRecipients := {o | ∃ env, registry.environment? snapshot.environment = some env ∧ o ∈ env}
  condition := BindingCondition registry snapshot "admit"

/-- The Verarbeitungssituation of an output operation `a` (Erzeugen R.5.5,
Speicherung and Übergabe R.5.6), read from the snapshot. Basis_Γ(σ): the
snapshot prerequisite of #628 (a digest that identifies the output, a
classified object), Gültig_Γ(W), the base facts of § 4.5 and a known
environment. ρ_Γ(σ) is that environment's observers: the room's for `emit`,
the store's or the target's for `store` and `transfer`. P_b(σ): b's rule for
`a` holds. -/
def outputSituation (registry : Registry) (snapshot : Snapshot)
    (a : String) : Situation String String where
  base := (snapshot.fact? "output_content_digest").isSome = true ∧
      snapshot.classification = "classified" ∧
    snapshot.workspaceValid = true ∧ (∀ n ∈ outputBaseFacts, snapshot.fact? n = some (.bool true)) ∧
    ∃ env, registry.environment? snapshot.environment = some env
  actualRecipients := {o | ∃ env, registry.environment? snapshot.environment = some env ∧ o ∈ env}
  condition := BindingCondition registry snapshot a

/-- The recipient test of a situation that observes the snapshot's environment. -/
theorem recipientsIncluded_iff {registry : Registry} {snapshot : Snapshot} {L : Set String} :
    RecipientsIncluded registry snapshot L ↔
      (∃ env, registry.environment? snapshot.environment = some env) ∧
        {o | ∃ env, registry.environment? snapshot.environment = some env ∧ o ∈ env} ⊆
          recipients registry.rules L := by
  constructor
  · rintro ⟨env, henv, hrec⟩
    refine ⟨⟨env, henv⟩, fun o ⟨env', henv', ho⟩ => ?_⟩
    rw [henv] at henv'
    cases henv'
    exact hrec ho
  · rintro ⟨⟨env, henv⟩, hrec⟩
    exact ⟨env, henv, fun o ho => hrec ⟨env, henv, ho⟩⟩

/-- CONTRACT.md § 4.3 and the Aufnahme rule of R.5.4 say the same: admit is
derivable exactly when W may take in x. -/
theorem admitDerivable_iff_mayAdmit :
    AdmitDerivable registry snapshot ↔
      MayAdmit registry.rules (snapshot.workspaceValid = true) snapshot.xLabel snapshot.wBindings
        (admitSituation registry snapshot) := by
  constructor
  · intro h
    obtain ⟨⟨env, henv⟩, hrec⟩ := recipientsIncluded_iff.1 h.recipientInclusion
    exact ⟨h.workspaceValid, h.labelInclusion,
      ⟨h.notQuarantine, h.workspaceValid, h.baseFacts, env, henv⟩, hrec, h.bindingConditions⟩
  · rintro ⟨-, hlab, ⟨hc, hv, hbase, henv⟩, hrec, hcond⟩
    exact ⟨hc, hv, hbase, hlab, recipientsIncluded_iff.2 ⟨henv, hrec⟩, hcond⟩

/-- CONTRACT.md § 4.5 and the Erzeugen rule say the same: emit is derivable
exactly when W may produce y with the normal assignment λ(y) = B_W. -/
theorem emitDerivable_iff_mayEmit :
    EmitDerivable registry snapshot ↔
      MayEmit registry.rules snapshot.wBindings snapshot.wBindings
        (outputSituation registry snapshot "emit") := by
  constructor
  · intro h
    obtain ⟨⟨env, henv⟩, hrec⟩ := recipientsIncluded_iff.1 h.recipientInclusion
    exact ⟨subset_rfl,
      ⟨h.digest, h.classified, h.workspaceValid, h.baseFacts, env, henv⟩, hrec, h.bindingConditions⟩
  · rintro ⟨-, ⟨hd, hc, hv, hbase, henv⟩, hrec, hcond⟩
    exact ⟨hd, hc, hv, hbase, recipientsIncluded_iff.2 ⟨henv, hrec⟩, hcond⟩

/-- CONTRACT.md § 4.7 and § 4.8 and the rule of R.5.6 say the same: store or
transfer is derivable exactly when y may leave W under λ(y). -/
theorem handoverDerivable_iff_mayHandover {a : String} :
    HandoverDerivable registry snapshot a ↔
      MayHandover registry.rules snapshot.wBindings snapshot.yLabel
        (outputSituation registry snapshot a) := by
  constructor
  · intro h
    obtain ⟨⟨env, henv⟩, hrec⟩ := recipientsIncluded_iff.1 h.recipientInclusion
    exact ⟨h.labelPreservation,
      ⟨h.digest, h.classified, h.workspaceValid, h.baseFacts, env, henv⟩, hrec, h.bindingConditions⟩
  · rintro ⟨hlab, ⟨hd, hc, hv, hbase, henv⟩, hrec, hcond⟩
    exact ⟨hd, hc, hv, hbase, hlab, recipientsIncluded_iff.2 ⟨henv, hrec⟩, hcond⟩

/-- The rule of RFC 0003 for the operation `a`, in the situation the snapshot
describes: R.5.4 for `admit`, R.5.5 with the normal assignment λ(y) = B_W for
`emit`, R.5.6 for `store` and `transfer`. -/
def MayPerform (registry : Registry) (snapshot : Snapshot) : String → Prop
  | "admit" =>
    MayAdmit registry.rules (snapshot.workspaceValid = true) snapshot.xLabel snapshot.wBindings
      (admitSituation registry snapshot)
  | "emit" =>
    MayEmit registry.rules snapshot.wBindings snapshot.wBindings
      (outputSituation registry snapshot "emit")
  | "store" =>
    MayHandover registry.rules snapshot.wBindings snapshot.yLabel
      (outputSituation registry snapshot "store")
  | "transfer" =>
    MayHandover registry.rules snapshot.wBindings snapshot.yLabel
      (outputSituation registry snapshot "transfer")
  | _ => False

/-- CONTRACT.md § 4 and RFC 0003 R.5.4–R.5.6 say the same for every operation. -/
theorem derivable_iff_mayPerform {a : String} : Derivable registry snapshot a ↔
    MayPerform registry snapshot a := by
  unfold Derivable MayPerform
  split
  · exact admitDerivable_iff_mayAdmit
  · exact emitDerivable_iff_mayEmit
  · exact handoverDerivable_iff_mayHandover
  · exact handoverDerivable_iff_mayHandover
  · rfl

/-- A.7, through the checker: whatever tree is presented, if `verify` accepts
it, the rule of RFC 0003 for the intent's operation holds. For an Aufnahme,
W may take in x (R.5.4). -/
theorem verify_sound_rfc (wf : registry.WellFormed)
    (h : verify registry snapshot intent proof = .valid) :
    MayPerform registry snapshot intent.operation :=
  derivable_iff_mayPerform.1 (verify_sound wf h)

/-- The label an operation starts from on a modelled path (A.3): λ(x) for an
Aufnahme, B_W for the outputs of the room. -/
def Snapshot.labelBefore (snapshot : Snapshot) : String → Set String
  | "admit" => snapshot.xLabel
  | _ => snapshot.wBindings

/-- The label an operation leads to: B_W for an Aufnahme and for Erzeugen
(λ(y) := B_W), λ(y) for Speicherung and Übergabe. -/
def Snapshot.labelAfter (snapshot : Snapshot) : String → Set String
  | "store" => snapshot.yLabel
  | "transfer" => snapshot.yLabel
  | _ => snapshot.wBindings

/-- The rule of an operation makes it a regular step of A.3. -/
theorem MayPerform.step {a : String} (h : MayPerform registry snapshot a) :
    Step registry.rules (snapshot.labelBefore a) (snapshot.labelAfter a) := by
  unfold MayPerform at h
  unfold Snapshot.labelBefore Snapshot.labelAfter
  split at h
  · exact .admit h
  · exact .emit h
  · exact .handover h
  · exact .handover h
  · exact h.elim

/-- An operation that `verify` accepts is a regular step of A.3: an Aufnahme
from λ(x) to B_W, an Erzeugen from B_W to λ(y) = B_W, a Speicherung or
Übergabe from B_W to λ(y). -/
theorem verify_step (wf : registry.WellFormed)
    (h : verify registry snapshot intent proof = .valid) :
    Step registry.rules (snapshot.labelBefore intent.operation)
    (snapshot.labelAfter intent.operation) :=
  (verify_sound_rfc wf h).step

/-- A.3 at the engine: an object x taken into a room reaches, through a
verified `store` or `transfer` out of the same room, only observers in
R_Γ(λ(x)). The two accepted trees form a path of the calculus, from λ(x)
over B_W to λ(y). Both snapshots name the same B_W because B_W is fixed
(RFC 4.1); keeping it fixed is the mediator's duty, not the engine's. -/
theorem handover_within_admitted {snapshot₁ snapshot₂ : Snapshot} {intent₁ intent₂ : Intent}
    {proof₁ proof₂ : Proof}
    (wf : registry.WellFormed)
    (hop₁ : intent₁.operation = "admit") (hA : verify registry snapshot₁ intent₁ proof₁ = .valid)
    (hop₂ : intent₂.operation ∈ handoverOperations)
    (hH : verify registry snapshot₂ intent₂ proof₂ = .valid)
    (hW : snapshot₂.workspaceBindings = snapshot₁.workspaceBindings)
    {env : List String} (henv : registry.environment? snapshot₂.environment = some env)
    {o : String} (ho : o ∈ env) :
    o ∈ recipients registry.rules snapshot₁.xLabel := by
  have hadmit := admitDerivable_iff_mayAdmit.1 (verify_admitDerivable wf hop₁ hA)
  have hhand := handoverDerivable_iff_mayHandover.1 (verify_handoverDerivable wf hop₂ hH)
  rw [Snapshot.wBindings, hW] at hhand
  have p : Path registry.rules snapshot₁.xLabel snapshot₂.yLabel :=
    .tail (.single (.admit hadmit)) (.handover hhand)
  by_contra hno
  exact no_forbidden_recipient registry.rules (outputSituation registry snapshot₂ intent₂.operation)
      hno p ⟨env, henv, ho⟩
    hhand.permitted

end KomkiSpec
