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

theorem clean_quarantine {S : Snapshot} (hS : S.WellFormed) :
    Clean (quarantineFindings S) ↔ S.classification = "classified" := by
  unfold Clean quarantineFindings
  rcases hS.classification with h | h <;> simp [h, blocking, holds]

theorem clean_workspace {S : Snapshot} :
    Clean (workspaceFindings S) ↔ S.workspaceValid = true := by
  unfold Clean workspaceFindings
  cases S.workspaceValid <;> simp [blocking, holds]

theorem factState_true {S : Snapshot} {n : String} (hS : S.WellFormed) (hn : n ∈ admitBaseFacts) :
    factState S n = .true ↔ S.fact? n = some (.bool true) := by
  constructor
  · intro h
    cases hv : S.fact? n with
    | none => simp [factState, hv] at h
    | some v =>
      obtain ⟨b, rfl⟩ := hS.baseFactsBoolean n hn v hv
      cases b
      · simp [factState, hv] at h
      · rfl
  · intro h; simp [factState, h]

theorem clean_basis {S : Snapshot} {n : String} :
    Clean (basisFindings S n) ↔ factState S n = .true := by
  unfold Clean basisFindings
  cases factState S n <;> simp [blocking, lacking, holds]
  split <;> simp

theorem clean_env {S : Snapshot} :
    Clean (envFindings S) ↔ factState S "environment_observers_complete" = .true := by
  unfold Clean envFindings
  cases factState S "environment_observers_complete" <;> simp [lacking, holds]

theorem subsetOf_iff {xs ys : List String} : subsetOf xs ys = true ↔ ∀ x ∈ xs, x ∈ ys := by
  simp [subsetOf, List.all_eq_true]

theorem clean_labelInclusion {S : Snapshot} {checked : List String} :
    Clean (labelInclusionFindings S checked) ↔ ∀ l ∈ S.objectLabels, l ∈ checked := by
  unfold Clean labelInclusionFindings
  rw [← subsetOf_iff]
  cases subsetOf S.objectLabels checked <;> simp [blocking, holds]

theorem clean_labelPreservation {S : Snapshot} {checked : List String} :
    Clean (labelPreservationFindings S checked) ↔ ∀ b ∈ S.workspaceBindings, b ∈ checked := by
  unfold Clean labelPreservationFindings
  rw [← subsetOf_iff]
  cases subsetOf S.workspaceBindings checked <;> simp [blocking, holds]

theorem clean_recipient {Γ : Registry} {rho checked : List String} :
    Clean (recipientFindings Γ rho checked) ↔ ∀ o ∈ rho, o ∈ allowedRecipients Γ checked := by
  have key : (rho.filter fun o => !(allowedRecipients Γ checked).contains o) = [] ↔
      ∀ o ∈ rho, o ∈ allowedRecipients Γ checked := by
    simp [List.filter_eq_nil_iff]
  unfold Clean recipientFindings
  dsimp only
  rw [← key]
  cases hf : (rho.filter fun o => !(allowedRecipients Γ checked).contains o) with
  | nil => simp [holds]
  | cons x xs => simp [blocking]

theorem clean_condition {Γ : Registry} {S : Snapshot} {rule b : String} :
    Clean (conditionFindings Γ S rule b) ↔ BindingCondition Γ S rule b := by
  unfold Clean conditionFindings BindingCondition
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
      cases eval S.fact? e <;> simp [blocking, lacking, holds]
    · rintro ⟨j', e', hj', he', hev⟩
      rw [hj] at hj'; cases hj'
      rw [he] at he'; cases he'
      simp [hev, holds]

/-- `allowedRecipients` computes R_Γ(L), element by element. -/
theorem mem_allowedRecipients {Γ : Registry} (wf : Γ.WellFormed) {L : List String} {o : String} :
    o ∈ allowedRecipients Γ L ↔ o ∈ recipients Γ.rules {b | b ∈ L} := by
  rw [← allowedRecipients_eq wf]; rfl

