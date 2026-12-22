import KomkiSpec.ReleaseSound

/-!
# The catalog promises nothing the release branch refuses

`catalog_aktion_effective` and `catalog_offenlegung_effective`: when a
denial's catalog offers a GO for the exact call (§ 2.8), a release built
from that offer, with a fresh nonce, a window around the stand's time and a
fitting authority, is permitted by the release branch (§ 4.6, § 4.9). The
counterexample #631 broke exactly this statement for the
Offenlegungsfreigabe.
-/

namespace KomkiSpec

/-! ## Which code a premise's blocker carries -/

def codesOf (bs : List Blocker) : List String := bs.map (·.code)

theorem code_mem {fs : List Findings} {f : Findings} (hf : f ∈ fs) {b : Blocker}
    (hb : b ∈ f.blockers) : b.code ∈ codesOf (blockersOf fs) := by
  simp only [codesOf, blockersOf, List.mem_map, List.mem_flatten]
  exact ⟨b, ⟨f.blockers, ⟨f, hf, rfl⟩, hb⟩, rfl⟩

theorem workspace_code {snapshot : Snapshot} (h : (workspaceFindings snapshot).blockers ≠ []) :
    ∃ b ∈ (workspaceFindings snapshot).blockers, b.code = "workspace_invalid" := by
  unfold workspaceFindings at h ⊢
  cases hv : snapshot.workspaceValid <;> simp_all [blocking, holds]

theorem preservation_code {snapshot : Snapshot} {checked : List String}
    (h : (labelPreservationFindings snapshot checked).blockers ≠ []) :
    ∃ b ∈ (labelPreservationFindings snapshot checked).blockers,
      b.code = "label_not_preserved" := by
  unfold labelPreservationFindings at h ⊢
  split <;> simp_all [blocking, holds]

theorem recipient_code {registry : Registry} {rho checked : List String}
    (h : (recipientFindings registry rho checked).blockers ≠ []) :
    ∃ b ∈ (recipientFindings registry rho checked).blockers, b.code = "recipient_not_allowed" := by
  have : (recipientFindings registry rho checked).blockers = [] ∨
      ∃ b ∈ (recipientFindings registry rho checked).blockers,
          b.code = "recipient_not_allowed" := by
    unfold recipientFindings
    dsimp only
    split
    · exact Or.inl rfl
    · exact Or.inr ⟨_, List.mem_singleton_self _, rfl⟩
  exact this.resolve_left h

theorem workspace_mem {registry : Registry} {snapshot : Snapshot} {rule : String}
    (hr : proofRules.contains rule = true) : workspaceFindings snapshot ∈ premiseFindings registry
      snapshot rule := by
  rcases proofRules_cases (List.contains_iff_mem.1 hr) with rfl | rfl | rfl | rfl <;> simp [premiseFindings]

theorem recipient_mem {registry : Registry} {snapshot : Snapshot} {rule : String}
    (hr : proofRules.contains rule = true) :
    recipientFindings registry (actualRecipients registry snapshot) (checkedLabel rule snapshot) ∈
      premiseFindings registry snapshot rule := by
  rcases proofRules_cases (List.contains_iff_mem.1 hr) with rfl | rfl | rfl | rfl <;> simp [premiseFindings]

theorem preservation_mem {registry : Registry} {snapshot : Snapshot} {rule : String}
    (hh : handoverOperations.contains rule = true) :
    labelPreservationFindings snapshot (checkedLabel rule snapshot) ∈ premiseFindings registry
      snapshot rule := by
  have : rule = "transfer" ∨ rule = "store" := by simpa [handoverOperations] using hh
  rcases this with rfl | rfl <;> simp [premiseFindings]

/-- A blocker of a premise in the list puts its code among the denial's codes. -/
theorem code_of {fs : List Findings} {f : Findings} (hf : f ∈ fs) {code : String}
    (h : ∃ b ∈ f.blockers, b.code = code) : code ∈ codesOf (blockersOf fs) := by
  obtain ⟨b, hb, rfl⟩ := h
  exact code_mem hf hb

