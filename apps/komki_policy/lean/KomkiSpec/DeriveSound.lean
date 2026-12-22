import KomkiSpec.Derive
import KomkiSpec.Domain
import KomkiSpec.Soundness

/-!
# `derive` decides exactly the contract's rules

`derive_sound` and `derive_complete`: `derive` permits if and only if the
intent's operation is derivable under CONTRACT.md § 4.3, § 4.5, § 4.7 or
§ 4.8 (`Derivable`, the same statement `verify_sound` ends in).
`derive_permit_stable` and `derive_deny_stable`: more facts never turn a
`permit` or a `deny` into something else; only an `indeterminate` resolves
(R.5.2, B.4: a missing fact is no default).

The proof goes premise by premise: each `clean_*` lemma says when one
premise yields neither blocker nor missing evidence, and the `clean_*_iff`
lemmas per rule branch assemble them into `AdmitDerivable`, `EmitDerivable`
and `HandoverDerivable`.
-/

namespace KomkiSpec

open Set

/-- Nothing blocks, nothing is missing. -/
def Clean (f : Findings) : Prop := f.blockers = [] ∧ f.evidence = []

/-! ## One premise at a time -/

theorem clean_quarantine {snapshot : Snapshot} (hS : snapshot.WellFormed) :
    Clean (quarantineFindings snapshot) ↔ snapshot.classification = "classified" := by
  unfold Clean quarantineFindings
  rcases hS.classification with h | h <;> simp [h, blocking, holds]

theorem clean_workspace {snapshot : Snapshot} :
    Clean (workspaceFindings snapshot) ↔ snapshot.workspaceValid = true := by
  unfold Clean workspaceFindings
  cases snapshot.workspaceValid <;> simp [blocking, holds]

theorem factState_true {snapshot : Snapshot} {n : String} (hS : snapshot.WellFormed)
    (hn : n ∈ admitBaseFacts) :
    factState snapshot n = .true ↔ snapshot.fact? n = some (.bool true) := by
  constructor
  · intro h
    cases hv : snapshot.fact? n with
    | none => simp [factState, hv] at h
    | some v =>
      obtain ⟨b, rfl⟩ := hS.baseFactsBoolean n hn v hv
      cases b
      · simp [factState, hv] at h
      · rfl
  · intro h; simp [factState, h]

theorem clean_basis {snapshot : Snapshot} {n : String} :
    Clean (basisFindings snapshot n) ↔ factState snapshot n = .true := by
  unfold Clean basisFindings
  cases factState snapshot n <;> simp [blocking, lacking, holds]
  split <;> simp

theorem clean_env {snapshot : Snapshot} :
    Clean (envFindings snapshot) ↔ factState snapshot "environment_observers_complete" = .true := by
  unfold Clean envFindings
  cases factState snapshot "environment_observers_complete" <;> simp [lacking, holds]

theorem subsetOf_iff {xs ys : List String} : subsetOf xs ys = true ↔ ∀ x ∈ xs, x ∈ ys := by
  simp [subsetOf, List.all_eq_true]

theorem clean_labelInclusion {snapshot : Snapshot} {checked : List String} :
    Clean (labelInclusionFindings snapshot checked) ↔ ∀ l ∈ snapshot.objectLabels, l ∈ checked := by
  unfold Clean labelInclusionFindings
  rw [← subsetOf_iff]
  cases subsetOf snapshot.objectLabels checked <;> simp [blocking, holds]

theorem clean_labelPreservation {snapshot : Snapshot} {checked : List String} :
    Clean (labelPreservationFindings snapshot checked) ↔ ∀ b ∈ snapshot.workspaceBindings,
      b ∈ checked := by
  unfold Clean labelPreservationFindings
  rw [← subsetOf_iff]
  cases subsetOf snapshot.workspaceBindings checked <;> simp [blocking, holds]

theorem clean_recipient {registry : Registry} {rho checked : List String} :
    Clean (recipientFindings registry rho checked) ↔ ∀ o ∈ rho,
      o ∈ allowedRecipients registry checked := by
  have key : (rho.filter fun o => !(allowedRecipients registry checked).contains o) = [] ↔
      ∀ o ∈ rho, o ∈ allowedRecipients registry checked := by
    simp [List.filter_eq_nil_iff]
  unfold Clean recipientFindings
  dsimp only
  rw [← key]
  cases hf : (rho.filter fun o => !(allowedRecipients registry checked).contains o) with
  | nil => simp [holds]
  | cons x xs => simp [blocking]