/-- With the snapshot's environment known, the recipient test speaks about
its observers. -/
theorem recipientsIncluded_of_env {Γ : Registry} {S : Snapshot} {L : Set String}
    {env : List String} (henv : Γ.environment? S.environment = some env) :
    RecipientsIncluded Γ S L ↔ ∀ o ∈ env, o ∈ recipients Γ.rules L := by
  constructor
  · rintro ⟨env', henv', hsub⟩ o ho
    rw [henv] at henv'
    cases henv'
    exact hsub ho
  · intro h
    exact ⟨env, henv, fun o ho => h o ho⟩

/-! ## The decision -/

theorem decideRule_permit {Γ : Registry} {S : Snapshot} {I : Intent} {P : Proof}
    (h : decideRule Γ S I = .permit P) :
    (∀ f ∈ premiseFindings Γ S I.operation, Clean f) ∧ P = buildProof Γ S I := by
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

theorem decideRule_of_clean {Γ : Registry} {S : Snapshot} {I : Intent}
    (h : ∀ f ∈ premiseFindings Γ S I.operation, Clean f) :
    decideRule Γ S I = .permit (buildProof Γ S I) := by
  have hb : blockersOf (premiseFindings Γ S I.operation) = [] :=
    List.flatten_eq_nil_iff.2 fun l hl => by
      obtain ⟨f, hf, rfl⟩ := List.mem_map.1 hl
      exact (h f hf).1
  have he : evidenceOf (premiseFindings Γ S I.operation) = [] :=
    List.flatten_eq_nil_iff.2 fun l hl => by
      obtain ⟨f, hf, rfl⟩ := List.mem_map.1 hl
      exact (h f hf).2
  unfold decideRule
  simp [hb, he]

/-- What `derive` asks for besides the premises: a supported rule, a known
environment and, for the output rules, the prerequisites (#628). -/
theorem derive_decision {Γ : Registry} {S : Snapshot} {I : Intent} {d : Decision}
    (h : derive Γ S I = .decision d) :
    proofRules.contains I.operation = true ∧ (Γ.environment? S.environment).isSome = true ∧
    (I.operation ∈ outputOperations → (S.fact? "output_content_digest").isSome = true ∧
      S.classification = "classified") ∧ decideRule Γ S I = d := by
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
  have ho' : outputOperations.contains I.operation = true := List.contains_iff_mem.2 ho
  simp only [ho', Bool.true_and, Option.isNone_iff_eq_none, ← ne_eq,
    Option.ne_none_iff_isSome] at hd
  simp only [ho', Bool.true_and, bne_iff_ne, ne_eq, Decidable.not_not] at hc
  exact ⟨hd, hc⟩

/-! ## Soundness and completeness, one rule branch at a time

Throughout, the snapshot's environment is known (`derive` checks that
first), and its observers are `env`. -/

section Branches

variable {Γ : Registry} {S : Snapshot} {env : List String}
  (wf : Γ.WellFormed) (hS : S.WellFormed) (henv : Γ.environment? S.environment = some env)
include wf hS henv

omit wf hS in
theorem actualRecipients_of_env : actualRecipients Γ S = sortStrings env := by
  simp [actualRecipients, henv]

omit hS in
/-- The recipient premise is clean exactly when ρ_Γ(c) ⊆ R_Γ(L). -/
theorem clean_recipient_iff {L : List String} :
    Clean (recipientFindings Γ (actualRecipients Γ S) L) ↔
      RecipientsIncluded Γ S {b | b ∈ L} := by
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
    (∀ f ∈ L.map (conditionFindings Γ S rule), Clean f) ↔
      ∀ b ∈ L, BindingCondition Γ S rule b := by
  simp only [List.mem_map, forall_exists_index, and_imp, forall_apply_eq_imp_iff₂]
  exact forall₂_congr fun _ _ => clean_condition

omit wf henv in
theorem clean_basis_iff {n : String} (hn : n ∈ admitBaseFacts) :
    Clean (basisFindings S n) ↔ S.fact? n = some (.bool true) :=
  clean_basis.trans (factState_true hS hn)

omit wf henv in
theorem clean_env_iff :
    Clean (envFindings S) ↔ S.fact? "environment_observers_complete" = some (.bool true) :=
  clean_env.trans (factState_true hS (by decide))

/-- CONTRACT.md § 4.3: the `admit` premises are clean exactly when admit is
derivable. -/
theorem clean_admit_iff :
    (∀ f ∈ premiseFindings Γ S "admit", Clean f) ↔ AdmitDerivable Γ S := by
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
theorem clean_emit_iff (hdig : (S.fact? "output_content_digest").isSome = true)
    (hcl : S.classification = "classified") :
    (∀ f ∈ premiseFindings Γ S "emit", Clean f) ↔ EmitDerivable Γ S := by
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
    (hdig : (S.fact? "output_content_digest").isSome = true)
    (hcl : S.classification = "classified") :
    (∀ f ∈ premiseFindings Γ S a, Clean f) ↔ HandoverDerivable Γ S a := by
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
      (S.fact? "output_content_digest").isSome = true ∧ S.classification = "classified") :
    (∀ f ∈ premiseFindings Γ S rule, Clean f) ↔ Derivable Γ S rule := by
  rcases proofRules_cases hr with rfl | rfl | rfl | rfl
  · exact clean_admit_iff wf hS henv
  · exact clean_emit_iff wf hS henv (hout (by decide)).1 (hout (by decide)).2
  · exact clean_handover_iff wf hS henv (by decide) (hout (by decide)).1 (hout (by decide)).2
  · exact clean_handover_iff wf hS henv (by decide) (hout (by decide)).1 (hout (by decide)).2

