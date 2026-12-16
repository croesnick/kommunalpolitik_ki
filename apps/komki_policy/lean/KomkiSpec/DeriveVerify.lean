import KomkiSpec.DeriveSound

/-!
# `verify` accepts every tree `derive` builds

`derive_verifies`: the proof tree of a `permit` passes `verify` against the
same registry, snapshot and intent. With `derive_complete` this is the
converse of `verify_sound` (`verify_complete`): `verify` accepts the tree
`derive` builds for every derivable operation. `derive`'s trees are exactly
as strong as the contract asks, neither weaker nor stricter.
-/

namespace KomkiSpec

@[simp] theorem mkPremise_name {n k : String} {e : List (String × JVal)} :
    (mkPremise n k e).name = n := rfl
@[simp] theorem mkPremise_kind {n k : String} {e : List (String × JVal)} :
    (mkPremise n k e).kind = k := rfl
@[simp] theorem mkPremise_value {n k : String} {e : List (String × JVal)} :
    (mkPremise n k e).value = true := rfl
theorem mkPremise_get {n k key : String} {e : List (String × JVal)} :
    (mkPremise n k e).get? key =
      ([("name", JVal.str n), ("kind", JVal.str k), ("value", JVal.bool true)] ++ e).lookup key :=
  rfl
@[simp] theorem basisPremise_name {S : Snapshot} {n : String} : (basisPremise S n).name = n := rfl
@[simp] theorem basisPremise_kind {S : Snapshot} {n : String} :
    (basisPremise S n).kind = "fact" := rfl
@[simp] theorem conditionPremise_name {Γ : Registry} {r b : String} :
    (conditionPremise Γ r b).name = "binding_condition" := rfl
@[simp] theorem conditionPremise_kind {Γ : Registry} {r b : String} :
    (conditionPremise Γ r b).kind = "condition" := rfl
theorem conditionPremise_binding {Γ : Registry} {r b : String} :
    (conditionPremise Γ r b).strField? "binding" = some b := by
  simp [conditionPremise, mkPremise, Premise.strField?, Premise.get?, List.lookup]

theorem conditionBindings_conditions {Γ : Registry} {rule : String} (L : List String) :
    conditionBindings (L.map (conditionPremise Γ rule)) = L := by
  induction L with
  | nil => rfl
  | cons b bs ih =>
    unfold conditionBindings at ih ⊢
    rw [List.map_cons, List.filterMap_cons, ih]
    simp [conditionPremise_binding]

theorem strings_strs (xs : List String) : strings? (xs.map JVal.str) = some xs := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    unfold strings? at ih ⊢
    rw [List.map_cons, List.mapM_cons, ih]
    rfl


theorem conditionPremise_ok {Γ : Registry} {S : Snapshot} {rule b : String}
    (h : BindingCondition Γ S rule b) :
    premiseOk Γ S rule (conditionPremise Γ rule b) = true := by
  obtain ⟨j, e, hj, he, hev⟩ := h
  simp [premiseOk, conditionOk, conditionPremise, mkPremise, Premise.strField?, Premise.get?,
    List.lookup, hj, he, hev]

theorem requiredSet_built {Γ : Registry} {S : Snapshot} {rule : String}
    (hr : rule ∈ proofRules) :
    requiredSetOk rule (checkedLabel rule S) (proofPremises Γ S rule) = true := by
  rcases proofRules_cases hr with rfl | rfl | rfl | rfl <;>
  simp [requiredSetOk, proofPremises, fixedPremises, admitBaseFacts, outputBaseFacts,
    conditionBindings, fitsSlot, requiredPremises, kindTable, List.lookup, mkPremise, basisPremise,
    Premise.strField?, Premise.get?, conditionPremise, boundTo, List.filterMap_map]