theorem clean_condition {registry : Registry} {snapshot : Snapshot} {rule b : String} :
    Clean (conditionFindings registry snapshot rule b) ↔
      BindingCondition registry snapshot rule b := by
  rw [bindingCondition_iff]
  unfold Clean conditionFindings
  split
  · next h =>
    simp only [blocking, List.cons_ne_nil, false_and, false_iff, not_exists, not_and]
    intro j e hj he _
    simp [hj, he] at h
  · next e h =>
    obtain ⟨j, hj, he⟩ := Option.bind_eq_some_iff.1 h
    constructor
    · intro hc
      refine ⟨j, e, hj, he, ?_⟩
      revert hc
      cases eval snapshot.fact? e <;> simp [blocking, lacking, holds]
    · rintro ⟨j', e', hj', he', hev⟩
      rw [hj] at hj'; cases hj'
      rw [he] at he'; cases he'
      simp [hev, holds]

/-- `allowedRecipients` computes R_Γ(L), element by element. -/
theorem mem_allowedRecipients {registry : Registry} (wf : registry.WellFormed) {L : List String}
    {o : String} :
    o ∈ allowedRecipients registry L ↔ o ∈ recipients registry.rules {b | b ∈ L} := by
  rw [← allowedRecipients_eq wf]; rfl

/-- With the snapshot's environment known, the recipient test speaks about
its observers. -/
theorem recipientsIncluded_of_env {registry : Registry} {snapshot : Snapshot} {L : Set String}
    {env : List String} (henv : registry.environment? snapshot.environment = some env) :
    RecipientsIncluded registry snapshot L ↔ ∀ o ∈ env, o ∈ recipients registry.rules L := by
  constructor
  · rintro ⟨env', henv', hsub⟩ o ho
    rw [henv] at henv'
    cases henv'
    exact hsub ho
  · intro h
    exact ⟨env, henv, fun o ho => h o ho⟩

/-! ## The decision -/