end Branches

/-! ## What `Derivable` carries besides the premises -/

theorem Derivable.mem_proofRules {Γ : Registry} {S : Snapshot} {a : String}
    (h : Derivable Γ S a) : a ∈ proofRules := by
  unfold Derivable at h
  split at h
  all_goals first | decide | exact h.elim

theorem Derivable.environment {Γ : Registry} {S : Snapshot} {a : String}
    (h : Derivable Γ S a) : ∃ env, Γ.environment? S.environment = some env := by
  unfold Derivable at h
  split at h
  · obtain ⟨env, henv, -⟩ := h.recipientInclusion; exact ⟨env, henv⟩
  · obtain ⟨env, henv, -⟩ := h.recipientInclusion; exact ⟨env, henv⟩
  · obtain ⟨env, henv, -⟩ := h.recipientInclusion; exact ⟨env, henv⟩
  · obtain ⟨env, henv, -⟩ := h.recipientInclusion; exact ⟨env, henv⟩
  · exact h.elim

theorem Derivable.output {Γ : Registry} {S : Snapshot} {a : String} (h : Derivable Γ S a)
    (ho : a ∈ outputOperations) :
    (S.fact? "output_content_digest").isSome = true ∧ S.classification = "classified" := by
  unfold Derivable at h
  split at h
  · exact absurd ho (by decide)
  · exact ⟨h.digest, h.classified⟩
  · exact ⟨h.digest, h.classified⟩
  · exact ⟨h.digest, h.classified⟩
  · exact h.elim

/-! ## Soundness and completeness -/

