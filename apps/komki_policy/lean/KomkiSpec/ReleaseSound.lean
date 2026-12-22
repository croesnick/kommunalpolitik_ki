import KomkiSpec.Release
import KomkiSpec.DeriveSound

/-!
# What a release permit means, and that it is used up

A release branch permits without a tree (`proof: null`, CONTRACT.md § 4.6
step 4), so `verify` has nothing to check, and the proofs read
`deriveWithRelease` directly, in two layers:

1. `release_decision` names what the branch checked before it decided.
   `releaseBlockers_nil` splits a permit into its lists of blockers; one lemma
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
The model follows the contract: a Befugnis only for a binding whose readers
miss an observer. R.5.7 asks more; decided in #603, #614 changes the contract.

`release_single_use`: once `advance` has committed the planned consumption,
the same release never permits again, at that stand or any later one (B.8,
PACE nonce). `advance_cas`: of two proposals for the same stand at most one
commits.
-/

namespace KomkiSpec

/-- The release checks of § 4.6 step 3 hold. -/
def ReleaseValid (registry : Registry) (release : Release) (stand : Stand)
    (callHash : String) : Prop :=
  release.callHash = callHash ∧ release.validFrom ≤ stand.asOf ∧ stand.asOf ≤ release.validUntil ∧
  stand.consumed.lookup release.nonce = none ∧ release.scope = stand.scope ∧
      release.authority ∈ registry.observers

theorem window_nil_iff {a f u : Int} {x y : Blocker} :
    (if a < f then [x] else if a > u then [y] else []) = [] ↔ f ≤ a ∧ a ≤ u := by
  by_cases h1 : a < f
  · simp only [h1, ite_true, List.cons_ne_nil, false_iff]; omega
  · by_cases h2 : a > u
    · simp only [h1, h2, ite_false, ite_true, List.cons_ne_nil, false_iff]; omega
    · simp only [h1, h2, ite_false, true_iff]; omega

theorem releaseChecks_nil {registry : Registry} {release : Release} {stand : Stand} {c : String} :
    releaseChecks registry release stand c = [] ↔ ReleaseValid registry release stand c := by
  unfold releaseChecks ReleaseValid
  simp only [List.append_eq_nil_iff, window_nil_iff, beq_iff_eq, List.contains_iff_mem]
  cases stand.consumed.lookup release.nonce <;> simp [and_assoc]

/-- What `deriveWithRelease` checked before it decided: a known environment,
an operation and a kind of release it supports (`require_supportable/2`), and
the output prerequisites of #628, a digest and a `classified` object. -/
theorem release_decision {registry : Registry} {snapshot : Snapshot} {intent : Intent}
    {release : Release} {stand : Stand}
    {c : String} {d : ReleaseDecision}
    (h : deriveWithRelease registry snapshot intent release stand c = .decision d) :
    (registry.environment? snapshot.environment).isSome = true ∧
      outputOperations.contains intent.operation = true ∧
    (release.kind = "aktionsfreigabe" ∨
      (release.kind = "offenlegungsfreigabe" ∧ intent.operation = "store")) ∧
    (snapshot.facts.lookup "output_content_digest").isSome = true ∧
      snapshot.classification = "classified" ∧
    (∀ bs, d = .deny bs →
      bs = releaseBlockers registry snapshot intent.operation release stand c) := by
  unfold deriveWithRelease at h
  split at h; · cases h
  next h1 =>
  split at h; · cases h
  next h2 =>
  split at h; · cases h
  next h3 =>
  split at h; · cases h
  next h4 =>
  split at h; · cases h
  next h5 =>
  refine ⟨by simpa [Option.isSome_iff_ne_none] using h1, by simpa using h2, ?_, by simpa using h4,
    by simpa using h5, ?_⟩
  · by_cases hk : release.kind = "aktionsfreigabe"
    · exact Or.inl hk
    · right
      simp_all
  · intro bs hd
    subst hd
    split at h
    · cases h
    · next hb => cases h; rfl

/-- The permit of a release branch: no blocker at all. -/
theorem releaseBlockers_nil {registry : Registry} {snapshot : Snapshot} {intent : Intent}
    {release : Release}
    {stand : Stand} {c : String} {proposal : Proposal}
    (h : deriveWithRelease registry snapshot intent release stand c = .decision
      (.permit proposal)) :
    releaseBlockers registry snapshot intent.operation release stand c = [] ∧
      proposal = proposalOf release stand c ∧
    outputOperations.contains intent.operation = true ∧
      (registry.environment? snapshot.environment).isSome = true := by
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

