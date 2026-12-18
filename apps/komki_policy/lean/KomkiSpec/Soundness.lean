import KomkiSpec.Calculus
import KomkiSpec.Verify

/-!
# Soundness of `verify` for `admit` (RFC 0003 A.7)

`verify_sound`: whatever tree is presented, `valid` implies that the intent's
operation is derivable under CONTRACT.md § 4.3 from the registry and the
snapshot alone. `verify_sound_rfc` carries that over to the Aufnahme rule of
R.5.4. The forged trees of the audit (#477, #479, #480) were counterexamples
to exactly this statement for the Elixir `verify`.

The proof follows the steps of CONTRACT.md § 5 in three layers:

1. `verify_eq_valid` splits a `valid` verdict into the steps.
2. Lemmas per step turn its check into the proposition it establishes
   about registry and snapshot: `*_iff` and `*_of_fitsSlot` for steps 1 and 3,
   `*_of_*Ok` for steps 4–8.
3. One lemma per premise of § 4.3 names the steps it rests on (`*_of_steps`);
   the four base facts share `baseFact_of_steps`.

`verify_admitDerivable` only assembles the layer-3 facts.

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

/-- λ(x), the label of the object, as a set of bindings. -/
abbrev Snapshot.xLabel (snapshot : Snapshot) : Set String := {l | l ∈ snapshot.objectLabels}

/-- B_W, the bindings of the workspace, as a set. -/
abbrev Snapshot.wBindings (snapshot : Snapshot) : Set String := {b | b ∈ snapshot.workspaceBindings}

/-- § 4.3.8 `recipient_inclusion`: the environment is registered, and its
observers ρ_Γ(c) lie in R_Γ(B_W). -/
def RecipientsIncluded (registry : Registry) (snapshot : Snapshot) : Prop :=
  ∃ env, registry.environment? snapshot.environment = some env ∧
    {o | o ∈ env} ⊆ recipients registry.rules snapshot.wBindings

/-- § 4.3.9 `binding_condition(b)`, the P_b(c) of R.5.2: b has an admit
expression, and it evaluates to `true` on the snapshot. -/
def AdmitCondition (registry : Registry) (snapshot : Snapshot) (b : String) : Prop :=
  ∃ j e, registry.ruleExpr? b "admit" = some j ∧ Expr.ofJVal j = some e ∧
      eval snapshot.fact? e = .true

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
  /-- § 4.3.8 `recipient_inclusion`: ρ_Γ(c) ⊆ R_Γ(B_W). -/
  recipientInclusion : RecipientsIncluded registry snapshot
  /-- § 4.3.9 `binding_condition(b)` for every b ∈ B_W. -/
  bindingConditions : ∀ b ∈ snapshot.wBindings, AdmitCondition registry snapshot b

/-- Γ;S ⊢ a (A.7): the operation `a` is derivable from registry and snapshot.
Each modelled rule branch adds its case; any other operation is not derivable
in this model. -/
def Derivable (registry : Registry) (snapshot : Snapshot) : String → Prop
  | "admit" => AdmitDerivable registry snapshot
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

/-! ## Layer 1: a `valid` verdict, split into the steps of CONTRACT.md § 5 -/

section Steps

variable {registry : Registry} {snapshot : Snapshot} {intent : Intent} {proof : Proof}

/-- `verify` accepts exactly when every step passes. -/
theorem verify_eq_valid :
    verify registry snapshot intent proof = .valid ↔
      referencesOk registry snapshot intent proof = true ∧                          -- step 1
      proof.rule = "admit" ∧                                     -- the modelled branch
      sortStrings proof.checkedLabel = snapshot.workspaceBindings ∧     -- step 2
      requiredSetOk snapshot.workspaceBindings proof.premises = true ∧  -- step 3
      proof.premises.all (premiseOk registry snapshot) = true ∧                -- steps 4–8
      proof.conclusion = "permit" := by                          -- step 9
  unfold verify
  split_ifs <;> grind

/-! ## Layer 2: what each step establishes -/

/-- Step 1: the tree names exactly these inputs, and its rule is the intent's operation. -/
theorem referencesOk_iff :
    referencesOk registry snapshot intent proof = true ↔
      proof.snapshotRef = snapshot.snapshotId ∧ proof.registryRef = registry.registryId ∧
      proof.intentRef = intent.intentId ∧ proof.rule ∈ proofRules ∧
        proof.rule = intent.operation := by
  grind [referencesOk]

/-- Step 3: every fixed slot is named, every binding has a condition, and
every premise fits a slot. -/
theorem requiredSetOk_iff {B : List String} {ps : List Premise} :
    requiredSetOk B ps = true ↔
      (∀ n ∈ admitFixed, ∃ p ∈ ps, p.name = n) ∧
      (∀ b ∈ B, b ∈ conditionBindings ps) ∧
      (∀ p ∈ ps, fitsSlot B p = true) := by
  grind [requiredSetOk]

theorem mem_conditionBindings {ps : List Premise} {b : String} :
    b ∈ conditionBindings ps ↔
      ∃ p ∈ ps, p.kind = "condition" ∧ p.name = "binding_condition" ∧
        p.strField? "binding" = some b := by
  grind [conditionBindings]

/-- Step 3: a fitting premise has the kind the table assigns to its name. -/
theorem kind_of_fitsSlot {B : List String} {p : Premise} (h : fitsSlot B p = true) :
    kindTable.lookup p.name = some p.kind := by
  simp_all [fitsSlot]

/-- Step 3: a fitting fact premise names the fact its slot names (#479). -/
theorem fact_of_fitsSlot {B : List String} {p : Premise} (h : fitsSlot B p = true)
    (hk : p.kind = "fact") : p.strField? "fact" = some p.name := by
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

/-- Step 6: λ(x) ⊆ B_W, recomputed from the snapshot. -/
theorem labelInclusion_of_labelInclusionOk (h : labelInclusionOk snapshot p = true) :
    snapshot.xLabel ⊆ snapshot.wBindings := by
  intro l hl
  simp_all [labelInclusionOk]

/-- Step 7: ρ_Γ(c) ⊆ R_Γ(B_W), recomputed from registry and snapshot. -/
theorem recipientInclusion_of_recipientInclusionOk (wf : registry.WellFormed)
    (h : recipientInclusionOk registry snapshot p = true) : RecipientsIncluded registry
      snapshot := by
  cases henv : registry.environment? snapshot.environment with
  | none => simp [recipientInclusionOk, henv] at h
  | some env =>
    refine ⟨env, henv, ?_⟩
    rw [← allowedRecipients_eq wf]
    intro o ho
    simp_all [recipientInclusionOk, mem_sortStrings]

/-- Step 8: the registry has an admit expression for `b`, and it evaluates
to `true` on the snapshot (#477). -/
theorem condition_of_conditionOk {b : String} (hb : p.strField? "binding" = some b)
    (h : conditionOk registry snapshot p = true) : AdmitCondition registry snapshot b := by
  cases hj : registry.ruleExpr? b "admit" with
  | none => simp [conditionOk, hb, hj] at h
  | some j =>
    cases he : Expr.ofJVal j with
    | none => simp [conditionOk, hb, hj, he] at h
    | some e => exact ⟨j, e, hj, he, by simp_all [conditionOk]⟩

end Steps

/-- The table facts behind § 4.3.3–6, checked by evaluation. -/
theorem baseFacts_slots : ∀ n ∈ admitBaseFacts,
    n ∈ admitFixed ∧ kindTable.lookup n = some "fact" ∧ n ≠ "workspace_contract_valid" := by
  decide

/-! ## Layer 3: each premise of § 4.3, from the steps that check it

Throughout this section, steps 3–8 have passed for the premises `ps`. -/

section Premises

variable {registry : Registry} {snapshot : Snapshot} {ps : List Premise}
  (hreq : requiredSetOk snapshot.workspaceBindings ps = true)
  (hall : ps.all (premiseOk registry snapshot) = true)
include hreq hall

/-- Step 3 hands every fixed slot to steps 4–8: the slot holds a premise of
its name, with the kind the table assigns, that passed its check. -/
theorem fixed_slot {n k : String} (hn : n ∈ admitFixed) (hk : kindTable.lookup n = some k) :
    ∃ p ∈ ps, p.name = n ∧ p.kind = k ∧ fitsSlot snapshot.workspaceBindings p = true ∧
      premiseOk registry snapshot p = true := by
  obtain ⟨hfixed, -, hfit⟩ := requiredSetOk_iff.1 hreq
  obtain ⟨p, hp, hname⟩ := hfixed n hn
  have hkind : p.kind = k := by
    have := kind_of_fitsSlot (hfit p hp)
    rw [hname, hk] at this
    exact (Option.some.inj this).symm
  exact ⟨p, hp, hname, hkind, hfit p hp, List.all_eq_true.1 hall p hp⟩

/-- § 4.3.1, from steps 3 and 5. -/
theorem notQuarantine_of_steps : snapshot.classification = "classified" := by
  obtain ⟨p, -, -, hk, -, hok⟩ :=
    fixed_slot hreq hall (n := "not_quarantine") (by decide) rfl
  exact classified_of_quarantineOk (p := p) (by simpa [premiseOk, hk] using hok)

/-- § 4.3.2, from steps 3 and 4. -/
theorem workspaceValid_of_steps : snapshot.workspaceValid = true := by
  obtain ⟨p, -, hn, hk, hfit, hok⟩ :=
    fixed_slot hreq hall (n := "workspace_contract_valid") (by decide) rfl
  exact workspaceValid_of_factPremiseOk (hn ▸ fact_of_fitsSlot hfit hk)
    (by simpa [premiseOk, hk] using hok)

/-- § 4.3.3–6, from steps 3 and 4. -/
theorem baseFact_of_steps {n : String} (hn : n ∈ admitBaseFacts) :
    snapshot.fact? n = some (.bool true) := by
  obtain ⟨hfixed, hslot, hne⟩ := baseFacts_slots n hn
  obtain ⟨p, -, hname, hk, hfit, hok⟩ := fixed_slot hreq hall hfixed hslot
  exact fact_of_factPremiseOk (hname ▸ fact_of_fitsSlot hfit hk) hne
    (by simpa [premiseOk, hk] using hok)

/-- § 4.3.7, from steps 3 and 6. -/
theorem labelInclusion_of_steps : snapshot.xLabel ⊆ snapshot.wBindings := by
  obtain ⟨p, -, hn, hk, -, hok⟩ :=
    fixed_slot hreq hall (n := "label_inclusion") (by decide) rfl
  exact labelInclusion_of_labelInclusionOk (p := p) (by simpa [premiseOk, hk, hn] using hok)

/-- § 4.3.8, from steps 3 and 7. -/
theorem recipientInclusion_of_steps (wf : registry.WellFormed) : RecipientsIncluded registry
    snapshot := by
  obtain ⟨p, -, hn, hk, -, hok⟩ :=
    fixed_slot hreq hall (n := "recipient_inclusion") (by decide) rfl
  exact recipientInclusion_of_recipientInclusionOk (p := p) wf
    (by simpa [premiseOk, hk, hn] using hok)

/-- § 4.3.9, from steps 3 and 8. -/
theorem condition_of_steps {b : String} (hb : b ∈ snapshot.workspaceBindings) :
    AdmitCondition registry snapshot b := by
  obtain ⟨-, hcond, -⟩ := requiredSetOk_iff.1 hreq
  obtain ⟨p, hp, hk, -, hbind⟩ := mem_conditionBindings.1 (hcond b hb)
  exact condition_of_conditionOk hbind
    (by simpa [premiseOk, hk] using List.all_eq_true.1 hall p hp)

end Premises

/-! ## Assembly -/

variable {registry : Registry} {snapshot : Snapshot} {intent : Intent} {proof : Proof}

/-- A tree `verify` accepts makes admit derivable: each premise of § 4.3
from the steps that check it. Only steps 3–8 are needed; step 1 serves
`verify_sound` (rule = operation), steps 2 and 9 serve `verify_valid_tree`. -/
theorem verify_admitDerivable (wf : registry.WellFormed)
    (h : verify registry snapshot intent proof = .valid) :
    AdmitDerivable registry snapshot := by
  obtain ⟨-, -, -, hreq, hall, -⟩ := verify_eq_valid.1 h
  exact {
    notQuarantine := notQuarantine_of_steps hreq hall
    workspaceValid := workspaceValid_of_steps hreq hall
    baseFacts := fun _ hn => baseFact_of_steps hreq hall hn
    labelInclusion := labelInclusion_of_steps hreq hall
    recipientInclusion := recipientInclusion_of_steps hreq hall wf
    bindingConditions := fun _ hb => condition_of_steps hreq hall hb }

/-- Main theorem (A.7): whatever tree is presented, if `verify` accepts it, the
intent's operation is derivable from registry and snapshot alone. -/
theorem verify_sound (wf : registry.WellFormed)
    (h : verify registry snapshot intent proof = .valid) :
    Derivable registry snapshot intent.operation := by
  obtain ⟨hrefs, hrule, -⟩ := verify_eq_valid.1 h
  obtain ⟨-, -, -, -, hop⟩ := referencesOk_iff.1 hrefs
  rw [← hop, hrule]
  exact verify_admitDerivable wf h

/-- What an accepted tree says about itself holds: it names exactly these
inputs, its rule is the intent's operation, it concludes `permit`, and the
label it checked is B_W. -/
theorem verify_valid_tree (h : verify registry snapshot intent proof = .valid) :
    proof.registryRef = registry.registryId ∧ proof.snapshotRef = snapshot.snapshotId ∧
    proof.intentRef = intent.intentId ∧ proof.rule = intent.operation ∧
      proof.conclusion = "permit" ∧
    {b | b ∈ proof.checkedLabel} = snapshot.wBindings := by
  obtain ⟨hrefs, -, hlab, -, -, hconcl⟩ := verify_eq_valid.1 h
  obtain ⟨hsnap, hreg, hint, -, hop⟩ := referencesOk_iff.1 hrefs
  refine ⟨hreg, hsnap, hint, hop, hconcl, ?_⟩
  ext b
  simp [← hlab, mem_sortStrings]

/-! ## From CONTRACT.md § 4.3 to the Aufnahme rule of R.5.4 -/

/-- The Verarbeitungssituation Aufnahme(x, W) of R.5.4, read from the snapshot.
Basis_Γ(c) collects what § 4.3 checks besides the recipient test and the
conditions: x is not in quarantine (R.5.4), Gültig_Γ(W), the base facts of
§ 4.2, and a known environment (unknown recipients are missing evidence,
not ∅, R.5.1). ρ_Γ(c) is that environment's observers. P_b(c) evaluates b's
admit expression to `true`; a binding without one fails (CONTRACT.md § 2.1). -/
def admitSituation (registry : Registry) (snapshot : Snapshot) : Situation String String where
  base := snapshot.classification = "classified" ∧ snapshot.workspaceValid = true ∧
    (∀ n ∈ admitBaseFacts, snapshot.fact? n = some (.bool true)) ∧
    ∃ env, registry.environment? snapshot.environment = some env
  actualRecipients := {o | ∃ env, registry.environment? snapshot.environment = some env ∧ o ∈ env}
  condition := AdmitCondition registry snapshot

/-- CONTRACT.md § 4.3 and the Aufnahme rule of R.5.4 say the same: admit is
derivable exactly when W may take in x. -/
theorem admitDerivable_iff_mayAdmit :
    AdmitDerivable registry snapshot ↔
      MayAdmit registry.rules (snapshot.workspaceValid = true) snapshot.xLabel snapshot.wBindings
        (admitSituation registry snapshot) := by
  constructor
  · intro h
    obtain ⟨env, henv, hrec⟩ := h.recipientInclusion
    refine ⟨h.workspaceValid, h.labelInclusion,
      ⟨h.notQuarantine, h.workspaceValid, h.baseFacts, env, henv⟩,
      fun o ⟨env', henv', ho⟩ => ?_, h.bindingConditions⟩
    rw [henv] at henv'
    cases henv'
    exact hrec ho
  · rintro ⟨-, hlab, ⟨hc, hv, hbase, env, henv⟩, hrec, hcond⟩
    exact ⟨hc, hv, hbase, hlab, ⟨env, henv, fun o ho => hrec ⟨env, henv, ho⟩⟩, hcond⟩

/-- A.7 for `admit`, through the checker: whatever tree is presented for an
Aufnahme, if `verify` accepts it, W may take in x (R.5.4). While only `admit` is
modelled, `h` already implies `hop`; `hop` stays so that the statement still
holds once `emit`, `store` and `transfer` trees can be `valid`. -/
theorem verify_sound_rfc (wf : registry.WellFormed) (hop : intent.operation = "admit")
    (h : verify registry snapshot intent proof = .valid) :
    MayAdmit registry.rules (snapshot.workspaceValid = true) snapshot.xLabel snapshot.wBindings
      (admitSituation registry snapshot) := by
  have hd := verify_sound wf h
  rw [hop] at hd
  exact admitDerivable_iff_mayAdmit.1 hd

/-- An Aufnahme that `verify` accepts is a regular step of A.3, from λ(x) to B_W. -/
theorem verify_step (wf : registry.WellFormed) (hop : intent.operation = "admit")
    (h : verify registry snapshot intent proof = .valid) : Step registry.rules snapshot.xLabel
      snapshot.wBindings :=
  .admit (verify_sound_rfc wf hop h)

end KomkiSpec