theorem premises_built_ok {Γ : Registry} {S : Snapshot} {rule : String}
    (wf : Γ.WellFormed) (hS : S.WellFormed) (hr : rule ∈ proofRules)
    {env : List String} (henv : Γ.environment? S.environment = some env)
    (hd : Derivable Γ S rule) :
    (proofPremises Γ S rule).all (premiseOk Γ S rule) = true := by
  have hrho : actualRecipients Γ S = sortStrings env := actualRecipients_of_env henv
  have hallowed (h : RecipientsIncluded Γ S {b | b ∈ checkedLabel rule S}) :
      ∀ o ∈ sortStrings env, o ∈ allowedRecipients Γ (checkedLabel rule S) :=
    fun o ho => (mem_allowedRecipients wf).2
      ((recipientsIncluded_of_env henv).1 h o (mem_sortStrings.1 ho))
  have hconds (h : ∀ b ∈ checkedLabel rule S, BindingCondition Γ S rule b) :
      ∀ b ∈ checkedLabel rule S, premiseOk Γ S rule (conditionPremise Γ rule b) = true :=
    fun b hb => conditionPremise_ok (h b hb)
  rcases proofRules_cases hr with rfl | rfl | rfl | rfl
  · have h : AdmitDerivable Γ S := hd
    have hf := h.baseFacts
    simp only [admitBaseFacts, List.mem_cons, List.not_mem_nil, or_false, forall_eq_or_imp,
      forall_eq] at hf
    have ha := hallowed (by rw [checkedLabel_admit]; exact h.recipientInclusion)
    have hc := hconds (by rw [checkedLabel_admit]; exact h.bindingConditions)
    rw [checkedLabel_admit] at ha hc
    simp [proofPremises, premiseOk, factPremiseOk, quarantineOk, labelInclusionOk,
      recipientInclusionOk, mkPremise, basisPremise, Premise.strField?, Premise.get?, List.lookup,
      h.workspaceValid, h.notQuarantine, hf, henv, hrho, hS.labelsSorted, checkedLabel_admit,
      List.all_eq_true]
    exact ⟨fun l hl => h.labelInclusion hl, ha, fun b hb => by simpa [premiseOk] using hc b hb⟩
  · have h : EmitDerivable Γ S := hd
    have hf := h.baseFacts
    simp only [outputBaseFacts, List.mem_cons, List.not_mem_nil, or_false, forall_eq_or_imp,
      forall_eq] at hf
    have ha := hallowed (by rw [checkedLabel_emit]; exact h.recipientInclusion)
    have hc := hconds (by rw [checkedLabel_emit]; exact h.bindingConditions)
    rw [checkedLabel_emit] at ha hc
    simp [proofPremises, premiseOk, factPremiseOk, labelAssignmentOk, strs, strings_strs,
      recipientInclusionOk, mkPremise, basisPremise, Premise.strField?, Premise.get?, List.lookup,
      h.workspaceValid, hf, henv, hrho, checkedLabel_emit, hS.bindingsUnique, List.all_eq_true]
    exact ⟨ha, fun b hb => by simpa [premiseOk] using hc b hb⟩
  · have hh : "transfer" ∈ handoverOperations := by decide
    have h : HandoverDerivable Γ S "transfer" := hd
    have hf := h.baseFacts
    simp only [outputBaseFacts, List.mem_cons, List.not_mem_nil, or_false, forall_eq_or_imp,
      forall_eq] at hf
    have ha := hallowed (by rw [checkedLabel_handover hh]; exact h.recipientInclusion)
    have hc := hconds (by rw [checkedLabel_handover hh]; exact h.bindingConditions)
    rw [checkedLabel_handover hh] at ha hc
    simp [proofPremises, premiseOk, factPremiseOk, labelPreservationOk, recipientInclusionOk,
      mkPremise, basisPremise, Premise.strField?, Premise.get?, List.lookup, h.workspaceValid,
      hf, henv, hrho, checkedLabel_handover hh, handoverOperations, List.all_eq_true]
    exact ⟨fun b hb => h.labelPreservation hb, ha, fun b hb => by simpa [premiseOk] using hc b hb⟩
  · have hh : "store" ∈ handoverOperations := by decide
    have h : HandoverDerivable Γ S "store" := hd
    have hf := h.baseFacts
    simp only [outputBaseFacts, List.mem_cons, List.not_mem_nil, or_false, forall_eq_or_imp,
      forall_eq] at hf
    have ha := hallowed (by rw [checkedLabel_handover hh]; exact h.recipientInclusion)
    have hc := hconds (by rw [checkedLabel_handover hh]; exact h.bindingConditions)
    rw [checkedLabel_handover hh] at ha hc
    simp [proofPremises, premiseOk, factPremiseOk, labelPreservationOk, recipientInclusionOk,
      mkPremise, basisPremise, Premise.strField?, Premise.get?, List.lookup, h.workspaceValid,
      hf, henv, hrho, checkedLabel_handover hh, handoverOperations, List.all_eq_true]
    exact ⟨fun b hb => h.labelPreservation hb, ha, fun b hb => by simpa [premiseOk] using hc b hb⟩

/-- `verify` accepts every tree `derive` builds: the tree proves its permit
against the same registry, snapshot and intent. -/
theorem derive_verifies {Γ : Registry} {S : Snapshot} {I : Intent} {P : Proof}
    (wf : Γ.WellFormed) (hS : S.WellFormed) (h : derive Γ S I = .decision (.permit P)) :
    verify Γ S I P = .valid := by
  obtain ⟨hr, henv, hout, hd⟩ := derive_decision h
  obtain ⟨hclean, rfl⟩ := decideRule_permit hd
  obtain ⟨env, henv'⟩ := Option.isSome_iff_exists.1 henv
  have hmem := List.contains_iff_mem.1 hr
  have hall := premises_built_ok wf hS hmem henv'
    ((premises_clean_iff wf hS henv' hmem hout).1 hclean)
  have hreq := requiredSet_built (Γ := Γ) (S := S) hmem
  have hck : sortStrings (checkedLabel I.operation S) = checkedLabel I.operation S := by
    unfold checkedLabel; split <;> simp [hS.labelsSorted, hS.bindingsSorted]
  have hpre : (outputOperations.contains I.operation && !outputInputOk S) = false := by
    by_cases ho : I.operation ∈ outputOperations
    · obtain ⟨hdig, hcl⟩ := hout ho
      simp only [Snapshot.fact?] at hdig
      simp [outputInputOk, hdig, hcl]
    · simp [ho]
  unfold verify
  rw [hpre]
  simp [buildProof, referencesOk, hmem, hck, hreq, hall]

/-- The converse of `verify_sound`: if the intent's operation is derivable,
`verify` accepts the tree `derive` builds for it. -/
theorem verify_complete {Γ : Registry} {S : Snapshot} {I : Intent}
    (wf : Γ.WellFormed) (hS : S.WellFormed) (h : Derivable Γ S I.operation) :
    verify Γ S I (buildProof Γ S I) = .valid :=
  derive_verifies wf hS (derive_complete wf hS h)

end KomkiSpec
