import KomkiSpec.CatalogAgree

/-!
# The catalog of a denied release promises nothing either (CONTRACT.md § 2.8)

`catalog_aktion_effective` and `catalog_offenlegung_effective` cover the
denials of the normal branch. These cover the release branch: when a
release is denied, the catalog offers a fresh GO for the exact call
(§ 2.8, Aktionsfreigabe-Zweig); a release built from that offer, with a
fresh nonce, a window around the stand's time and a fitting authority, is
permitted.
-/

namespace KomkiSpec

/-- What `deriveWithRelease` checked before it decided. -/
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

/-- An Aktionsfreigabe offer of a release catalog: the release was one, no
code of the denial is beyond any GO, and the offer names the call. -/
theorem release_catalog_aktion_mem {registry : Registry} {c : CatalogCtx} {codes : List String}
    {h : String} (hrule : c.rule = "release")
    (hm : Go.aktion h ∈ (catalogGos registry c codes).flatten) :
    (∀ code ∈ codes, unbridgeableFor "release" code = false) ∧
    c.releaseKind ≠ some "offenlegungsfreigabe" ∧ h = c.callHash.getD "" := by
  simp only [catalogGos, List.mem_flatten, List.mem_map] at hm
  obtain ⟨l, ⟨code, _, rfl⟩, hm⟩ := hm
  rw [List.mem_append] at hm
  rcases hm with hm | hm
  · rw [List.mem_filter] at hm
    obtain ⟨hreg, hkeep⟩ := hm
    simp only [hrule, Bool.not_eq_true', Bool.or_eq_false_iff, List.any_eq_false] at hkeep
    obtain ⟨⟨hany, _⟩, _⟩ := hkeep
    unfold regularGos at hreg
    simp only [hrule, beq_self_eq_true, ite_true] at hreg
    split at hreg
    · split at hreg <;> simp at hreg
    · next hk =>
      split at hreg
      · simp at hreg
      · simp only [List.mem_singleton, Go.aktion.injEq] at hreg
        exact ⟨fun k hk' => by simpa using hany k hk', by simpa using hk, hreg⟩
  · simp [hrule] at hm

/-- No empty promise after a denied Aktionsfreigabe (§ 2.8): the fresh GO
the catalog offers is permitted at any stand `stand'`, with a nonce fresh
there and any observer as the granting authority. -/
theorem release_catalog_aktion_effective {registry : Registry} {snapshot : Snapshot}
    {intent : Intent}
    {release : Release} {stand stand' : Stand} {bs : List Blocker} {c h nonce auth : String}
    (hd : deriveWithRelease registry snapshot intent release stand c = .decision (.deny bs))
    (hm : Go.aktion h ∈
      (catalogGos registry (releaseCatalogCtx registry snapshot intent.operation release c)
        (codesOf bs)).flatten)
    (hn : stand'.consumed.lookup nonce = none) (ha : auth ∈ registry.observers) :
    deriveWithRelease registry snapshot intent (aktionRelease h auth nonce stand') stand' c =
      .decision (.permit (proposalOf (aktionRelease h auth nonce stand') stand' c)) := by
  obtain ⟨henv, hop, _, hdig, hcls, hbs⟩ := release_decision hd
  obtain ⟨hany, hkind, hh⟩ := release_catalog_aktion_mem rfl hm
  simp only [releaseCatalogCtx, Option.getD_some, ne_eq, Option.some.injEq] at hkind hh
  have hbs' : bs = aktionBlockers registry snapshot intent.operation release stand c := by
    rw [hbs bs rfl]
    simp only [releaseBlockers, hkind, beq_iff_eq, ite_false]
  have hcode : ∀ b ∈ aktionBlockers registry snapshot intent.operation release stand c,
      unbridgeableFor "release" b.code = false :=
    fun b hb => hany b.code (by rw [hbs']; exact List.mem_map_of_mem hb)
  have hpart : ∀ part : List Blocker,
      (∀ b ∈ part, b ∈ aktionBlockers registry snapshot intent.operation release stand c) →
      (∀ b ∈ part, unbridgeableFor "release" b.code = true) → part = [] := by
    intro part hsub hbad
    cases part with
    | nil => rfl
    | cons b _ =>
      have := hcode b (hsub b List.mem_cons_self)
      rw [hbad b List.mem_cons_self] at this
      cases this
  have hin : ∀ b, b ∈ (workspaceFindings snapshot).blockers ∨
      b ∈ envObserverBlockers snapshot intent.operation ∨
      b ∈ (if handoverOperations.contains intent.operation then
        (labelPreservationFindings snapshot
            (checkedLabel intent.operation snapshot)).blockers else []) ∨
      b ∈ (if unbridgeableOps.contains intent.operation then
        (recipientFindings registry (actualRecipients registry snapshot)
            (checkedLabel intent.operation snapshot)).blockers
        else []) → b ∈ aktionBlockers registry snapshot intent.operation release stand c := by
    intro b hb
    unfold aktionBlockers
    dsimp only
    simp only [List.mem_append]
    rcases hb with hb | hb | hb | hb
    · exact Or.inl (Or.inl (Or.inl (Or.inl hb)))
    · exact Or.inl (Or.inl (Or.inl (Or.inr hb)))
    · exact Or.inl (Or.inl (Or.inr hb))
    · exact Or.inl (Or.inr hb)
  have hw : (workspaceFindings snapshot).blockers = [] := by
    apply hpart
    · intro b hb; exact hin b (Or.inl hb)
    · intro b hb
      unfold workspaceFindings at hb
      split at hb
      · simp [holds] at hb
      · simp only [blocking, List.mem_singleton] at hb
        subst hb
        simp [unbridgeableFor, unbridgeableCodes]
  have hobs : envObserverBlockers snapshot intent.operation = [] := by
    apply hpart
    · intro b hb; exact hin b (Or.inr (Or.inl hb))
    · intro b hb
      unfold envObserverBlockers at hb
      split at hb
      · simp only [List.mem_singleton] at hb
        subst hb
        simp [unbridgeableFor]
      · cases hb
  have hpres : (if handoverOperations.contains intent.operation then
      (labelPreservationFindings snapshot (checkedLabel intent.operation snapshot)).blockers
          else []) = [] := by
    apply hpart
    · intro b hb; exact hin b (Or.inr (Or.inr (Or.inl hb)))
    · intro b hb
      split at hb
      · unfold labelPreservationFindings at hb
        split at hb
        · simp [holds] at hb
        · simp only [blocking, List.mem_singleton] at hb
          subst hb
          simp [unbridgeableFor, unbridgeableCodes]
      · cases hb
  have hrec : (if unbridgeableOps.contains intent.operation then
      (recipientFindings registry (actualRecipients registry snapshot)
          (checkedLabel intent.operation snapshot)).blockers
      else []) = [] := by
    apply hpart
    · intro b hb; exact hin b (Or.inr (Or.inr (Or.inr hb)))
    · intro b hb
      split at hb
      · unfold recipientFindings at hb
        dsimp only at hb
        split at hb
        · cases hb
        · simp only [blocking, List.mem_singleton] at hb
          subst hb
          simp [unbridgeableFor]
      · cases hb
  have hchecks : releaseChecks registry (aktionRelease h auth nonce stand') stand' c = [] :=
    releaseChecks_nil.2 ⟨hh, Int.le_refl _, Int.le_refl _, hn, rfl, ha⟩
  have hblock : releaseBlockers registry snapshot intent.operation
      (aktionRelease h auth nonce stand') stand' c = [] := by
    simp only [releaseBlockers, aktionRelease, aktionBlockers]
    simp only [aktionRelease] at hchecks
    simp only [(by decide : ("aktionsfreigabe" == "offenlegungsfreigabe") = false),
      Bool.false_eq_true, ite_false, hw, hobs, hpres, hrec, hchecks, List.nil_append]
  have henv' : registry.environment? snapshot.environment ≠ none := by
    simpa [Option.isSome_iff_ne_none] using henv
  have hmem : intent.operation ∈ outputOperations := List.contains_iff_mem.1 hop
  have hdig' : (snapshot.facts.lookup "output_content_digest").isNone = false := by simpa using hdig
  unfold deriveWithRelease
  rw [hblock]
  simp [henv', hmem, hdig', hcls, aktionRelease]

/-- The codes no Offenlegungsfreigabe offer survives (`release_transitions/2`). -/
def offenlegungBeyond (code : String) : Bool :=
  unbridgeableCodes.contains code || offenlegungUnbridgeableCodes.contains code ||
    code == "recipient_not_allowed"

/-- An Offenlegungsfreigabe offer of a release catalog: the release was one,
no code of the denial is beyond it, and the offer repeats call, Ausgabeart
and Ziellabel. -/
theorem release_catalog_offenlegung_mem {registry : Registry} {c : CatalogCtx} {codes : List String}
    {h art : String} {zl : List String} (hrule : c.rule = "release")
    (hm : Go.offenlegung h art zl ∈ (catalogGos registry c codes).flatten) :
    c.releaseKind = some "offenlegungsfreigabe" ∧ (∀ code ∈ codes, offenlegungBeyond code = false) ∧
    h = c.callHash.getD "" ∧ art = c.ausgabeart.getD "" ∧ zl = c.ziellabel := by
  simp only [catalogGos, List.mem_flatten, List.mem_map] at hm
  obtain ⟨l, ⟨code, _, rfl⟩, hm⟩ := hm
  rw [List.mem_append] at hm
  rcases hm with hm | hm
  · rw [List.mem_filter] at hm
    obtain ⟨hreg, hkeep⟩ := hm
    simp only [hrule, beq_self_eq_true, Bool.true_and, Bool.not_eq_true', Bool.or_eq_false_iff,
      List.any_eq_false] at hkeep
    obtain ⟨⟨hany, hrna⟩, _⟩ := hkeep
    unfold regularGos at hreg
    simp only [hrule, beq_self_eq_true, ite_true] at hreg
    split at hreg
    · next hk =>
      split at hreg
      · simp at hreg
      · simp only [List.mem_singleton, Go.offenlegung.injEq] at hreg
        obtain ⟨h1, h2, h3⟩ := hreg
        refine ⟨by simpa using hk, fun k hk' => ?_, h1, h2, h3⟩
        have := hany k hk'
        simp only [offenlegungBeyond, Bool.or_eq_false_iff, beq_eq_false_iff_ne, ne_eq]
        refine ⟨by simpa using this, fun he => ?_⟩
        subst he
        simp [hk'] at hrna
    · split at hreg <;> simp at hreg
  · simp [hrule] at hm

/-- No empty promise after a denied Offenlegungsfreigabe (§ 2.8, § 4.9):
the fresh GO the catalog offers is permitted at any stand `stand'`, with a nonce
fresh there and an observer holding every needed Befugnis. With nothing to
relax, any observer will do. -/
theorem release_catalog_offenlegung_effective {registry : Registry} {snapshot : Snapshot}
    {intent : Intent}
    {release : Release} {stand stand' : Stand} {bs : List Blocker} {c h art nonce auth : String}
    {zl : List String}
    (hd : deriveWithRelease registry snapshot intent release stand c = .decision (.deny bs))
    (hm : Go.offenlegung h art zl ∈
      (catalogGos registry (releaseCatalogCtx registry snapshot intent.operation release c)
        (codesOf bs)).flatten)
    (hn : stand'.consumed.lookup nonce = none) (ha : auth ∈ registry.observers)
    (hb : ∀ b ∈ lockerungsbeduerftig registry (checkedLabel "store" snapshot)
      (actualRecipients registry snapshot),
      befugnis registry b auth art = true) :
    deriveWithRelease registry snapshot intent
      (offenlegungRelease h art zl auth nonce stand') stand' c =
      .decision
        (.permit (proposalOf (offenlegungRelease h art zl auth nonce stand') stand' c)) := by
  obtain ⟨henv, _, hkop, hdig, hcls, hbs⟩ := release_decision hd
  obtain ⟨hkind, hany, hh, hart, hzl⟩ := release_catalog_offenlegung_mem rfl hm
  simp only [releaseCatalogCtx, Option.getD_some, Option.some.injEq] at hkind hh hart hzl
  have hstore : intent.operation = "store" := by
    rcases hkop with hk | ⟨_, hs⟩
    · exact absurd (hkind.symm.trans hk) (by decide)
    · exact hs
  have hbs' : bs = offenlegungBlockers registry snapshot release stand c := by
    rw [hbs bs rfl]
    simp [releaseBlockers, hkind]
  have hcode : ∀ b ∈ offenlegungBlockers registry snapshot release stand c,
      offenlegungBeyond b.code = false :=
    fun b hb => hany b.code (by rw [hbs']; exact List.mem_map_of_mem hb)
  have hpart : ∀ part : List Blocker,
      (∀ b ∈ part, b ∈ offenlegungBlockers registry snapshot release stand c) →
      (∀ b ∈ part, offenlegungBeyond b.code = true) → part = [] := by
    intro part hsub hbad
    cases part with
    | nil => rfl
    | cons b _ =>
      have := hcode b (hsub b List.mem_cons_self)
      rw [hbad b List.mem_cons_self] at this
      cases this
  have hin : ∀ b, b ∈ (workspaceFindings snapshot).blockers ∨
      b ∈ (labelPreservationFindings snapshot (checkedLabel "store" snapshot)).blockers ∨
      b ∈ envObserverBlockers snapshot "store" ∨ b ∈ ziellabelBlockers registry snapshot release ∨
      b ∈ ziellabelRecipientBlockers registry snapshot release →
          b ∈ offenlegungBlockers registry snapshot release stand c := by
    intro b hb
    unfold offenlegungBlockers
    simp only [List.mem_append]
    rcases hb with hb | hb | hb | hb | hb
    · exact Or.inl (Or.inl (Or.inl (Or.inl (Or.inl (Or.inl hb)))))
    · exact Or.inl (Or.inl (Or.inl (Or.inl (Or.inl (Or.inr hb)))))
    · exact Or.inl (Or.inl (Or.inl (Or.inr hb)))
    · exact Or.inl (Or.inl (Or.inr hb))
    · exact Or.inr hb
  have hw : (workspaceFindings snapshot).blockers = [] := by
    apply hpart
    · intro b hb; exact hin b (Or.inl hb)
    · intro b hb
      unfold workspaceFindings at hb
      split at hb
      · simp [holds] at hb
      · simp only [blocking, List.mem_singleton] at hb
        subst hb
        simp [offenlegungBeyond, unbridgeableCodes]
  have hpres : (labelPreservationFindings snapshot
      (checkedLabel "store" snapshot)).blockers = [] := by
    apply hpart
    · intro b hb; exact hin b (Or.inr (Or.inl hb))
    · intro b hb
      unfold labelPreservationFindings at hb
      split at hb
      · simp [holds] at hb
      · simp only [blocking, List.mem_singleton] at hb
        subst hb
        simp [offenlegungBeyond, unbridgeableCodes]
  have hobs : envObserverBlockers snapshot "store" = [] := by
    apply hpart
    · intro b hb; exact hin b (Or.inr (Or.inr (Or.inl hb)))
    · intro b hb
      unfold envObserverBlockers at hb
      split at hb
      · simp only [List.mem_singleton] at hb
        subst hb
        simp [offenlegungBeyond, offenlegungUnbridgeableCodes]
      · cases hb
  have hzb : ziellabelBlockers registry snapshot release = [] := by
    apply hpart
    · intro b hb; exact hin b (Or.inr (Or.inr (Or.inr (Or.inl hb))))
    · intro b hb
      unfold ziellabelBlockers at hb
      split at hb
      · simp only [List.mem_singleton] at hb; subst hb
        simp [offenlegungBeyond, offenlegungUnbridgeableCodes]
      · split at hb
        · simp only [List.mem_singleton] at hb; subst hb
          simp [offenlegungBeyond, offenlegungUnbridgeableCodes]
        · split at hb
          · simp only [List.mem_singleton] at hb; subst hb
            simp [offenlegungBeyond, offenlegungUnbridgeableCodes]
          · cases hb
  have hzr : ziellabelRecipientBlockers registry snapshot release = [] := by
    apply hpart
    · intro b hb; exact hin b (Or.inr (Or.inr (Or.inr (Or.inr hb))))
    · intro b hb
      unfold ziellabelRecipientBlockers at hb
      split at hb
      · unfold recipientFindings at hb
        dsimp only at hb
        split at hb
        · cases hb
        · simp only [blocking, List.mem_singleton] at hb
          subst hb
          simp [offenlegungBeyond]
      · cases hb
  -- The offer repeats the presented release's Ausgabeart and Ziellabel.
  have hausg : release.ausgabeart = some art := by
    cases ha : release.ausgabeart with
    | none =>
      simp only [ziellabelBlockers, ha, Option.bind_none] at hzb
      split at hzb
      · cases hzb
      · split at hzb
        · cases hzb
        · simp at hzb
    | some a => simp [ha] at hart; rw [hart]
  have hfresh : ∀ (f : Release → List Blocker),
      (∀ release₁ release₂ : Release, release₁.ausgabeart = release₂.ausgabeart →
      release₁.ziellabel = release₂.ziellabel → f release₁ = f release₂) →
      f (offenlegungRelease h art zl auth nonce stand') = f release :=
    fun f hf => hf _ _ (by simp [offenlegungRelease, hausg]) (by simp [offenlegungRelease, hzl])
  have hzb' : ziellabelBlockers registry snapshot
      (offenlegungRelease h art zl auth nonce stand') = [] := by
    rw [hfresh (ziellabelBlockers registry snapshot)
        (fun release₁ release₂ ha hz => by simp [ziellabelBlockers, ha, hz]),
      hzb]
  have hzr' : ziellabelRecipientBlockers registry snapshot
      (offenlegungRelease h art zl auth nonce stand') = [] := by
    rw [hfresh (ziellabelRecipientBlockers registry snapshot)
      (fun release₁ release₂ _ hz => by simp [ziellabelRecipientBlockers, hz]), hzr]
  have hchecks : releaseChecks registry (offenlegungRelease h art zl auth nonce stand')
      stand' c = [] :=
    releaseChecks_nil.2 ⟨hh, Int.le_refl _, Int.le_refl _, hn, rfl, ha⟩
  have hbef : befugnisBlockers registry snapshot
      (offenlegungRelease h art zl auth nonce stand') = [] := by
    unfold befugnisBlockers
    rw [List.filterMap_eq_nil_iff]
    intro b hx
    simp [offenlegungRelease, hb b hx]
  have hblock : releaseBlockers registry snapshot intent.operation
      (offenlegungRelease h art zl auth nonce stand') stand' c =
      [] := by
    simp only [releaseBlockers, offenlegungRelease, beq_self_eq_true, ite_true,
      offenlegungBlockers]
    simp only [offenlegungRelease] at hchecks hzb' hbef hzr'
    simp [hw, hpres, hchecks, hobs, hzb', hbef, hzr']
  have henv' : registry.environment? snapshot.environment ≠ none := by
    simpa [Option.isSome_iff_ne_none] using henv
  have hdig' : (snapshot.facts.lookup "output_content_digest").isNone = false := by simpa using hdig
  unfold deriveWithRelease
  rw [hblock]
  simp [henv', hdig', hcls, offenlegungRelease, hstore, (by decide : "store" ∈ outputOperations)]

/-- A Befugnis names an observer, once `Registry.compile/1` has checked the
authorities. -/
theorem befugnis_known {registry : Registry} (hak : registry.AuthoritiesKnown) {b a art : String}
    (h : befugnis registry b a art = true) : a ∈ registry.observers := by
  unfold befugnis at h
  split at h
  · cases h
  · next bd hbd =>
    obtain ⟨⟨a', r, o⟩, hx, hxa⟩ := List.any_eq_true.1 h
    simp only [Bool.and_eq_true, beq_iff_eq] at hxa
    obtain ⟨⟨rfl, _⟩, _⟩ := hxa
    exact hak b bd hbd _ hx

/-- Someone can take the offer up. The catalog offers an Offenlegungsfreigabe
only if the denied release lacked no Befugnis (`lockerungsbefugnis_fehlt` is
beyond it), so its authority serves; with nothing to relax, any observer. -/
theorem release_catalog_offenlegung_grantable {registry : Registry} {snapshot : Snapshot}
    {intent : Intent}
    {release : Release} {stand stand' : Stand} {bs : List Blocker} {c h art nonce : String}
    {zl : List String}
    (hd : deriveWithRelease registry snapshot intent release stand c = .decision (.deny bs))
    (hm : Go.offenlegung h art zl ∈
      (catalogGos registry (releaseCatalogCtx registry snapshot intent.operation release c)
        (codesOf bs)).flatten)
    (hn : stand'.consumed.lookup nonce = none) (hak : registry.AuthoritiesKnown)
    (hobs : registry.observers ≠ []) :
    ∃ auth, deriveWithRelease registry snapshot intent
      (offenlegungRelease h art zl auth nonce stand') stand' c =
      .decision
        (.permit (proposalOf (offenlegungRelease h art zl auth nonce stand') stand' c)) := by
  obtain ⟨_, _, _, _, _, hbs⟩ := release_decision hd
  obtain ⟨hkind, hany, _, hart, _⟩ := release_catalog_offenlegung_mem rfl hm
  simp only [releaseCatalogCtx, Option.some.injEq] at hkind hart
  have hbs' : bs = offenlegungBlockers registry snapshot release stand c := by
    rw [hbs bs rfl]
    simp [releaseBlockers, hkind]
  have hbef : ∀ b ∈ lockerungsbeduerftig registry (checkedLabel "store" snapshot)
      (actualRecipients registry snapshot),
      befugnis registry b release.authority art = true := by
    intro b hb
    cases hf : befugnis registry b release.authority art
    · have hmem : ({ code := "lockerungsbefugnis_fehlt", binding := some b } : Blocker) ∈ bs := by
        rw [hbs']
        simp only [offenlegungBlockers, List.mem_append]
        refine Or.inl (Or.inr ?_)
        simp only [befugnisBlockers, List.mem_filterMap]
        exact ⟨b, hb, by simp [← hart, hf]⟩
      have := hany _ (List.mem_map_of_mem hmem)
      simp [offenlegungBeyond, offenlegungUnbridgeableCodes] at this
    · rfl
  cases hl : lockerungsbeduerftig registry (checkedLabel "store" snapshot)
      (actualRecipients registry snapshot) with
  | nil =>
    obtain ⟨o, ho⟩ := List.exists_mem_of_ne_nil _ hobs
    exact ⟨o, release_catalog_offenlegung_effective hd hm hn ho (by simp [hl])⟩
  | cons b _ =>
    have hb := hbef b (by simp [hl])
    exact ⟨release.authority,
           release_catalog_offenlegung_effective hd hm hn (befugnis_known hak hb) hbef⟩

/-- `release_catalog_aktion_effective` for the whole catalog of a denied release. -/
theorem release_remedies_aktion_effective {registry : Registry} {snapshot : Snapshot}
    {intent : Intent}
    {release : Release} {stand stand' : Stand} {bs : List Blocker} {c h nonce auth : String}
    (hd : deriveWithRelease registry snapshot intent release stand c = .decision (.deny bs))
    (hm : Transition.go (.aktion h) ∈
      (catalog registry (releaseCatalogCtx registry snapshot intent.operation release c)
        (bs.map Blocker.finding)).flatten)
    (hn : stand'.consumed.lookup nonce = none) (ha : auth ∈ registry.observers) :
    deriveWithRelease registry snapshot intent (aktionRelease h auth nonce stand') stand' c =
      .decision (.permit (proposalOf (aktionRelease h auth nonce stand') stand' c)) :=
  release_catalog_aktion_effective hd (deny_go_mem hm) hn ha

/-- `release_catalog_offenlegung_effective` for the whole catalog of a denied release. -/
theorem release_remedies_offenlegung_effective {registry : Registry} {snapshot : Snapshot}
    {intent : Intent}
    {release : Release} {stand stand' : Stand} {bs : List Blocker} {c h art nonce auth : String}
    {zl : List String}
    (hd : deriveWithRelease registry snapshot intent release stand c = .decision (.deny bs))
    (hm : Transition.go (.offenlegung h art zl) ∈
      (catalog registry (releaseCatalogCtx registry snapshot intent.operation release c)
        (bs.map Blocker.finding)).flatten)
    (hn : stand'.consumed.lookup nonce = none) (ha : auth ∈ registry.observers)
    (hb : ∀ b ∈ lockerungsbeduerftig registry (checkedLabel "store" snapshot)
      (actualRecipients registry snapshot),
      befugnis registry b auth art = true) :
    deriveWithRelease registry snapshot intent
      (offenlegungRelease h art zl auth nonce stand') stand' c =
      .decision (.permit (proposalOf (offenlegungRelease h art zl auth nonce stand') stand' c)) :=
  release_catalog_offenlegung_effective hd (deny_go_mem hm) hn ha hb

end KomkiSpec