/-- `derive` permits only what the contract derives, with the tree of § 2.5. -/
theorem derive_sound {Γ : Registry} {S : Snapshot} {I : Intent} {P : Proof}
    (wf : Γ.WellFormed) (hS : S.WellFormed) (h : derive Γ S I = .decision (.permit P)) :
    Derivable Γ S I.operation ∧ P = buildProof Γ S I := by
  obtain ⟨hr, henv, hout, hd⟩ := derive_decision h
  obtain ⟨env, henv'⟩ := Option.isSome_iff_exists.1 henv
  obtain ⟨hclean, hP⟩ := decideRule_permit hd
  exact ⟨(premises_clean_iff wf hS henv' (List.contains_iff_mem.1 hr) hout).1 hclean, hP⟩

/-- `derive` permits whatever the contract derives. -/
theorem derive_complete {Γ : Registry} {S : Snapshot} {I : Intent}
    (wf : Γ.WellFormed) (hS : S.WellFormed) (h : Derivable Γ S I.operation) :
    derive Γ S I = .decision (.permit (buildProof Γ S I)) := by
  have hr := h.mem_proofRules
  obtain ⟨env, henv⟩ := h.environment
  have hclean := (premises_clean_iff wf hS henv hr h.output).2 h
  have hdig : (outputOperations.contains I.operation &&
      (S.facts.lookup "output_content_digest").isNone) = false := by
    by_cases ho : I.operation ∈ outputOperations
    · have hs := (h.output ho).1
      simp only [Snapshot.fact?] at hs
      simp [hs]
    · simp [ho]
  have hcls : (outputOperations.contains I.operation && S.classification != "classified") =
      false := by
    by_cases ho : I.operation ∈ outputOperations
    · simp [(h.output ho).2]
    · simp [ho]
  unfold derive
  simp only [List.contains_iff_mem.2 hr, henv, hdig, hcls, Bool.not_true, Bool.false_eq_true,
    ite_false, Option.isNone_some]
  rw [decideRule_of_clean hclean]

/-! ## More facts, the same verdict -/

/-- `S'` knows at least the facts of `S` and agrees on everything else. -/
structure Snapshot.Refines (S S' : Snapshot) : Prop where
  facts : S.fact? ⊑ S'.fact?
  bindings : S'.workspaceBindings = S.workspaceBindings
  valid : S'.workspaceValid = S.workspaceValid
  environment : S'.environment = S.environment
  classification : S'.classification = S.classification
  labels : S'.objectLabels = S.objectLabels

section Refines

variable {Γ : Registry} {S S' : Snapshot} (hR : S.Refines S')
include hR

theorem Snapshot.Refines.checked (rule : String) : checkedLabel rule S' = checkedLabel rule S := by
  simp only [checkedLabel, hR.labels, hR.bindings]

theorem Snapshot.Refines.fact {n : String} {v : JVal} (h : S.fact? n = some v) :
    S'.fact? n = some v :=
  hR.facts n v h

theorem RecipientsIncluded.refines {L : Set String} (h : RecipientsIncluded Γ S L) :
    RecipientsIncluded Γ S' L := by
  obtain ⟨env, henv, hsub⟩ := h
  exact ⟨env, hR.environment ▸ henv, hsub⟩

theorem BindingCondition.refines {a b : String} (h : BindingCondition Γ S a b) :
    BindingCondition Γ S' a b := by
  obtain ⟨j, e, hj, he, hev⟩ := h
  exact ⟨j, e, hj, he, eval_true_stable hR.facts hev⟩

theorem derivable_refines {rule : String} (h : Derivable Γ S rule) : Derivable Γ S' rule := by
  have hdig : (S.fact? "output_content_digest").isSome = true →
      (S'.fact? "output_content_digest").isSome = true := fun hd => by
    obtain ⟨v, hv⟩ := Option.isSome_iff_exists.1 hd
    rw [hR.fact hv]; rfl
  have hw : S'.wBindings = S.wBindings := by simp only [Snapshot.wBindings, hR.bindings]
  have hx : S'.xLabel = S.xLabel := by simp only [Snapshot.xLabel, hR.labels]
  have hy : S'.yLabel = S.yLabel := by simp only [Snapshot.yLabel, hR.labels]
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
theorem derive_permit_stable {Γ : Registry} {S S' : Snapshot} {I : Intent} {P : Proof}
    (wf : Γ.WellFormed) (hS : S.WellFormed) (hS' : S'.WellFormed) (hR : S.Refines S')
    (h : derive Γ S I = .decision (.permit P)) :
    derive Γ S' I = .decision (.permit (buildProof Γ S' I)) :=
  derive_complete wf hS' (derivable_refines hR (derive_sound wf hS h).1)

/-- A blocking base fact stays blocking: a known `false` stays known. -/
theorem blocks_basis {S S' : Snapshot} {n : String} (hR : S.Refines S')
    (h : (basisFindings S n).blockers ≠ []) : (basisFindings S' n).blockers ≠ [] := by
  have hf : factState S n = .false := by
    unfold basisFindings at h
    cases hs : factState S n <;> simp [hs, holds, lacking] at h ⊢
  have hf' : factState S' n = .false := by
    unfold factState at hf ⊢
    cases hv : S.fact? n with
    | none => simp [hv] at hf
    | some v => rw [hR.facts n v hv]; simpa [hv] using hf
  simp only [basisFindings, hf']
  split <;> simp [blocking]

/-- A blocking condition stays blocking: a missing rule stays missing, a
known `false` stays `false` (`eval_mono`). -/
theorem blocks_condition {Γ : Registry} {S S' : Snapshot} {rule b : String} (hR : S.Refines S')
    (h : (conditionFindings Γ S rule b).blockers ≠ []) :
    (conditionFindings Γ S' rule b).blockers ≠ [] := by
  unfold conditionFindings at h ⊢
  split
  · simp [blocking]
  · next e he =>
    rw [he] at h
    dsimp only at h
    have hfalse : eval S.fact? e = .false := by
      cases hv : eval S.fact? e <;> simp [hv, holds, lacking] at h ⊢
    have hfalse' : eval S'.fact? e = .false := by
      rcases eval_mono hR.facts e with hu | heq
      · rw [hfalse] at hu; cases hu
      · rw [← heq, hfalse]
    rw [hfalse']
    simp [blocking]

theorem actualRecipients_refines {Γ : Registry} {S S' : Snapshot} (hR : S.Refines S') :
    actualRecipients Γ S' = actualRecipients Γ S := by
  simp only [actualRecipients, hR.environment]

/-- Every blocker of `S` has a counterpart in `S'`. -/
theorem blockers_stable {Γ : Registry} {S S' : Snapshot} {rule : String} (hR : S.Refines S')
    (h : blockersOf (premiseFindings Γ S rule) ≠ []) :
    blockersOf (premiseFindings Γ S' rule) ≠ [] := by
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
  have hq : quarantineFindings S' = quarantineFindings S := by
    simp only [quarantineFindings, hR.classification]
  have hw : workspaceFindings S' = workspaceFindings S := by
    simp only [workspaceFindings, hR.valid]
  have hli : labelInclusionFindings S' (checkedLabel rule S') =
      labelInclusionFindings S (checkedLabel rule S) := by
    simp only [labelInclusionFindings, hR.labels, hR.checked]
  have hlp : labelPreservationFindings S' (checkedLabel rule S') =
      labelPreservationFindings S (checkedLabel rule S) := by
    simp only [labelPreservationFindings, hR.bindings, hR.checked]
  have hrec : recipientFindings Γ (actualRecipients Γ S') (checkedLabel rule S') =
      recipientFindings Γ (actualRecipients Γ S) (checkedLabel rule S) := by
    rw [actualRecipients_refines hR, hR.checked]
  have henv : (envFindings S).blockers = [] := by
    unfold envFindings; split <;> rfl
  unfold premiseFindings at hf ⊢
  dsimp only at hf ⊢
  rw [hli, hlp, hrec]
  have hc : ∀ b ∈ checkedLabel rule S, (conditionFindings Γ S rule b).blockers ≠ [] →
      ∃ a, a ∈ checkedLabel rule S' ∧ (conditionFindings Γ S' rule a).blockers ≠ [] :=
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
theorem derive_deny_stable {Γ : Registry} {S S' : Snapshot} {I : Intent} {bs : List Blocker}
    (hR : S.Refines S') (h : derive Γ S I = .decision (.deny bs)) :
    ∃ bs', derive Γ S' I = .decision (.deny bs') := by
  obtain ⟨hr, henv, hout, hd⟩ := derive_decision h
  have hb : blockersOf (premiseFindings Γ S I.operation) ≠ [] := by
    intro hnil
    unfold decideRule at hd
    simp [hnil] at hd
    split at hd <;> cases hd
  have hb' := blockers_stable (Γ := Γ) hR hb
  refine ⟨blockersOf (premiseFindings Γ S' I.operation), ?_⟩
  have hdig : (outputOperations.contains I.operation &&
      (S'.facts.lookup "output_content_digest").isNone) = false := by
    by_cases ho : I.operation ∈ outputOperations
    · obtain ⟨v, hv⟩ := Option.isSome_iff_exists.1 (hout ho).1
      have hv' := hR.facts _ _ hv
      simp only [Snapshot.fact?] at hv'
      simp [hv']
    · simp [ho]
  have hcls : (outputOperations.contains I.operation && S'.classification != "classified") =
      false := by
    by_cases ho : I.operation ∈ outputOperations
    · simp [hR.classification, (hout ho).2]
    · simp [ho]
  have henv' : (Γ.environment? S'.environment).isNone = false := by
    rw [hR.environment]; simpa using henv
  unfold derive decideRule
  simp only [hr, henv', hdig, hcls, Bool.not_true, Bool.false_eq_true, ite_false]
  simp [hb']

end KomkiSpec
