import KomkiSpec.Release

/-!
# The validated domain, checked at runtime

The theorems assume what `Registry.compile/1` and `Context` enforce
(`Registry.WellFormed`, `Registry.AuthoritiesKnown`, `Snapshot.WellFormed`).
The bridge checks them on every case of the differential test, so an input
Elixir lets through outside that domain turns the test red instead of
slipping past the theorems. The executable `komki-spec` imports this file,
so it stays free of Mathlib.
-/

namespace KomkiSpec

/-- What `Context.validate_snapshot/2` guarantees and the theorems about
`derive` use. -/
structure Snapshot.WellFormed (snapshot : Snapshot) : Prop where
  classification : snapshot.classification = "classified" ∨ snapshot.classification = "quarantine"
  baseFactsBoolean : ∀ n ∈ admitBaseFacts, ∀ v, snapshot.fact? n = some v → ∃ b, v = .bool b
  /-- B_W and λ(x) are sorted and unique (§ 2.2). -/
  bindingsSorted : sortStrings snapshot.workspaceBindings = snapshot.workspaceBindings
  bindingsUnique : sortDedup snapshot.workspaceBindings = snapshot.workspaceBindings
  labelsSorted : sortStrings snapshot.objectLabels = snapshot.objectLabels
  labelsUnique : sortDedup snapshot.objectLabels = snapshot.objectLabels

/-- `Registry.WellFormed` and `Registry.AuthoritiesKnown`, as a check. -/
def Registry.wellFormed (registry : Registry) : Bool :=
  registry.bindings.all fun (_, bd) =>
    bd.readers.all registry.observers.contains && bd.befugnisse.all fun x =>
        registry.observers.contains x.1

/-- `Snapshot.WellFormed`, as a check. -/
def Snapshot.wellFormed (snapshot : Snapshot) : Bool :=
  (snapshot.classification == "classified" || snapshot.classification == "quarantine") &&
  admitBaseFacts.all (fun n => match snapshot.fact? n with
    | none | some (.bool _) => true
    | _ => false) &&
  sortStrings snapshot.workspaceBindings == snapshot.workspaceBindings &&
  sortDedup snapshot.workspaceBindings == snapshot.workspaceBindings &&
  sortStrings snapshot.objectLabels == snapshot.objectLabels &&
  sortDedup snapshot.objectLabels == snapshot.objectLabels

theorem mem_of_lookup {β : Type} {l : List (String × β)} {a : String} {b : β}
    (h : l.lookup a = some b) : (a, b) ∈ l := by
  induction l with
  | nil => simp [List.lookup] at h
  | cons p ps ih =>
    obtain ⟨k, v⟩ := p
    simp only [List.lookup] at h
    split at h
    · next hk =>
      cases h
      rw [beq_iff_eq] at hk
      subst hk
      exact List.mem_cons_self
    · exact List.mem_cons_of_mem _ (ih h)

theorem Registry.wellFormed_sound {registry : Registry}
    (h : registry.wellFormed = true) : registry.WellFormed := by
  intro b o ho
  unfold Registry.readersOf Registry.binding? at ho
  split at ho
  · next bd hbd =>
    have hmem : (b, bd) ∈ registry.bindings := mem_of_lookup hbd
    have := List.all_eq_true.1 h _ hmem
    simp only [Bool.and_eq_true] at this
    exact List.contains_iff_mem.1 (List.all_eq_true.1 this.1 o ho)
  · cases ho

/-- The check also establishes `Registry.AuthoritiesKnown`. -/
theorem Registry.wellFormed_authorities {registry : Registry} (h : registry.wellFormed = true) :
    registry.AuthoritiesKnown := by
  intro b bd hbd x hx
  unfold Registry.binding? at hbd
  have := List.all_eq_true.1 h _ (mem_of_lookup hbd)
  simp only [Bool.and_eq_true] at this
  exact List.contains_iff_mem.1 (List.all_eq_true.1 this.2 x hx)

theorem Snapshot.wellFormed_sound {snapshot : Snapshot}
    (h : snapshot.wellFormed = true) : snapshot.WellFormed := by
  simp only [Snapshot.wellFormed, Bool.and_eq_true, Bool.or_eq_true, beq_iff_eq,
    List.all_eq_true] at h
  obtain ⟨⟨⟨⟨⟨hc, hf⟩, hbs⟩, hbu⟩, hls⟩, hlu⟩ := h
  refine ⟨hc, fun n hn v hv => ?_, hbs, hbu, hls, hlu⟩
  have := hf n hn
  rw [hv] at this
  cases v <;> simp_all

end KomkiSpec