theorem workspace_blockers_nil {snapshot : Snapshot}
    (h : (workspaceFindings snapshot).blockers = []) :
    snapshot.workspaceValid = true := by
  unfold workspaceFindings at h
  cases hv : snapshot.workspaceValid <;> simp_all [blocking]

theorem preservation_blockers_nil {snapshot : Snapshot} {checked : List String}
    (h : (labelPreservationFindings snapshot checked).blockers = []) :
    ∀ b ∈ snapshot.workspaceBindings, b ∈ checked :=
  clean_labelPreservation.1 ⟨h, by unfold labelPreservationFindings; split <;> rfl⟩

theorem recipient_blockers_nil {registry : Registry} {rho checked : List String}
    (h : (recipientFindings registry rho checked).blockers = []) :
    ∀ o ∈ rho, o ∈ allowedRecipients registry checked :=
  clean_recipient.1 ⟨h, by unfold recipientFindings; dsimp only; split <;> rfl⟩

theorem env_blockers_nil {snapshot : Snapshot} (h : envObserverBlockers snapshot "store" = []) :
    factState snapshot "environment_observers_complete" = .true := by
  unfold envObserverBlockers at h
  by_cases hf : factState snapshot "environment_observers_complete" = .true
  · exact hf
  · simp [unbridgeableOps, hf] at h

/-- No recipient blocker: the observers ρ_Γ(σ) of the snapshot's environment
lie in R_Γ(L). -/
theorem recipientsIncluded_of_blockers {registry : Registry} (wf : registry.WellFormed)
    {snapshot : Snapshot}
    {L env : List String} (henv : registry.environment? snapshot.environment = some env)
    (h : (recipientFindings registry (actualRecipients registry snapshot) L).blockers = []) :
    RecipientsIncluded registry snapshot {b | b ∈ L} := by
  refine (recipientsIncluded_of_env henv).2 fun o ho => (mem_allowedRecipients wf).1 ?_
  exact recipient_blockers_nil h o (by simpa [actualRecipients, henv, mem_sortStrings] using ho)

/-! ## Aktionsfreigabe (§ 4.6) -/