theorem decideRule_permit {registry : Registry} {snapshot : Snapshot} {intent : Intent}
    {proof : Proof}
    (h : decideRule registry snapshot intent = .permit proof) :
    (∀ f ∈ premiseFindings registry snapshot intent.operation, Clean f) ∧
      proof = buildProof registry snapshot intent := by
  unfold decideRule at h
  dsimp only at h
  split at h
  · cases h
  split at h
  · cases h
  next hb he =>
    cases h
    simp only [Bool.not_eq_true', List.isEmpty_eq_false_iff, ne_eq, Decidable.not_not] at hb he
    refine ⟨fun f hf => ⟨?_, ?_⟩, rfl⟩
    · exact List.flatten_eq_nil_iff.1 hb _ (List.mem_map.2 ⟨f, hf, rfl⟩)
    · exact List.flatten_eq_nil_iff.1 he _ (List.mem_map.2 ⟨f, hf, rfl⟩)

theorem decideRule_of_clean {registry : Registry} {snapshot : Snapshot} {intent : Intent}
    (h : ∀ f ∈ premiseFindings registry snapshot intent.operation, Clean f) :
    decideRule registry snapshot intent = .permit (buildProof registry snapshot intent) := by
  have hb : blockersOf (premiseFindings registry snapshot intent.operation) = [] :=
    List.flatten_eq_nil_iff.2 fun l hl => by
      obtain ⟨f, hf, rfl⟩ := List.mem_map.1 hl
      exact (h f hf).1
  have he : evidenceOf (premiseFindings registry snapshot intent.operation) = [] :=
    List.flatten_eq_nil_iff.2 fun l hl => by
      obtain ⟨f, hf, rfl⟩ := List.mem_map.1 hl
      exact (h f hf).2
  unfold decideRule
  simp [hb, he]

/-- What `derive` asks for besides the premises: a supported rule, a known
environment and, for the output rules, the prerequisites (#628). -/
theorem derive_decision {registry : Registry} {snapshot : Snapshot} {intent : Intent} {d : Decision}
    (h : derive registry snapshot intent = .decision d) :
    proofRules.contains intent.operation = true ∧
      (registry.environment? snapshot.environment).isSome = true ∧
    (intent.operation ∈ outputOperations → (snapshot.fact? "output_content_digest").isSome = true ∧
      snapshot.classification = "classified") ∧ decideRule registry snapshot intent = d := by
  unfold derive at h
  split at h; · cases h
  next hr =>
  split at h; · cases h
  next henv =>
  split at h; · cases h
  next hd =>
  split at h; · cases h
  next hc =>
  cases h
  simp only [Bool.not_eq_true', Bool.not_eq_false] at hr
  simp only [Option.isNone_iff_eq_none, ← ne_eq, Option.ne_none_iff_isSome] at henv
  refine ⟨hr, henv, fun ho => ?_, rfl⟩
  have ho' : outputOperations.contains intent.operation = true := List.contains_iff_mem.2 ho
  simp only [ho', Bool.true_and, Option.isNone_iff_eq_none, ← ne_eq,
    Option.ne_none_iff_isSome] at hd
  simp only [ho', Bool.true_and, bne_iff_ne, ne_eq, Decidable.not_not] at hc
  exact ⟨hd, hc⟩

/-! ## Soundness and completeness, one rule branch at a time

Throughout, the snapshot's environment is known (`derive` checks that
first), and its observers are `env`. -/

section Branches

variable {registry : Registry} {snapshot : Snapshot} {env : List String}
  (wf : registry.WellFormed) (hS : snapshot.WellFormed)
  (henv : registry.environment? snapshot.environment = some env)
include wf hS henv

omit wf hS in
theorem actualRecipients_of_env : actualRecipients registry snapshot = sortStrings env := by
  simp [actualRecipients, henv]

omit hS in
/-- The recipient premise is clean exactly when ρ_Γ(σ) ⊆ R_Γ(L). -/
theorem clean_recipient_iff {L : List String} :
    Clean (recipientFindings registry (actualRecipients registry snapshot) L) ↔
      RecipientsIncluded registry snapshot {b | b ∈ L} := by
  rw [clean_recipient, recipientsIncluded_of_env henv, actualRecipients_of_env henv]
  constructor
  · intro h o ho
    exact (mem_allowedRecipients wf).1 (h o (mem_sortStrings.2 ho))
  · intro h o ho
    exact (mem_allowedRecipients wf).2 (h o (mem_sortStrings.1 ho))

omit wf hS henv in
/-- The condition premises are clean exactly when every binding of `L`
satisfies its condition for `rule`. -/
theorem clean_conditions_iff {rule : String} {L : List String} :
    (∀ f ∈ L.map (conditionFindings registry snapshot rule), Clean f) ↔
      ∀ b ∈ L, BindingCondition registry snapshot rule b := by
  simp only [List.mem_map, forall_exists_index, and_imp, forall_apply_eq_imp_iff₂]
  exact forall₂_congr fun _ _ => clean_condition

omit wf henv in
theorem clean_basis_iff {n : String} (hn : n ∈ admitBaseFacts) :
    Clean (basisFindings snapshot n) ↔ snapshot.fact? n = some (.bool true) :=
  clean_basis.trans (factState_true hS hn)

omit wf henv in
theorem clean_env_iff :
    Clean (envFindings snapshot) ↔
      snapshot.fact? "environment_observers_complete" = some (.bool true) :=
  clean_env.trans (factState_true hS (by decide))

/-- CONTRACT.md § 4.3: the `admit` premises are clean exactly when admit is
derivable. -/
theorem clean_admit_iff :
    (∀ f ∈ premiseFindings registry snapshot "admit", Clean f) ↔
      AdmitDerivable registry snapshot := by
  simp only [premiseFindings, beq_self_eq_true, ite_true, List.forall_mem_append,
    List.forall_mem_cons, clean_conditions_iff]
  rw [clean_quarantine hS, clean_workspace, clean_basis_iff hS (by decide),
    clean_basis_iff hS (by decide), clean_basis_iff hS (by decide), clean_env_iff hS,
    clean_labelInclusion, clean_recipient_iff wf henv, checkedLabel_admit]
  constructor
  · rintro ⟨⟨hc, hv, ho, ha, hp, he, hl, hrec, -⟩, hcond⟩
    exact { notQuarantine := hc, workspaceValid := hv,
            baseFacts := by simp [admitBaseFacts, ho, ha, hp, he]
            labelInclusion := fun l hl' => hl l hl', recipientInclusion := hrec,
            bindingConditions := hcond }
  · intro h
    have hf := h.baseFacts
    simp only [admitBaseFacts, List.mem_cons, List.not_mem_nil, or_false, forall_eq_or_imp,
      forall_eq] at hf
    exact ⟨⟨h.notQuarantine, h.workspaceValid, hf.1, hf.2.1, hf.2.2.1, hf.2.2.2,
      fun l hl => h.labelInclusion hl, h.recipientInclusion, by simp⟩, h.bindingConditions⟩

/-- CONTRACT.md § 4.5: with the prerequisites of #628 in place, the `emit`
premises are clean exactly when emit is derivable. -/
theorem clean_emit_iff (hdig : (snapshot.fact? "output_content_digest").isSome = true)
    (hcl : snapshot.classification = "classified") :
    (∀ f ∈ premiseFindings registry snapshot "emit", Clean f) ↔
      EmitDerivable registry snapshot := by
  simp only [premiseFindings, (by decide : ("emit" == "admit") = false), beq_self_eq_true,
    Bool.false_eq_true, ite_false, ite_true, List.forall_mem_append, List.forall_mem_cons,
    clean_conditions_iff]
  rw [clean_workspace, clean_basis_iff hS (by decide), clean_basis_iff hS (by decide),
    clean_env_iff hS, clean_recipient_iff wf henv, checkedLabel_emit]
  constructor
  · rintro ⟨⟨hv, ho, hp, he, hrec, -⟩, hcond⟩
    exact { digest := hdig, classified := hcl, workspaceValid := hv,
            baseFacts := by simp [outputBaseFacts, ho, hp, he]
            recipientInclusion := hrec, bindingConditions := hcond }
  · intro h
    have hf := h.baseFacts
    simp only [outputBaseFacts, List.mem_cons, List.not_mem_nil, or_false, forall_eq_or_imp,
      forall_eq] at hf
    exact ⟨⟨h.workspaceValid, hf.1, hf.2.1, hf.2.2, h.recipientInclusion, by simp⟩,
      h.bindingConditions⟩

/-- CONTRACT.md § 4.7 and § 4.8: with the prerequisites of #628 in place, the
premises of `store` or `transfer` are clean exactly when the operation is
derivable. -/
theorem clean_handover_iff {a : String} (ha : a ∈ handoverOperations)
    (hdig : (snapshot.fact? "output_content_digest").isSome = true)
    (hcl : snapshot.classification = "classified") :
    (∀ f ∈ premiseFindings registry snapshot a, Clean f) ↔
      HandoverDerivable registry snapshot a := by
  have hna : (a == "admit") = false := by
    simp [handoverOperations] at ha; rcases ha with rfl | rfl <;> decide
  have hne : (a == "emit") = false := by
    simp [handoverOperations] at ha; rcases ha with rfl | rfl <;> decide
  simp only [premiseFindings, hna, hne, Bool.false_eq_true, ite_false, List.forall_mem_append,
    List.forall_mem_cons, clean_conditions_iff]
  rw [clean_workspace, clean_basis_iff hS (by decide), clean_basis_iff hS (by decide),
    clean_env_iff hS, clean_labelPreservation, clean_recipient_iff wf henv,
    checkedLabel_handover ha]
  constructor
  · rintro ⟨⟨hv, ho, hp, he, hl, hrec, -⟩, hcond⟩
    exact { digest := hdig, classified := hcl, workspaceValid := hv,
            baseFacts := by simp [outputBaseFacts, ho, hp, he]
            labelPreservation := fun b hb => hl b hb, recipientInclusion := hrec,
            bindingConditions := hcond }
  · intro h
    have hf := h.baseFacts
    simp only [outputBaseFacts, List.mem_cons, List.not_mem_nil, or_false, forall_eq_or_imp,
      forall_eq] at hf
    exact ⟨⟨h.workspaceValid, hf.1, hf.2.1, hf.2.2, fun b hb => h.labelPreservation hb,
      h.recipientInclusion, by simp⟩, h.bindingConditions⟩

/-- The findings of a rule are clean exactly when it is derivable. -/
theorem premises_clean_iff {rule : String} (hr : rule ∈ proofRules)
    (hout : rule ∈ outputOperations →
      (snapshot.fact? "output_content_digest").isSome = true ∧
        snapshot.classification = "classified") :
    (∀ f ∈ premiseFindings registry snapshot rule, Clean f) ↔ Derivable registry snapshot rule := by
  rcases proofRules_cases hr with rfl | rfl | rfl | rfl
  · exact clean_admit_iff wf hS henv
  · exact clean_emit_iff wf hS henv (hout (by decide)).1 (hout (by decide)).2
  · exact clean_handover_iff wf hS henv (by decide) (hout (by decide)).1 (hout (by decide)).2
  · exact clean_handover_iff wf hS henv (by decide) (hout (by decide)).1 (hout (by decide)).2

end Branches

/-! ## What `Derivable` carries besides the premises -/

theorem Derivable.mem_proofRules {registry : Registry} {snapshot : Snapshot} {a : String}
    (h : Derivable registry snapshot a) : a ∈ proofRules := by
  unfold Derivable at h
  split at h
  all_goals first | decide | exact h.elim

theorem Derivable.environment {registry : Registry} {snapshot : Snapshot} {a : String}
    (h : Derivable registry snapshot a) : ∃ env,
      registry.environment? snapshot.environment = some env := by
  unfold Derivable at h
  split at h
  · obtain ⟨env, henv, -⟩ := h.recipientInclusion; exact ⟨env, henv⟩
  · obtain ⟨env, henv, -⟩ := h.recipientInclusion; exact ⟨env, henv⟩
  · obtain ⟨env, henv, -⟩ := h.recipientInclusion; exact ⟨env, henv⟩
  · obtain ⟨env, henv, -⟩ := h.recipientInclusion; exact ⟨env, henv⟩
  · exact h.elim

theorem Derivable.output {registry : Registry} {snapshot : Snapshot} {a : String}
    (h : Derivable registry snapshot a)
    (ho : a ∈ outputOperations) :
    (snapshot.fact? "output_content_digest").isSome = true ∧
      snapshot.classification = "classified" := by
  unfold Derivable at h
  split at h
  · exact absurd ho (by decide)
  · exact ⟨h.digest, h.classified⟩
  · exact ⟨h.digest, h.classified⟩
  · exact ⟨h.digest, h.classified⟩
  · exact h.elim

/-! ## Soundness and completeness -/

/-- `derive` permits only what the contract derives, with the tree of § 2.5. -/
theorem derive_sound {registry : Registry} {snapshot : Snapshot} {intent : Intent} {proof : Proof}
    (wf : registry.WellFormed) (hS : snapshot.WellFormed)
    (h : derive registry snapshot intent = .decision (.permit proof)) :
    Derivable registry snapshot intent.operation ∧ proof = buildProof registry snapshot intent := by
  obtain ⟨hr, henv, hout, hd⟩ := derive_decision h
  obtain ⟨env, henv'⟩ := Option.isSome_iff_exists.1 henv
  obtain ⟨hclean, hP⟩ := decideRule_permit hd
  exact ⟨(premises_clean_iff wf hS henv' (List.contains_iff_mem.1 hr) hout).1 hclean, hP⟩

/-- `derive` permits whatever the contract derives. -/
theorem derive_complete {registry : Registry} {snapshot : Snapshot} {intent : Intent}
    (wf : registry.WellFormed) (hS : snapshot.WellFormed)
    (h : Derivable registry snapshot intent.operation) :
    derive registry snapshot intent = .decision
      (.permit (buildProof registry snapshot intent)) := by
  have hr := h.mem_proofRules
  obtain ⟨env, henv⟩ := h.environment
  have hclean := (premises_clean_iff wf hS henv hr h.output).2 h
  have hdig : (outputOperations.contains intent.operation &&
      (snapshot.facts.lookup "output_content_digest").isNone) = false := by
    by_cases ho : intent.operation ∈ outputOperations
    · have hs := (h.output ho).1
      simp only [Snapshot.fact?] at hs
      simp [hs]
    · simp [ho]
  have hcls : (outputOperations.contains intent.operation &&
      snapshot.classification != "classified") =
      false := by
    by_cases ho : intent.operation ∈ outputOperations
    · simp [(h.output ho).2]
    · simp [ho]
  unfold derive
  simp only [List.contains_iff_mem.2 hr, henv, hdig, hcls, Bool.not_true, Bool.false_eq_true,
    ite_false, Option.isNone_some]
  rw [decideRule_of_clean hclean]

/-! ## More facts, the same verdict -/

/-- `snapshot'` knows at least the facts of `snapshot` and agrees on everything
else. -/
structure Snapshot.Refines (snapshot snapshot' : Snapshot) : Prop where
  facts : snapshot.fact? ⊑ snapshot'.fact?
  bindings : snapshot'.workspaceBindings = snapshot.workspaceBindings
  valid : snapshot'.workspaceValid = snapshot.workspaceValid
  environment : snapshot'.environment = snapshot.environment
  classification : snapshot'.classification = snapshot.classification
  labels : snapshot'.objectLabels = snapshot.objectLabels

section Refines

variable {registry : Registry} {snapshot snapshot' : Snapshot} (hR : snapshot.Refines snapshot')
include hR

theorem Snapshot.Refines.checked (rule : String) : checkedLabel rule snapshot' = checkedLabel rule
    snapshot := by
  simp only [checkedLabel, hR.labels, hR.bindings]

theorem Snapshot.Refines.fact {n : String} {v : JVal} (h : snapshot.fact? n = some v) :
    snapshot'.fact? n = some v :=
  hR.facts n v h

theorem RecipientsIncluded.refines {L : Set String} (h : RecipientsIncluded registry snapshot L) :
    RecipientsIncluded registry snapshot' L := by
  obtain ⟨env, henv, hsub⟩ := h
  exact ⟨env, hR.environment ▸ henv, hsub⟩

theorem BindingCondition.refines {a b : String} (h : BindingCondition registry snapshot a b) :
    BindingCondition registry snapshot' a b := by
  obtain ⟨j, e, hj, he, hev⟩ := bindingCondition_iff.1 h
  exact bindingCondition_iff.2 ⟨j, e, hj, he, eval_true_stable hR.facts hev⟩

theorem derivable_refines {rule : String}
    (h : Derivable registry snapshot rule) : Derivable registry snapshot' rule := by
  have hdig : (snapshot.fact? "output_content_digest").isSome = true →
      (snapshot'.fact? "output_content_digest").isSome = true := fun hd => by
    obtain ⟨v, hv⟩ := Option.isSome_iff_exists.1 hd
    rw [hR.fact hv]; rfl
  have hw : snapshot'.wBindings = snapshot.wBindings := by simp only [Snapshot.wBindings,
      hR.bindings]
  have hx : snapshot'.xLabel = snapshot.xLabel := by simp only [Snapshot.xLabel, hR.labels]
  have hy : snapshot'.yLabel = snapshot.yLabel := by simp only [Snapshot.yLabel, hR.labels]
  unfold Derivable at h ⊢
  split at h
  · exact { notQuarantine := hR.classification ▸ h.notQuarantine
            workspaceValid := hR.valid ▸ h.workspaceValid
            baseFacts := fun n hn => hR.fact (h.baseFacts n hn)
            labelInclusion := hx ▸ hw ▸ h.labelInclusion
            recipientInclusion := hw ▸ h.recipientInclusion.refines hR
            bindingConditions := fun b hb => (h.bindingConditions b (hw ▸ hb)).refines hR }
  · exact { digest := hdig h.digest, classified := hR.classification ▸ h.classified
            workspaceValid := hR.valid ▸ h.workspaceValid
            baseFacts := fun n hn => hR.fact (h.baseFacts n hn)
            recipientInclusion := hw ▸ h.recipientInclusion.refines hR
            bindingConditions := fun b hb => (h.bindingConditions b (hw ▸ hb)).refines hR }
  · exact { digest := hdig h.digest, classified := hR.classification ▸ h.classified
            workspaceValid := hR.valid ▸ h.workspaceValid
            baseFacts := fun n hn => hR.fact (h.baseFacts n hn)
            labelPreservation := hy ▸ hw ▸ h.labelPreservation
            recipientInclusion := hy ▸ h.recipientInclusion.refines hR
            bindingConditions := fun b hb => (h.bindingConditions b (hy ▸ hb)).refines hR }
  · exact { digest := hdig h.digest, classified := hR.classification ▸ h.classified
            workspaceValid := hR.valid ▸ h.workspaceValid
            baseFacts := fun n hn => hR.fact (h.baseFacts n hn)
            labelPreservation := hy ▸ hw ▸ h.labelPreservation
            recipientInclusion := hy ▸ h.recipientInclusion.refines hR
            bindingConditions := fun b hb => (h.bindingConditions b (hy ▸ hb)).refines hR }
  · exact h.elim

end Refines

/-- A `permit` stays a `permit` when more facts are known. -/
theorem derive_permit_stable {registry : Registry} {snapshot snapshot' : Snapshot} {intent : Intent}
    {proof : Proof}
    (wf : registry.WellFormed) (hS : snapshot.WellFormed) (hS' : snapshot'.WellFormed)
    (hR : snapshot.Refines snapshot')
    (h : derive registry snapshot intent = .decision (.permit proof)) :
    derive registry snapshot' intent = .decision (.permit (buildProof registry snapshot' intent)) :=
  derive_complete wf hS' (derivable_refines hR (derive_sound wf hS h).1)

/-- A blocking base fact stays blocking: a known `false` stays known. -/
theorem blocks_basis {snapshot snapshot' : Snapshot} {n : String} (hR : snapshot.Refines snapshot')
    (h : (basisFindings snapshot n).blockers ≠ []) : (basisFindings snapshot' n).blockers ≠ [] := by
  have hf : factState snapshot n = .false := by
    unfold basisFindings at h
    cases hs : factState snapshot n <;> simp [hs, holds, lacking] at h ⊢
  have hf' : factState snapshot' n = .false := by
    unfold factState at hf ⊢
    cases hv : snapshot.fact? n with
    | none => simp [hv] at hf
    | some v => rw [hR.facts n v hv]; simpa [hv] using hf
  simp only [basisFindings, hf']
  split <;> simp [blocking]

/-- A blocking condition stays blocking: a missing rule stays missing, a
known `false` stays `false` (`eval_mono`). -/
theorem blocks_condition {registry : Registry} {snapshot snapshot' : Snapshot} {rule b : String}
    (hR : snapshot.Refines snapshot')
    (h : (conditionFindings registry snapshot rule b).blockers ≠ []) :
    (conditionFindings registry snapshot' rule b).blockers ≠ [] := by
  unfold conditionFindings at h ⊢
  split
  · simp [blocking]
  · next e he =>
    rw [he] at h
    dsimp only at h
    have hfalse : eval snapshot.fact? e = .false := by
      cases hv : eval snapshot.fact? e <;> simp [hv, holds, lacking] at h ⊢
    have hfalse' : eval snapshot'.fact? e = .false := by
      rcases eval_mono hR.facts e with hu | heq
      · rw [hfalse] at hu; cases hu
      · rw [← heq, hfalse]
    rw [hfalse']
    simp [blocking]

theorem actualRecipients_refines {registry : Registry} {snapshot snapshot' : Snapshot}
    (hR : snapshot.Refines snapshot') :
    actualRecipients registry snapshot' = actualRecipients registry snapshot := by
  simp only [actualRecipients, hR.environment]

/-- Every blocker of `snapshot` has a counterpart in `snapshot'`. -/
theorem blockers_stable {registry : Registry} {snapshot snapshot' : Snapshot} {rule : String}
    (hR : snapshot.Refines snapshot')
    (h : blockersOf (premiseFindings registry snapshot rule) ≠ []) :
    blockersOf (premiseFindings registry snapshot' rule) ≠ [] := by
  have hex : ∀ fs : List Findings, blockersOf fs ≠ [] ↔ ∃ f ∈ fs, f.blockers ≠ [] := by
    intro fs
    simp only [blockersOf, ne_eq, List.flatten_eq_nil_iff, List.mem_map, forall_exists_index,
      and_imp, forall_apply_eq_imp_iff₂]
    constructor
    · intro h
      exact Classical.byContradiction fun hc =>
        h fun a ha => Classical.byContradiction fun hb => hc ⟨a, ha, hb⟩
    · rintro ⟨a, ha, hb⟩ h
      exact hb (h a ha)
  rw [hex] at h ⊢
  obtain ⟨f, hf, hb⟩ := h
  have hq : quarantineFindings snapshot' = quarantineFindings snapshot := by
    simp only [quarantineFindings, hR.classification]
  have hw : workspaceFindings snapshot' = workspaceFindings snapshot := by
    simp only [workspaceFindings, hR.valid]
  have hli : labelInclusionFindings snapshot' (checkedLabel rule snapshot') =
      labelInclusionFindings snapshot (checkedLabel rule snapshot) := by
    simp only [labelInclusionFindings, hR.labels, hR.checked]
  have hlp : labelPreservationFindings snapshot' (checkedLabel rule snapshot') =
      labelPreservationFindings snapshot (checkedLabel rule snapshot) := by
    simp only [labelPreservationFindings, hR.bindings, hR.checked]
  have hrec : recipientFindings registry (actualRecipients registry snapshot')
      (checkedLabel rule snapshot') =
      recipientFindings registry (actualRecipients registry snapshot)
          (checkedLabel rule snapshot) := by
    rw [actualRecipients_refines hR, hR.checked]
  have henv : (envFindings snapshot).blockers = [] := by
    unfold envFindings; split <;> rfl
  unfold premiseFindings at hf ⊢
  dsimp only at hf ⊢
  rw [hli, hlp, hrec]
  have hc : ∀ b ∈ checkedLabel rule snapshot,
      (conditionFindings registry snapshot rule b).blockers ≠ [] →
      ∃ a, a ∈ checkedLabel rule snapshot' ∧
          (conditionFindings registry snapshot' rule a).blockers ≠ [] :=
    fun b hbm hbb => ⟨b, by rw [hR.checked]; exact hbm, blocks_condition hR hbb⟩
  by_cases ha : (rule == "admit") = true
  · simp only [ha, ite_true, List.mem_append, List.mem_cons, List.not_mem_nil, or_false,
      List.mem_map] at hf ⊢
    rcases hf with (rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl) | ⟨b, hbm, rfl⟩
    · exact ⟨_, by simp, hq ▸ hb⟩
    · exact ⟨_, by simp, hw ▸ hb⟩
    · exact ⟨_, by simp, blocks_basis hR hb⟩
    · exact ⟨_, by simp, blocks_basis hR hb⟩
    · exact ⟨_, by simp, blocks_basis hR hb⟩
    · exact absurd henv hb
    · exact ⟨_, by simp, hb⟩
    · exact ⟨_, by simp, hb⟩
    · obtain ⟨a, ham, hab⟩ := hc b hbm hb
      exact ⟨_, Or.inr ⟨a, ham, rfl⟩, hab⟩
  simp only [ha, Bool.false_eq_true, ite_false] at hf ⊢
  by_cases he : (rule == "emit") = true
  · simp only [he, ite_true, List.mem_append, List.mem_cons, List.not_mem_nil, or_false,
      List.mem_map] at hf ⊢
    rcases hf with (rfl | rfl | rfl | rfl | rfl) | ⟨b, hbm, rfl⟩
    · exact ⟨_, by simp, hw ▸ hb⟩
    · exact ⟨_, by simp, blocks_basis hR hb⟩
    · exact ⟨_, by simp, blocks_basis hR hb⟩
    · exact absurd henv hb
    · exact ⟨_, by simp, hb⟩
    · obtain ⟨a, ham, hab⟩ := hc b hbm hb
      exact ⟨_, Or.inr ⟨a, ham, rfl⟩, hab⟩
  simp only [he, Bool.false_eq_true, ite_false, List.mem_append, List.mem_cons,
    List.not_mem_nil, or_false, List.mem_map] at hf ⊢
  rcases hf with (rfl | rfl | rfl | rfl | rfl | rfl) | ⟨b, hbm, rfl⟩
  · exact ⟨_, by simp, hw ▸ hb⟩
  · exact ⟨_, by simp, blocks_basis hR hb⟩
  · exact ⟨_, by simp, blocks_basis hR hb⟩
  · exact absurd henv hb
  · exact ⟨_, by simp, hb⟩
  · exact ⟨_, by simp, hb⟩
  · obtain ⟨a, ham, hab⟩ := hc b hbm hb
    exact ⟨_, Or.inr ⟨a, ham, rfl⟩, hab⟩

/-- A `deny` stays a `deny` when more facts are known: every known-false
premise stays known false (§ 4.4, R.5.2). -/
theorem derive_deny_stable {registry : Registry} {snapshot snapshot' : Snapshot} {intent : Intent}
    {bs : List Blocker}
    (hR : snapshot.Refines snapshot') (h : derive registry snapshot intent = .decision (.deny bs)) :
    ∃ bs', derive registry snapshot' intent = .decision (.deny bs') := by
  obtain ⟨hr, henv, hout, hd⟩ := derive_decision h
  have hb : blockersOf (premiseFindings registry snapshot intent.operation) ≠ [] := by
    intro hnil
    unfold decideRule at hd
    simp [hnil] at hd
    split at hd <;> cases hd
  have hb' := blockers_stable (registry := registry) hR hb
  refine ⟨blockersOf (premiseFindings registry snapshot' intent.operation), ?_⟩
  have hdig : (outputOperations.contains intent.operation &&
      (snapshot'.facts.lookup "output_content_digest").isNone) = false := by
    by_cases ho : intent.operation ∈ outputOperations
    · obtain ⟨v, hv⟩ := Option.isSome_iff_exists.1 (hout ho).1
      have hv' := hR.facts _ _ hv
      simp only [Snapshot.fact?] at hv'
      simp [hv']
    · simp [ho]
  have hcls : (outputOperations.contains intent.operation &&
      snapshot'.classification != "classified") =
      false := by
    by_cases ho : intent.operation ∈ outputOperations
    · simp [hR.classification, (hout ho).2]
    · simp [ho]
  have henv' : (registry.environment? snapshot'.environment).isNone = false := by
    rw [hR.environment]; simpa using henv
  unfold derive decideRule
  simp only [hr, henv', hdig, hcls, Bool.not_true, Bool.false_eq_true, ite_false]
  simp [hb']

end KomkiSpec
