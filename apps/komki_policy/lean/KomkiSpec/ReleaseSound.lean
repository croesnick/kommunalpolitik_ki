import KomkiSpec.Release
import KomkiSpec.DeriveSound

/-!
# What a release permit means, and that it is used up

A release branch permits without a tree (`proof: null`, CONTRACT.md § 4.6
step 4), so `verify` has nothing to check, and the proofs read
`deriveWithRelease` directly, in two layers:

1. `releaseBlockers_nil` splits a permit into its lists of blockers; one lemma
   per list turns "no blocker" into the proposition it establishes
   (`releaseChecks_nil`, `*_blockers_nil`).
2. `AktionDerivable` and `OffenlegungDerivable` state the premises of § 4.6
   and § 4.9 about registry, snapshot, release and stand; `aktion_permit` and
   `offenlegung_permit` assemble them.

A third layer to a rule of RFC 0003 is missing on purpose. An
Aktionsfreigabe bridges the basis and the conditions of the bindings, for
`emit` and `transfer` also the recipient check (CONTRACT.md § 4.6). RFC 0003
gives it no rule with a formula (R.6.1), and `Step` has one case per rule. A
Lockerung (R.5.7) is not a regular `Step`, because A.3 holds only without one.
Which bindings a Lockerung needs a Befugnis for is open (#638).

`release_single_use`: once `advance` has committed the planned consumption,
the same release never permits again, at that stand or any later one (B.8,
PACE nonce). `advance_cas`: of two proposals for the same stand at most one
commits.
-/

namespace KomkiSpec

/-- The release checks of § 4.6 step 3 hold. -/
def ReleaseValid (Γ : Registry) (R : Release) (St : Stand) (callHash : String) : Prop :=
  R.callHash = callHash ∧ R.validFrom ≤ St.asOf ∧ St.asOf ≤ R.validUntil ∧
  St.consumed.lookup R.nonce = none ∧ R.scope = St.scope ∧ R.authority ∈ Γ.observers

theorem window_nil_iff {a f u : Int} {x y : Blocker} :
    (if a < f then [x] else if a > u then [y] else []) = [] ↔ f ≤ a ∧ a ≤ u := by
  by_cases h1 : a < f
  · simp only [h1, ite_true, List.cons_ne_nil, false_iff]; omega
  · by_cases h2 : a > u
    · simp only [h1, h2, ite_false, ite_true, List.cons_ne_nil, false_iff]; omega
    · simp only [h1, h2, ite_false, true_iff]; omega

theorem releaseChecks_nil {Γ : Registry} {R : Release} {St : Stand} {c : String} :
    releaseChecks Γ R St c = [] ↔ ReleaseValid Γ R St c := by
  unfold releaseChecks ReleaseValid
  simp only [List.append_eq_nil_iff, window_nil_iff, beq_iff_eq, List.contains_iff_mem]
  cases St.consumed.lookup R.nonce <;> simp [and_assoc]

/-- The permit of a release branch: no blocker at all. -/
theorem releaseBlockers_nil {Γ : Registry} {S : Snapshot} {I : Intent} {R : Release}
    {St : Stand} {c : String} {P : Proposal}
    (h : deriveWithRelease Γ S I R St c = .decision (.permit P)) :
    releaseBlockers Γ S I.operation R St c = [] ∧ P = proposalOf R St c ∧
    outputOperations.contains I.operation = true ∧ (Γ.environment? S.environment).isSome = true := by
  unfold deriveWithRelease at h
  split at h; · cases h
  next henv =>
  split at h; · cases h
  next hop =>
  split at h; · cases h
  split at h; · cases h
  split at h; · cases h
  split at h
  · next hb =>
    cases h
    simp only [Option.isNone_iff_eq_none, ← ne_eq,
      Option.ne_none_iff_isSome] at henv
    simp only [Bool.not_eq_true', Bool.not_eq_false] at hop
    exact ⟨hb, rfl, hop, henv⟩
  · cases h

theorem workspace_blockers_nil {S : Snapshot} (h : (workspaceFindings S).blockers = []) :
    S.workspaceValid = true := by
  unfold workspaceFindings at h
  cases hv : S.workspaceValid <;> simp_all [blocking]

theorem preservation_blockers_nil {S : Snapshot} {checked : List String}
    (h : (labelPreservationFindings S checked).blockers = []) :
    ∀ b ∈ S.workspaceBindings, b ∈ checked :=
  clean_labelPreservation.1 ⟨h, by unfold labelPreservationFindings; split <;> rfl⟩

theorem recipient_blockers_nil {Γ : Registry} {rho checked : List String}
    (h : (recipientFindings Γ rho checked).blockers = []) :
    ∀ o ∈ rho, o ∈ allowedRecipients Γ checked :=
  clean_recipient.1 ⟨h, by unfold recipientFindings; dsimp only; split <;> rfl⟩

theorem env_blockers_nil {S : Snapshot} (h : envObserverBlockers S "store" = []) :
    factState S "environment_observers_complete" = .true := by
  unfold envObserverBlockers at h
  by_cases hf : factState S "environment_observers_complete" = .true
  · exact hf
  · simp [unbridgeableOps, hf] at h

/-- No recipient blocker: the observers ρ_Γ(c) of the snapshot's environment
lie in R_Γ(L). -/
theorem recipientsIncluded_of_blockers {Γ : Registry} (wf : Γ.WellFormed) {S : Snapshot}
    {L env : List String} (henv : Γ.environment? S.environment = some env)
    (h : (recipientFindings Γ (actualRecipients Γ S) L).blockers = []) :
    RecipientsIncluded Γ S {b | b ∈ L} := by
  refine (recipientsIncluded_of_env henv).2 fun o ho => (mem_allowedRecipients wf).1 ?_
  exact recipient_blockers_nil h o (by simpa [actualRecipients, henv, mem_sortStrings] using ho)

/-! ## Aktionsfreigabe (§ 4.6) -/

/-- The premises of the Aktionsfreigabe branch for the operation `op`
(CONTRACT.md § 4.6 steps 2 and 3): what no GO bridges, then the release
checks. The base facts, the binding conditions and, for `emit` and
`transfer`, the recipient test are what the release bridges; they are no
fields. -/
structure AktionDerivable (Γ : Registry) (S : Snapshot) (op : String) (R : Release)
    (St : Stand) (callHash : String) : Prop where
  /-- Step 2: a GO revives no invalid contract. -/
  workspaceValid : S.workspaceValid = true
  /-- Step 2, `store` and `transfer`: a GO restores no dropped binding, B_W ⊆ λ(y). -/
  labelPreservation : op ∈ handoverOperations → S.wBindings ⊆ S.yLabel
  /-- Step 2, `store`: a GO cannot prove who observes the store (#432). -/
  observersComplete : op = "store" → factState S "environment_observers_complete" = .true
  /-- Step 2, `store`: no GO replaces the recipient test, ρ_Γ(c) ⊆ R_Γ(λ(y)) (#417). -/
  recipientInclusion : op = "store" → RecipientsIncluded Γ S S.yLabel
  /-- Step 3: call hash, window, nonce, scope and authority. -/
  release : ReleaseValid Γ R St callHash

/-- § 4.6: an Aktionsfreigabe bridges neither an invalid contract nor a
dropped binding; for `store` neither the recipient test (#417) nor an
unproven observer list (#432). -/
theorem aktion_permit {Γ : Registry} {S : Snapshot} {I : Intent} {R : Release} {St : Stand}
    {c : String} {P : Proposal} (wf : Γ.WellFormed)
    (h : deriveWithRelease Γ S I R St c = .decision (.permit P))
    (hk : R.kind = "aktionsfreigabe") :
    AktionDerivable Γ S I.operation R St c := by
  obtain ⟨hb, _, _, henv⟩ := releaseBlockers_nil h
  obtain ⟨env, henv⟩ := Option.isSome_iff_exists.1 henv
  have hko : (R.kind == "offenlegungsfreigabe") = false := by rw [hk]; decide
  simp only [releaseBlockers, hko, Bool.false_eq_true, ite_false, aktionBlockers,
    List.append_eq_nil_iff] at hb
  obtain ⟨⟨⟨⟨hw, hobs⟩, hpres⟩, hrec⟩, hchecks⟩ := hb
  refine ⟨workspace_blockers_nil hw, fun hh => ?_, fun hs => ?_, fun hs => ?_,
    releaseChecks_nil.1 hchecks⟩
  · rw [List.contains_iff_mem.2 hh] at hpres
    have := preservation_blockers_nil (by simpa using hpres)
    rwa [checkedLabel_handover hh] at this
  · rw [hs] at hobs
    exact env_blockers_nil hobs
  · rw [hs] at hrec
    have hck : checkedLabel "store" S = S.objectLabels := checkedLabel_handover (by decide)
    exact recipientsIncluded_of_blockers wf henv (by simpa [unbridgeableOps, hck] using hrec)

/-- Which release branch exists (`require_supportable/2`). -/
theorem release_supportable {Γ : Registry} {S : Snapshot} {I : Intent} {R : Release}
    {St : Stand} {c : String} {d : ReleaseDecision}
    (h : deriveWithRelease Γ S I R St c = .decision d) :
    R.kind = "aktionsfreigabe" ∨ (R.kind = "offenlegungsfreigabe" ∧ I.operation = "store") := by
  unfold deriveWithRelease at h
  split at h; · cases h
  split at h; · cases h
  split at h; · cases h
  next hs =>
  simp only [Bool.not_eq_true', Bool.not_eq_false, Bool.or_eq_true, Bool.and_eq_true,
    beq_iff_eq] at hs
  exact hs

/-! ## Offenlegungsfreigabe (§ 4.9) -/

/-- BerechtigtZurLockerung (R.5.7) as CONTRACT.md § 4.9 step 6 reads it:
every binding of λ(y) whose readers miss an observer of the store carries
the Befugnis of the release's authority for the Ausgabeart `art`. R.5.7
asks it for every removed binding (#638). -/
def BerechtigtZurLockerung (Γ : Registry) (S : Snapshot) (R : Release) (art : String) : Prop :=
  ∀ b ∈ lockerungsbeduerftig Γ S.objectLabels (actualRecipients Γ S),
    befugnis Γ b R.authority art = true

/-- The premises of the Offenlegungsfreigabe branch (CONTRACT.md § 4.9 steps
2–7), for a `store`: those of the Aktionsfreigabe, the closed Ausgabeart and
Ziellabel, the Befugnis for every relaxed binding, and the recipient test
under the Ziellabel instead of λ(y). -/
structure OffenlegungDerivable (Γ : Registry) (S : Snapshot) (R : Release) (St : Stand)
    (callHash : String) : Prop where
  /-- Step 2: a GO revives no invalid contract. -/
  workspaceValid : S.workspaceValid = true
  /-- Step 3: y enters the Lockerung with every binding of W, B_W ⊆ λ(y). -/
  labelPreservation : S.wBindings ⊆ S.yLabel
  /-- Step 4: the release checks of § 4.6 step 3. -/
  release : ReleaseValid Γ R St callHash
  /-- Step 5: a GO cannot prove who observes the store (#432). -/
  observersComplete : factState S "environment_observers_complete" = .true
  /-- The Ausgabeart follows from the target environment, the Ziellabel from
  the Ausgabeart, and the release names both. -/
  ausgabeart : ∃ art, R.ausgabeart = some art ∧ zielAusgabeart S.environment = some art ∧
    ausgabeartZiellabel art = some R.ziellabel
  /-- Every binding of the Ziellabel is registered (#632). -/
  ziellabelKnown : ∀ b ∈ R.ziellabel, (Γ.binding? b).isSome
  /-- Step 6: the Befugnis for every binding the Lockerung relaxes. -/
  relaxation : BerechtigtZurLockerung Γ S R (R.ausgabeart.getD "")
  /-- Step 7: ρ_Γ(c) ⊆ R_Γ(Ziellabel); no GO replaces the recipient test. -/
  recipientInclusion : RecipientsIncluded Γ S {b | b ∈ R.ziellabel}

/-- § 4.9, R.5.7: an Offenlegungsfreigabe permits only a store, and only with
the premises of `OffenlegungDerivable`. -/
theorem offenlegung_permit {Γ : Registry} {S : Snapshot} {I : Intent} {R : Release}
    {St : Stand} {c : String} {P : Proposal} (wf : Γ.WellFormed)
    (h : deriveWithRelease Γ S I R St c = .decision (.permit P))
    (hk : R.kind = "offenlegungsfreigabe") :
    I.operation = "store" ∧ OffenlegungDerivable Γ S R St c := by
  have hop : I.operation = "store" := by
    rcases release_supportable h with h' | h'
    · exact absurd (hk.symm.trans h') (by decide)
    · exact h'.2
  obtain ⟨hb, _, _, henv⟩ := releaseBlockers_nil h
  obtain ⟨env, henv⟩ := Option.isSome_iff_exists.1 henv
  simp only [releaseBlockers, hk, beq_self_eq_true, ite_true, offenlegungBlockers,
    List.append_eq_nil_iff] at hb
  obtain ⟨⟨⟨⟨⟨⟨hw, hpres⟩, hchecks⟩, hobs⟩, hziel⟩, hbef⟩, hrec⟩ := hb
  have hck : checkedLabel "store" S = S.objectLabels := checkedLabel_handover (by decide)
  rw [hck] at hpres
  unfold ziellabelBlockers at hziel
  split at hziel; · cases hziel
  next hart =>
  split at hziel; · cases hziel
  next hknown =>
  split at hziel; · cases hziel
  next hzl =>
  simp only [bne_iff_ne, ne_eq, Decidable.not_not] at hart hzl
  obtain ⟨art, hra, hza⟩ := Option.bind_eq_some_iff.1 hzl
  have hreg : ∀ b ∈ R.ziellabel, (Γ.binding? b).isSome := by
    intro b hb
    cases hbb : Γ.binding? b with
    | some _ => rfl
    | none => exact absurd (List.any_eq_true.2 ⟨b, hb, by simp [hbb]⟩) hknown
  refine ⟨hop, workspace_blockers_nil hw, preservation_blockers_nil hpres,
    releaseChecks_nil.1 hchecks, env_blockers_nil hobs, ⟨art, hra, hart.trans hra, hza⟩, hreg,
    ?_, ?_⟩
  · intro b hb
    unfold befugnisBlockers at hbef
    rw [hck, List.filterMap_eq_nil_iff] at hbef
    simpa using hbef b hb
  · unfold ziellabelRecipientBlockers at hrec
    have hall : (R.ziellabel.all fun b => (Γ.binding? b).isSome) = true :=
      List.all_eq_true.2 hreg
    exact recipientsIncluded_of_blockers wf henv (by simpa [hall] using hrec)

/-! ## Single use (§ 2.7, B.8) -/

theorem advance_ok {St St' : Stand} {P : Proposal} (h : advance St P = .ok St') :
    P.standRef = St.ref ∧ P.standVersionAfter = St.version + 1 ∧
    St.consumed.lookup P.nonce = none ∧ St'.version = St.version + 1 ∧
    St'.consumed = (P.nonce, P.releaseId) :: St.consumed := by
  unfold advance at h
  split at h
  · next hc =>
    split at h
    · cases h
    · next hn =>
      cases h
      simp only [Bool.and_eq_true, beq_iff_eq] at hc
      simp only [Option.isSome_iff_ne_none, ne_eq, Decidable.not_not] at hn
      exact ⟨hc.1, hc.2, hn, rfl, rfl⟩
  · cases h

/-- What one stand has consumed, every stand after it has consumed too. -/
theorem advance_keeps {St St' : Stand} {P : Proposal} (h : advance St P = .ok St')
    {n r : String} (hn : St.consumed.lookup n = some r) : St'.consumed.lookup n = some r := by
  obtain ⟨_, _, hfresh, _, hc⟩ := advance_ok h
  rw [hc]
  by_cases he : n = P.nonce
  · subst he; rw [hfresh] at hn; cases hn
  · have hne : (n == P.nonce) = false := by simpa using he
    simp [List.lookup, hne, hn]

/-- One committed transition of the stand (§ 2.7). -/
def Advance (St St' : Stand) : Prop := ∃ P, advance St P = .ok St'

/-- What one stand has consumed, every stand reachable from it by committed
transitions has consumed too. -/
theorem advances_keep {St St' : Stand} (h : Relation.ReflTransGen Advance St St')
    {n r : String} (hn : St.consumed.lookup n = some r) : St'.consumed.lookup n = some r := by
  induction h with
  | refl => exact hn
  | tail _ ha ih =>
    obtain ⟨_, ha⟩ := ha
    exact advance_keeps ha ih

theorem consumed_blocks {Γ : Registry} {S : Snapshot} {op : String} {R : Release} {St : Stand}
    {c r : String} (hn : St.consumed.lookup R.nonce = some r) :
    releaseBlockers Γ S op R St c ≠ [] := by
  have : releaseChecks Γ R St c ≠ [] := by
    intro hnil
    have := (releaseChecks_nil.1 hnil).2.2.2.1
    rw [hn] at this; cases this
  unfold releaseBlockers offenlegungBlockers aktionBlockers
  split <;> simp_all [List.append_eq_nil_iff]

/-- B.8: once the planned consumption is committed, the same release never
permits again, at the next stand or at any stand after it. -/
theorem release_single_use {Γ : Registry} {S : Snapshot} {I : Intent} {R : Release}
    {St St' St'' : Stand} {c : String} {P : Proposal}
    (h : deriveWithRelease Γ S I R St c = .decision (.permit P))
    (ha : advance St P = .ok St') (hlater : Relation.ReflTransGen Advance St' St'')
    (S₂ : Snapshot) (I₂ : Intent) (c₂ : String) (P₂ : Proposal) :
    deriveWithRelease Γ S₂ I₂ R St'' c₂ ≠ .decision (.permit P₂) := by
  intro h₂
  obtain ⟨_, hP, _, _⟩ := releaseBlockers_nil h
  have hnonce : St'.consumed.lookup R.nonce = some R.releaseId := by
    obtain ⟨_, _, _, _, hc⟩ := advance_ok ha
    rw [hc, hP]
    simp [proposalOf, List.lookup]
  exact consumed_blocks (Γ := Γ) (S := S₂) (op := I₂.operation) (c := c₂)
    (advances_keep hlater hnonce)
    (releaseBlockers_nil h₂).1

/-- Compare-and-swap (§ 2.7): of two proposals for the same stand, at most
one commits; the second finds the version already moved on. -/
theorem advance_cas {St St₁ : Stand} {P₁ P₂ : Proposal}
    (h₁ : advance St P₁ = .ok St₁) (h₂ : P₂.standVersionAfter = St.version + 1) :
    advance St₁ P₂ = .refused "stand_version_conflict" := by
  obtain ⟨_, _, _, hv, _⟩ := advance_ok h₁
  unfold advance
  have : (P₂.standVersionAfter == St₁.version + 1) = false := by
    rw [h₂, hv]; simp
  simp [this]

end KomkiSpec