/-- The premises of the Aktionsfreigabe branch for the operation `op`
(CONTRACT.md § 4.6 steps 1–3): an output operation and its prerequisites, what no GO bridges,
then the release checks. The base facts, the binding conditions and, for
`emit` and `transfer`, the recipient test are what the release bridges; they
are no fields. -/
structure AktionDerivable (registry : Registry) (snapshot : Snapshot) (op : String)
    (release : Release)
    (stand : Stand) (callHash : String) : Prop where
  /-- Only an output has a release branch: no GO admits an object. -/
  output : op = "emit" ∨ op = "transfer" ∨ op = "store"
  /-- Step 1 (#628): the output has a content digest. -/
  digest : (snapshot.fact? "output_content_digest").isSome = true
  /-- Step 1 (#628): the object is `classified`, not in quarantine. -/
  classified : snapshot.classification = "classified"
  /-- Step 2: a GO revives no invalid contract. -/
  workspaceValid : snapshot.workspaceValid = true
  /-- Step 2, `store` and `transfer`: a GO restores no dropped binding, B_W ⊆ λ(y). -/
  labelPreservation : op ∈ handoverOperations → snapshot.wBindings ⊆ snapshot.yLabel
  /-- Step 2, `store`: a GO cannot prove who observes the store (#432). -/
  observersComplete : op = "store" → factState snapshot "environment_observers_complete" = .true
  /-- Step 2, `store`: no GO replaces the recipient test, ρ_Γ(σ) ⊆ R_Γ(λ(y)) (#417). -/
  recipientInclusion : op = "store" → RecipientsIncluded registry snapshot snapshot.yLabel
  /-- Step 3: call hash, window, nonce, scope and authority. -/
  releaseValid : ReleaseValid registry release stand callHash

/-- § 4.6: an Aktionsfreigabe permits only an output (`emit`, `store`,
`transfer`), never an `admit`. It bridges neither a missing digest nor a
quarantine, neither an invalid contract nor a dropped binding; for `store`
neither the recipient test (#417) nor an unproven observer list (#432). -/
theorem aktion_permit {registry : Registry} {snapshot : Snapshot} {intent : Intent}
    {release : Release} {stand : Stand}
    {c : String} {proposal : Proposal} (wf : registry.WellFormed)
    (h : deriveWithRelease registry snapshot intent release stand c = .decision (.permit proposal))
    (hk : release.kind = "aktionsfreigabe") :
    AktionDerivable registry snapshot intent.operation release stand c := by
  obtain ⟨_, hop, _, hdig, hcls, _⟩ := release_decision h
  obtain ⟨hb, _, _, henv⟩ := releaseBlockers_nil h
  obtain ⟨env, henv⟩ := Option.isSome_iff_exists.1 henv
  have hko : (release.kind == "offenlegungsfreigabe") = false := by rw [hk]; decide
  simp only [releaseBlockers, hko, Bool.false_eq_true, ite_false, aktionBlockers,
    List.append_eq_nil_iff] at hb
  obtain ⟨⟨⟨⟨hw, hobs⟩, hpres⟩, hrec⟩, hchecks⟩ := hb
  refine ⟨by simpa [outputOperations] using hop, hdig, hcls, workspace_blockers_nil hw,
    fun hh => ?_, fun hs => ?_, fun hs => ?_, releaseChecks_nil.1 hchecks⟩
  · rw [List.contains_iff_mem.2 hh] at hpres
    have := preservation_blockers_nil (by simpa using hpres)
    rwa [checkedLabel_handover hh] at this
  · rw [hs] at hobs
    exact env_blockers_nil hobs
  · rw [hs] at hrec
    have hck : checkedLabel "store" snapshot = snapshot.objectLabels :=
        checkedLabel_handover (by decide)
    exact recipientsIncluded_of_blockers wf henv (by simpa [unbridgeableOps, hck] using hrec)

/-! ## Offenlegungsfreigabe (§ 4.9) -/

/-- BerechtigtZurLockerung (R.5.7) as CONTRACT.md § 4.9 step 6 reads it:
every binding of λ(y) whose readers miss an observer of the store carries
the entry {authority of the release, `readers`, `art`}. Stated without
`lockerungsbeduerftig` and `befugnis`, which the branch computes with: a
mistake there breaks `offenlegung_permit`, even if `derive.ex` has the same
one. R.5.7 asks the Befugnis for every removed binding (#603). -/
def BerechtigtZurLockerung (registry : Registry) (snapshot : Snapshot) (release : Release)
    (art : String) : Prop :=
  ∀ b ∈ snapshot.yLabel, ∀ env, registry.environment? snapshot.environment = some env →
    ¬ {o | o ∈ env} ⊆ registry.rules.readers b →
      ∃ bd, registry.binding? b = some bd ∧ (release.authority, "readers", art) ∈ bd.befugnisse

/-- No Befugnis blocker: the release's authority may relax every binding that
needs it. -/
theorem berechtigt_of_blockers {registry : Registry} {snapshot : Snapshot} {release : Release}
    (h : befugnisBlockers registry snapshot release = []) :
    BerechtigtZurLockerung registry snapshot release (release.ausgabeart.getD "") := by
  intro b hb env henv hmiss
  obtain ⟨o, ho, hno⟩ := Set.not_subset.1 hmiss
  unfold befugnisBlockers at h
  rw [checkedLabel_handover (by decide), List.filterMap_eq_nil_iff] at h
  have hbef : befugnis registry b release.authority (release.ausgabeart.getD "") = true := by
    simpa using h b (List.mem_filter.2 ⟨hb, by
      cases hbd : registry.binding? b with
      | none => rfl
      | some bd =>
        have hno : o ∉ bd.readers := by simpa [Registry.rules, Registry.readersOf, hbd] using hno
        have ho : o ∈ actualRecipients registry snapshot := by
          simpa [actualRecipients, henv, mem_sortStrings] using ho
        simpa using ⟨o, ho, hno⟩⟩)
  unfold befugnis at hbef
  cases hbd : registry.binding? b with
  | none => simp [hbd] at hbef
  | some bd => exact ⟨bd, rfl, by simpa [hbd, and_assoc] using hbef⟩

/-- The premises of the Offenlegungsfreigabe branch (CONTRACT.md § 4.9 steps
1–7), for a `store`: those of the Aktionsfreigabe, the closed Ausgabeart and
Ziellabel, the Befugnis for every relaxed binding, and the recipient test
under the Ziellabel instead of λ(y). -/
structure OffenlegungDerivable (registry : Registry) (snapshot : Snapshot) (release : Release)
    (stand : Stand)
    (callHash : String) : Prop where
  /-- Step 1 (#628): the output has a content digest. -/
  digest : (snapshot.fact? "output_content_digest").isSome = true
  /-- Step 1 (#628): the object is `classified`, not in quarantine. -/
  classified : snapshot.classification = "classified"
  /-- Step 2: a GO revives no invalid contract. -/
  workspaceValid : snapshot.workspaceValid = true
  /-- Step 3: y enters the Lockerung with every binding of W, B_W ⊆ λ(y). -/
  labelPreservation : snapshot.wBindings ⊆ snapshot.yLabel
  /-- Step 4: the release checks of § 4.6 step 3. -/
  releaseValid : ReleaseValid registry release stand callHash
  /-- Step 5: a GO cannot prove who observes the store (#432). -/
  observersComplete : factState snapshot "environment_observers_complete" = .true
  /-- The Ausgabeart follows from the target environment, the Ziellabel from
  the Ausgabeart, and the release names both. -/
  ausgabeart : ∃ art, release.ausgabeart = some art ∧
      zielAusgabeart snapshot.environment = some art ∧
    ausgabeartZiellabel art = some release.ziellabel
  /-- Every binding of the Ziellabel is registered (#632). -/
  ziellabelKnown : ∀ b ∈ release.ziellabel, (registry.binding? b).isSome
  /-- Step 6: the Befugnis for every binding the Lockerung relaxes. -/
  relaxation : BerechtigtZurLockerung registry snapshot release (release.ausgabeart.getD "")
  /-- Step 7: ρ_Γ(σ) ⊆ R_Γ(Ziellabel); no GO replaces the recipient test. -/
  recipientInclusion : RecipientsIncluded registry snapshot {b | b ∈ release.ziellabel}

/-- § 4.9, R.5.7: an Offenlegungsfreigabe permits only a store, and only with
the premises of `OffenlegungDerivable`. -/
theorem offenlegung_permit {registry : Registry} {snapshot : Snapshot} {intent : Intent}
    {release : Release}
    {stand : Stand} {c : String} {proposal : Proposal} (wf : registry.WellFormed)
    (h : deriveWithRelease registry snapshot intent release stand c = .decision (.permit proposal))
    (hk : release.kind = "offenlegungsfreigabe") :
    intent.operation = "store" ∧ OffenlegungDerivable registry snapshot release stand c := by
  obtain ⟨_, _, hkind, hdig, hcls, _⟩ := release_decision h
  have hop : intent.operation = "store" := by
    rcases hkind with h' | h'
    · exact absurd (hk.symm.trans h') (by decide)
    · exact h'.2
  obtain ⟨hb, _, _, henv⟩ := releaseBlockers_nil h
  obtain ⟨env, henv⟩ := Option.isSome_iff_exists.1 henv
  simp only [releaseBlockers, hk, beq_self_eq_true, ite_true, offenlegungBlockers,
    List.append_eq_nil_iff] at hb
  obtain ⟨⟨⟨⟨⟨⟨hw, hpres⟩, hchecks⟩, hobs⟩, hziel⟩, hbef⟩, hrec⟩ := hb
  have hck : checkedLabel "store" snapshot = snapshot.objectLabels :=
      checkedLabel_handover (by decide)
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
  have hreg : ∀ b ∈ release.ziellabel, (registry.binding? b).isSome := by
    intro b hb
    cases hbb : registry.binding? b with
    | some _ => rfl
    | none => exact absurd (List.any_eq_true.2 ⟨b, hb, by simp [hbb]⟩) hknown
  refine ⟨hop, hdig, hcls, workspace_blockers_nil hw, preservation_blockers_nil hpres,
    releaseChecks_nil.1 hchecks, env_blockers_nil hobs, ⟨art, hra, hart.trans hra, hza⟩, hreg,
    berechtigt_of_blockers hbef, ?_⟩
  unfold ziellabelRecipientBlockers at hrec
  have hall : (release.ziellabel.all fun b => (registry.binding? b).isSome) = true :=
    List.all_eq_true.2 hreg
  exact recipientsIncluded_of_blockers wf henv (by simpa [hall] using hrec)

/-! ## Single use (§ 2.7, B.8) -/

theorem advance_ok {stand stand' : Stand} {proposal : Proposal}
    (h : advance stand proposal = .ok stand') :
    proposal.standRef = stand.ref ∧ proposal.standVersionAfter = stand.version + 1 ∧
    stand.consumed.lookup proposal.nonce = none ∧ stand'.version = stand.version + 1 ∧
    stand'.consumed = (proposal.nonce, proposal.releaseId) :: stand.consumed := by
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
theorem advance_keeps {stand stand' : Stand} {proposal : Proposal}
    (h : advance stand proposal = .ok stand')
    {n r : String} (hn : stand.consumed.lookup n = some r) : stand'.consumed.lookup n = some r := by
  obtain ⟨_, _, hfresh, _, hc⟩ := advance_ok h
  rw [hc]
  by_cases he : n = proposal.nonce
  · subst he; rw [hfresh] at hn; cases hn
  · have hne : (n == proposal.nonce) = false := by simpa using he
    simp [List.lookup, hne, hn]

/-- One committed transition of the stand (§ 2.7). -/
def Advance (stand stand' : Stand) : Prop := ∃ proposal, advance stand proposal = .ok stand'

/-- What one stand has consumed, every stand reachable from it by committed
transitions has consumed too. -/
theorem advances_keep {stand stand' : Stand} (h : Relation.ReflTransGen Advance stand stand')
    {n r : String} (hn : stand.consumed.lookup n = some r) : stand'.consumed.lookup n = some r := by
  induction h with
  | refl => exact hn
  | tail _ ha ih =>
    obtain ⟨_, ha⟩ := ha
    exact advance_keeps ha ih

theorem consumed_blocks {registry : Registry} {snapshot : Snapshot} {op : String}
    {release : Release} {stand : Stand}
    {c r : String} (hn : stand.consumed.lookup release.nonce = some r) :
    releaseBlockers registry snapshot op release stand c ≠ [] := by
  have : releaseChecks registry release stand c ≠ [] := by
    intro hnil
    have := (releaseChecks_nil.1 hnil).2.2.2.1
    rw [hn] at this; cases this
  unfold releaseBlockers offenlegungBlockers aktionBlockers
  split <;> simp_all [List.append_eq_nil_iff]

/-- B.8: once the planned consumption is committed, the same release never
permits again, at the next stand or at any stand after it. -/
theorem release_single_use {registry : Registry} {snapshot : Snapshot} {intent : Intent}
    {release : Release}
    {stand stand' stand'' : Stand} {c : String} {proposal : Proposal}
    (h : deriveWithRelease registry snapshot intent release stand c = .decision (.permit proposal))
    (ha : advance stand proposal = .ok stand')
    (hlater : Relation.ReflTransGen Advance stand' stand'')
    (snapshot₂ : Snapshot) (intent₂ : Intent) (c₂ : String) (proposal₂ : Proposal) :
    deriveWithRelease registry snapshot₂ intent₂ release stand'' c₂ ≠ .decision
      (.permit proposal₂) := by
  intro h₂
  obtain ⟨_, hP, _, _⟩ := releaseBlockers_nil h
  have hnonce : stand'.consumed.lookup release.nonce = some release.releaseId := by
    obtain ⟨_, _, _, _, hc⟩ := advance_ok ha
    rw [hc, hP]
    simp [proposalOf, List.lookup]
  exact consumed_blocks (registry := registry) (snapshot := snapshot₂)
      (op := intent₂.operation) (c := c₂)
    (advances_keep hlater hnonce)
    (releaseBlockers_nil h₂).1

/-- Compare-and-swap (§ 2.7): of two proposals for the same stand, at most
one commits; the second finds the version already moved on. -/
theorem advance_cas {stand stand₁ : Stand} {proposal₁ proposal₂ : Proposal}
    (h₁ : advance stand proposal₁ = .ok stand₁)
    (h₂ : proposal₂.standVersionAfter = stand.version + 1) :
    advance stand₁ proposal₂ = .refused "stand_version_conflict" := by
  obtain ⟨_, _, _, hv, _⟩ := advance_ok h₁
  unfold advance
  have : (proposal₂.standVersionAfter == stand₁.version + 1) = false := by
    rw [h₂, hv]; simp
  simp [this]

end KomkiSpec