/-! ## What an offer tells -/

theorem catalog_aktion_mem {registry : Registry} {c : CatalogCtx} {codes : List String} {h : String}
    (hrule : c.rule ≠ "release") (hm : Go.aktion h ∈ (catalogGos registry c codes).flatten) :
    (∀ code ∈ codes, unbridgeableFor c.rule code = false) ∧ observersUnproven c = false ∧
    c.callHash = some h ∧ outputOperations.contains c.rule = true := by
  simp only [catalogGos, List.mem_flatten, List.mem_map] at hm
  obtain ⟨l, ⟨code, hcode, rfl⟩, hm⟩ := hm
  rw [List.mem_append] at hm
  rcases hm with hm | hm
  · rw [List.mem_filter] at hm
    obtain ⟨hreg, hkeep⟩ := hm
    simp only [Bool.not_eq_true', Bool.or_eq_false_iff, List.any_eq_false] at hkeep
    obtain ⟨⟨hany, hobs⟩, _⟩ := hkeep
    have hrel : (c.rule == "release") = false := by simpa using hrule
    unfold regularGos at hreg
    simp only [hrel, Bool.false_eq_true, ite_false] at hreg
    split at hreg
    · simp at hreg
    · split at hreg
      · next hout =>
        split at hreg
        · next h' hcall =>
          simp only [List.mem_singleton, Go.aktion.injEq] at hreg
          subst hreg
          simp only [Bool.and_eq_true] at hout
          exact ⟨fun k hk => by simpa using hany k hk, hobs, hcall, hout.1⟩
        · simp at hreg
      · simp at hreg
  · split at hm <;> simp_all

theorem decideRule_deny {registry : Registry} {snapshot : Snapshot} {intent : Intent}
    {bs : List Blocker}
    (h : decideRule registry snapshot intent = .deny bs) : bs = blockersOf
      (premiseFindings registry snapshot intent.operation) := by
  unfold decideRule at h
  dsimp only at h
  split at h
  · cases h; rfl
  · split at h <;> cases h

/-- The release a person grants for an Aktionsfreigabe offer. -/
def aktionRelease (callHash authority nonce : String) (stand : Stand) : Release :=
  { releaseId := "go", kind := "aktionsfreigabe", callHash, scope := stand.scope, authority,
    validFrom := stand.asOf, validUntil := stand.asOf, nonce }

/-- No empty promise (§ 2.8): an Aktionsfreigabe the catalog offers on a
denial of the normal branch is permitted by the release branch, at any
stand, with a fresh nonce and any observer as the granting authority. -/
theorem catalog_aktion_effective {registry : Registry} {snapshot : Snapshot} {intent : Intent}
    {bs : List Blocker}
    {c h : String} {stand : Stand} {nonce auth : String}
    (hd : derive registry snapshot intent = .decision (.deny bs))
    (hm : Go.aktion h
      ∈ (catalogGos registry (normalCatalogCtx registry snapshot intent.operation c)
        (codesOf bs)).flatten)
    (hn : stand.consumed.lookup nonce = none) (ha : auth ∈ registry.observers) :
    deriveWithRelease registry snapshot intent (aktionRelease h auth nonce stand) stand c =
      .decision (.permit (proposalOf (aktionRelease h auth nonce stand) stand c)) := by
  obtain ⟨hr, henv, hout, hdr⟩ := derive_decision hd
  have hbs := decideRule_deny hdr
  have hrel : (normalCatalogCtx registry snapshot intent.operation c).rule ≠ "release" := by
    intro he
    simp only [normalCatalogCtx] at he
    rw [he] at hr
    exact absurd hr (by decide)
  obtain ⟨hany, hobs, hcall, houtop⟩ := catalog_aktion_mem hrel hm
  simp only [normalCatalogCtx] at hany hobs hcall houtop
  have hh : h = c := by rw [houtop] at hcall; simp at hcall; exact hcall.symm
  obtain ⟨hdig, hcls⟩ := hout (List.contains_iff_mem.1 houtop)
  have hblocked : ∀ f ∈ premiseFindings registry snapshot intent.operation, ∀ code,
      (∃ b ∈ f.blockers, b.code = code) → unbridgeableFor intent.operation code = false :=
    fun f hf code hc => hany code (hbs ▸ code_of hf hc)
  have hw : (workspaceFindings snapshot).blockers = [] := by
    apply Classical.byContradiction; intro hne
    have := hblocked _ (workspace_mem hr) _ (workspace_code hne)
    simp [unbridgeableFor, unbridgeableCodes] at this
  have hobs' : envObserverBlockers snapshot intent.operation = [] := by
    unfold envObserverBlockers
    unfold observersUnproven at hobs
    split
    · next hc =>
      simp only [Bool.and_eq_true, bne_iff_ne, ne_eq] at hc
      have hs : intent.operation = "store" := by simpa [unbridgeableOps] using hc.1
      simp [hs, hc.2] at hobs
    · rfl
  have hpres : (if handoverOperations.contains intent.operation then
      (labelPreservationFindings snapshot (checkedLabel intent.operation snapshot)).blockers
          else []) = [] := by
    split
    · next hho =>
      apply Classical.byContradiction; intro hne
      have := hblocked _ (preservation_mem hho) _ (preservation_code hne)
      simp [unbridgeableFor, unbridgeableCodes] at this
    · rfl
  have hrec : (if unbridgeableOps.contains intent.operation then
      (recipientFindings registry (actualRecipients registry snapshot)
          (checkedLabel intent.operation snapshot)).blockers
      else []) = [] := by
    split
    · next hst =>
      apply Classical.byContradiction; intro hne
      have := hblocked _ (recipient_mem hr) _ (recipient_code hne)
      simp [unbridgeableFor] at this
      exact this.2 (List.contains_iff_mem.1 hst)
    · rfl
  have hchecks : releaseChecks registry (aktionRelease h auth nonce stand) stand c = [] :=
    releaseChecks_nil.2 ⟨hh, Int.le_refl _, Int.le_refl _, hn, rfl, ha⟩
  have hblock : releaseBlockers registry snapshot intent.operation
      (aktionRelease h auth nonce stand) stand c = [] := by
    simp only [releaseBlockers, aktionRelease, aktionBlockers]
    simp only [aktionRelease] at hchecks
    have hpres' : intent.operation ∈ handoverOperations →
        (labelPreservationFindings snapshot
            (checkedLabel intent.operation snapshot)).blockers = [] := by
      simpa using hpres
    have hrec' : intent.operation ∈ unbridgeableOps →
        (recipientFindings registry (actualRecipients registry snapshot)
            (checkedLabel intent.operation snapshot)).blockers = [] := by
      simpa using hrec
    simp only [(by decide : ("aktionsfreigabe" == "offenlegungsfreigabe") = false),
      Bool.false_eq_true, ite_false, hw, hobs', hchecks, List.nil_append, List.append_nil,
      List.append_eq_nil_iff]
    exact ⟨by split <;> simp_all, by split <;> simp_all⟩
  have henv' : registry.environment? snapshot.environment ≠ none := by
    simpa [Option.isSome_iff_ne_none] using henv
  have hmem : intent.operation ∈ outputOperations := List.contains_iff_mem.1 houtop
  have hdig' : (snapshot.facts.lookup "output_content_digest").isNone = false := by
    simpa [Snapshot.fact?] using hdig
  unfold deriveWithRelease
  rw [hblock]
  simp [henv', hmem, hdig', hcls, aktionRelease]

theorem befugteFor_mem {registry : Registry} {art b a : String}
    (h : a ∈ befugteFor registry art b) :
    befugnis registry b a art = true := by
  unfold befugteFor at h
  unfold befugnis
  split at h
  · simp at h
  · next bd _ =>
    simp only [List.mem_filterMap, Prod.exists] at h
    obtain ⟨a', r, o, hm, hc⟩ := h
    by_cases hro : r = "readers" ∧ o = art
    · have : a' = a := by simpa [hro.1, hro.2] using hc
      subst this
      exact List.any_eq_true.2 ⟨(a', r, o), hm, by simp [hro.1, hro.2]⟩
    · exfalso
      have : ¬((r == "readers" && o == art) = true) := by simpa using hro
      simp [this] at hc

theorem befugteFor_known {registry : Registry} (hak : registry.AuthoritiesKnown) {art b a : String}
    (h : a ∈ befugteFor registry art b) : a ∈ registry.observers := by
  unfold befugteFor at h
  split at h
  · simp at h
  · next bd hbd =>
    simp only [List.mem_filterMap, Prod.exists] at h
    obtain ⟨a', r, o, hm, hc⟩ := h
    have ha' : a' = a := by
      by_cases hro : (r == "readers" && o == art) = true
      · simpa [hro] using hc
      · simp [hro] at hc
    subst ha'
    exact hak b bd hbd (a', r, o) hm

/-- An authority among the lockerungsbefugte is an observer. -/
theorem lockerungsbefugte_known {registry : Registry} (hak : registry.AuthoritiesKnown)
    {checked rho : List String} {art a : String}
    (h : a ∈ lockerungsbefugte registry checked rho art) :
    a ∈ registry.observers := by
  unfold lockerungsbefugte at h
  split at h
  · simp at h
  · simp only [sortDedup, List.mem_eraseDups, mem_sortStrings, List.mem_filter] at h
    exact befugteFor_known hak h.1

/-- An authority among the lockerungsbefugte holds the Befugnis on every
lockerungsbedürftige binding. -/
theorem mem_lockerungsbefugte {registry : Registry} {checked rho : List String} {art a : String}
    (h : a ∈ lockerungsbefugte registry checked rho art) :
    ∀ b ∈ lockerungsbeduerftig registry checked rho, befugnis registry b a art = true := by
  unfold lockerungsbefugte at h
  split at h
  · simp at h
  · next b bs hlb =>
    rw [hlb]
    simp only [sortDedup, List.mem_eraseDups, mem_sortStrings, List.mem_filter, List.all_eq_true,
      List.contains_iff_mem] at h
    obtain ⟨ha, hall⟩ := h
    intro x hx
    rcases List.mem_cons.1 hx with rfl | hx
    · exact befugteFor_mem ha
    · exact befugteFor_mem (hall x hx)

theorem catalog_offenlegung_mem {registry : Registry} {c : CatalogCtx} {codes : List String}
    {h art : String} {zl : List String} (hrule : c.rule ≠ "release")
    (hm : Go.offenlegung h art zl ∈ (catalogGos registry c codes).flatten) :
    c.rule = "store" ∧ offenlegungOfferable registry c = true ∧
    (∀ code ∈ codes, unbridgeableCodes.contains code = false) ∧ observersUnproven c = false ∧
    h = c.callHash.getD "" ∧ art = c.ausgabeart.getD "" ∧ zl = c.ziellabel := by
  simp only [catalogGos, List.mem_flatten, List.mem_map] at hm
  obtain ⟨l, ⟨code, _, rfl⟩, hm⟩ := hm
  rw [List.mem_append] at hm
  have hrel : (c.rule == "release") = false := by simpa using hrule
  rcases hm with hm | hm
  · rw [List.mem_filter] at hm
    have hreg := hm.1
    unfold regularGos at hreg
    simp only [hrel, Bool.false_eq_true, ite_false] at hreg
    split at hreg
    · simp at hreg
    · split at hreg
      · split at hreg <;> simp at hreg
      · simp at hreg
  · split at hm
    · next hinst =>
      simp only [List.mem_singleton, Go.offenlegung.injEq] at hm
      obtain ⟨rfl, rfl, rfl⟩ := hm
      simp only [Bool.and_eq_true, beq_iff_eq, bne_iff_ne, ne_eq, Bool.not_eq_true',
        Bool.or_eq_false_iff, List.any_eq_false] at hinst
      obtain ⟨⟨⟨⟨hstore, _⟩, _⟩, hoff⟩, ⟨hcodes, _⟩, hobs⟩ := hinst.1
      refine ⟨hstore, hoff, fun k hk => ?_, hobs, rfl, rfl, rfl⟩
      have := hcodes k hk
      simp only [Bool.or_eq_true, not_or] at this
      simpa using this.1
    · simp at hm

/-- The release a person grants for an Offenlegungsfreigabe offer. -/
def offenlegungRelease (callHash art : String) (ziellabel : List String)
    (authority nonce : String) (stand : Stand) : Release :=
  { releaseId := "go", kind := "offenlegungsfreigabe", callHash, scope := stand.scope, authority,
    validFrom := stand.asOf, validUntil := stand.asOf, nonce, ausgabeart := some art, ziellabel }

/-- No empty promise for the Offenlegungsfreigabe (§ 2.8, § 4.9, #631): an
offer on a store denial of the normal branch is permitted, with a fresh
nonce and an authority holding every needed Befugnis. -/
theorem catalog_offenlegung_effective {registry : Registry} {snapshot : Snapshot} {intent : Intent}
    {bs : List Blocker} {c h art : String} {zl : List String} {stand : Stand} {nonce auth : String}
    (hd : derive registry snapshot intent = .decision (.deny bs))
    (hm : Go.offenlegung h art zl ∈
      (catalogGos registry (normalCatalogCtx registry snapshot intent.operation c)
        (codesOf bs)).flatten)
    (hn : stand.consumed.lookup nonce = none) (hak : registry.AuthoritiesKnown)
    (hb : auth ∈ lockerungsbefugte registry (checkedLabel intent.operation snapshot)
      (actualRecipients registry snapshot) art) :
    deriveWithRelease registry snapshot intent
      (offenlegungRelease h art zl auth nonce stand) stand c =
      .decision (.permit (proposalOf (offenlegungRelease h art zl auth nonce stand) stand c)) := by
  obtain ⟨hr, henv, hout, hdr⟩ := derive_decision hd
  have hbs := decideRule_deny hdr
  have hrel : (normalCatalogCtx registry snapshot intent.operation c).rule ≠ "release" := by
    intro he
    simp only [normalCatalogCtx] at he
    rw [he] at hr
    exact absurd hr (by decide)
  obtain ⟨hstore, hoff, hcodes, hobs, hh, hart, hzl⟩ := catalog_offenlegung_mem hrel hm
  simp only [normalCatalogCtx] at hstore hoff hobs hh hart hzl hb
  obtain ⟨hdig, hcls⟩ := hout (by rw [hstore]; decide)
  have ha : auth ∈ registry.observers := lockerungsbefugte_known hak hb
  have hop : outputOperations.contains intent.operation = true := by rw [hstore]; decide
  rw [hop] at hh
  simp only [ite_true, Option.getD_some] at hh
  cases hza : zielAusgabeart snapshot.environment with
  | none => simp [offenlegungOfferable, hza] at hoff
  | some art0 =>
  simp only [hza, Option.getD_some, Option.bind_some] at hart hzl
  subst hart hh
  simp only [offenlegungOfferable, hza, hop, ite_true, Option.bind_some, Bool.and_eq_true,
    Bool.not_eq_true', List.isEmpty_eq_false_iff] at hoff
  obtain ⟨⟨⟨hne, hreg⟩, hcover⟩, _⟩ := hoff
  have hziel : ausgabeartZiellabel art = some zl := by
    cases hz : ausgabeartZiellabel art with
    | none => simp [hz] at hne
    | some zl' => simp [hz] at hzl; rw [hzl]
  rw [← hzl] at hreg hcover
  have hck : checkedLabel "store" snapshot = checkedLabel intent.operation
      snapshot := by rw [hstore]
  have hblocked : ∀ f ∈ premiseFindings registry snapshot intent.operation, ∀ code,
      (∃ b ∈ f.blockers, b.code = code) → unbridgeableCodes.contains code = false :=
    fun f hf code hc => hcodes code (hbs ▸ code_of hf hc)
  have hw : (workspaceFindings snapshot).blockers = [] := by
    apply Classical.byContradiction; intro hne
    have := hblocked _ (workspace_mem hr) _ (workspace_code hne)
    simp [unbridgeableCodes] at this
  have hpres : (labelPreservationFindings snapshot
      (checkedLabel "store" snapshot)).blockers = [] := by
    apply Classical.byContradiction; intro hne
    have hho : handoverOperations.contains intent.operation = true := by rw [hstore]; decide
    rw [hck] at hne
    have := hblocked _ (preservation_mem hho) _ (preservation_code hne)
    simp [unbridgeableCodes] at this
  have hchecks : releaseChecks registry (offenlegungRelease h art zl auth nonce stand)
      stand h = [] :=
    releaseChecks_nil.2 ⟨rfl, Int.le_refl _, Int.le_refl _, hn, rfl, ha⟩
  have hfs : factState snapshot "environment_observers_complete" = .true := by
    unfold observersUnproven at hobs
    simp only [hstore] at hobs
    cases hf : factState snapshot "environment_observers_complete" <;> simp_all
  have hobs' : envObserverBlockers snapshot "store" = [] := by simp [envObserverBlockers, hfs]
  have hzb : ziellabelBlockers registry snapshot
      (offenlegungRelease h art zl auth nonce stand) = [] := by
    have hany : (zl.any fun b => (registry.binding? b).isNone) = false := by
      simp only [List.any_eq_false, Option.isNone_iff_eq_none]
      intro b hb hnone
      have := List.all_eq_true.1 hreg b hb
      simp [hnone] at this
    simp [ziellabelBlockers, offenlegungRelease, hza, hany, hziel]
  have hbef : befugnisBlockers registry snapshot
      (offenlegungRelease h art zl auth nonce stand) = [] := by
    unfold befugnisBlockers
    rw [List.filterMap_eq_nil_iff]
    intro b hx
    rw [hck] at hx
    simp [offenlegungRelease, mem_lockerungsbefugte hb b hx]
  have hzr : ziellabelRecipientBlockers registry snapshot
      (offenlegungRelease h art zl auth nonce stand) = [] := by
    unfold ziellabelRecipientBlockers
    simp only [offenlegungRelease, hreg, ite_true]
    unfold recipientFindings
    dsimp only
    rw [List.isEmpty_iff.1 hcover]
    rfl
  have henv' : registry.environment? snapshot.environment ≠ none := by
    simpa [Option.isSome_iff_ne_none] using henv
  have hmem : intent.operation ∈ outputOperations := List.contains_iff_mem.1 hop
  have hdig' : (snapshot.facts.lookup "output_content_digest").isNone = false := by
    simpa [Snapshot.fact?] using hdig
  have hblock : releaseBlockers registry snapshot intent.operation
      (offenlegungRelease h art zl auth nonce stand) stand h =
      [] := by
    simp only [releaseBlockers, offenlegungRelease, beq_self_eq_true, ite_true,
      offenlegungBlockers]
    simp only [offenlegungRelease] at hchecks hzb hbef hzr
    simp [hw, hpres, hchecks, hobs', hzb, hbef, hzr]
  unfold deriveWithRelease
  rw [hblock]
  simp [henv', hdig', hcls, offenlegungRelease, hstore, (by decide : "store" ∈ outputOperations)]

end KomkiSpec
