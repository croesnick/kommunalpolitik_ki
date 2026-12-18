import KomkiSpec.Soundness

/-!
# A.3 along a path of rooms, at the engine

`Calculus.lean` proves A.3 for paths of the calculus (`preservation`,
`no_forbidden_recipient`); `handover_within_admitted` ties one room to
verified trees. Here every hop of a path is verified trees: x is admitted into
a room, and an output leaves the same room, by `emit` or by `store` or
`transfer`. Each accepted tree is a regular step (`verify_step`), so a hop is
two steps of the calculus (`Hop.path`), a path of hops is a path of the
calculus (`EnginePath.path`), and A.3 at the engine is A.3 of the calculus on
that path. What links the hops is the mediator's duty, stated as the
hypotheses of a hop: the admitting snapshot names λ(x), B_W stays fixed in the
room (RFC 4.1), and an emitted object carries the label its tree assigns
(R.5.5).

Only the normal branch with a proof tree is covered. A release decides
without a tree and still bridges `recipient_not_allowed` for `emit` and
`transfer` (CONTRACT.md § 4.6, #354); control paths through the start of a
room (R.5.3) have no rule in `proofRules`. `handover_within_admitted` is
the one-room case of `enginePath_handover`.
-/

namespace KomkiSpec

open Set

/-- The label an output leaves its room with: the `assigned_label` of an
`emit` tree, the object's labels for `store` and `transfer`. The mediator
writes λ(y) from the decision's `assigned_label`, which on a permit is the
checked label B_W; `emit_assignment` shows every `label_assignment` premise
of a valid tree assigns that same set. -/
def ExitLabel (snapshot : Snapshot) (proof : Proof) (ly : List String) : Prop :=
  if proof.rule = "emit" then
    ∃ p ∈ proof.premises, p.name = "label_assignment" ∧ ∃ xs,
      p.get? "assigned_label" = some (.arr xs) ∧ strings? xs = some ly
  else snapshot.objectLabels = ly

/-- x (labels `lx`) admitted into a room with bindings `bw` by a verified tree. -/
def Admits (registry : Registry) (bw lx : List String) : Prop :=
  ∃ snapshot intent proof, verify registry snapshot intent proof = .valid ∧ proof.rule = "admit" ∧
      snapshot.objectLabels = lx ∧
    snapshot.workspaceBindings = bw

/-- An output (labels `ly`) leaving a room with bindings `bw` by a verified tree. -/
def Exits (registry : Registry) (bw ly : List String) : Prop :=
  ∃ snapshot intent proof, verify registry snapshot intent proof = .valid ∧
    (proof.rule = "emit" ∨ handoverOperations.contains proof.rule = true) ∧
    snapshot.workspaceBindings = bw ∧ ExitLabel snapshot proof ly

/-- One hop: in through `admit`, out of the same room. -/
def Hop (registry : Registry) (lx ly : List String) : Prop :=
  ∃ bw, Admits registry bw lx ∧ Exits registry bw ly

/-- A path of hops through rooms, the reflexive-transitive closure of `Hop`;
no Lockerung step exists. -/
abbrev EnginePath (registry : Registry) : List String → List String → Prop :=
  Relation.ReflTransGen (Hop registry)

variable {registry : Registry}

/-- Every `label_assignment` premise of a valid `emit` tree assigns B_W, not
only the one `verify_emit_assigns` names: each premise fits its slot, so its
kind is `computed`, and each premise holds. -/
theorem emit_assignment {snapshot : Snapshot} {intent : Intent} {proof : Proof}
    (h : verify registry snapshot intent proof = .valid) (he : proof.rule = "emit") {p : Premise}
    (hp : p ∈ proof.premises)
    (hn : p.name = "label_assignment") :
    ∃ xs ls, p.get? "assigned_label" = some (.arr xs) ∧ strings? xs = some ls ∧
      {l | l ∈ ls} = snapshot.wBindings := by
  obtain ⟨-, -, -, hreq, hall, -⟩ := verify_eq_valid.1 h
  have hk : p.kind = "computed" := by
    have := kind_of_fitsSlot ((requiredSetOk_iff.1 hreq).2.2 p hp)
    rw [hn] at this
    exact (Option.some.inj this).symm
  exact assigned_of_labelAssignmentOk
    (by simpa [premiseOk, hk, hn, he] using List.all_eq_true.1 hall p hp)

/-- The label an output leaves its room with is the label its step leads to
(`Snapshot.labelAfter`): B_W for `emit`, λ(y) for `store` and `transfer`. -/
theorem exitLabel_eq {snapshot : Snapshot} {intent : Intent} {proof : Proof} {ly : List String}
    (h : verify registry snapshot intent proof = .valid)
    (hr : proof.rule = "emit" ∨ handoverOperations.contains proof.rule = true)
    (hl : ExitLabel snapshot proof ly) : {l | l ∈ ly} = snapshot.labelAfter intent.operation := by
  rw [← (verify_rule h).1]
  unfold ExitLabel at hl
  by_cases he : proof.rule = "emit"
  · simp only [he, ite_true] at hl
    obtain ⟨p, hp, hn, xs, hxs, hly⟩ := hl
    obtain ⟨xs', ls, hxs', hls, heq⟩ := emit_assignment h he hp hn
    rw [hxs] at hxs'
    cases hxs'
    rw [hly] at hls
    cases hls
    rw [he, heq]
    rfl
  · simp only [he, ite_false] at hl
    have hho := List.contains_iff_mem.1 (hr.resolve_left he)
    subst hl
    rcases List.mem_cons.1 hho with ho | ho
    · rw [ho]; rfl
    · rw [List.mem_singleton.1 ho]; rfl

/-- An output starts from B_W (`Snapshot.labelBefore`). -/
theorem labelBefore_output {snapshot : Snapshot} {a : String}
    (hr : a = "emit" ∨ handoverOperations.contains a = true) :
    snapshot.labelBefore a = snapshot.wBindings := by
  rcases hr with rfl | ha
  · rfl
  · rcases List.mem_cons.1 (List.contains_iff_mem.1 ha) with rfl | ha
    · rfl
    · rw [List.mem_singleton.1 ha]; rfl

/-- One hop is two steps of the calculus: the Aufnahme from λ(x) to B_W
(R.5.4), then the output from B_W to the label it leaves with (R.5.5,
R.5.6). -/
theorem Hop.path (wf : registry.WellFormed) {lx ly : List String} (h : Hop registry lx ly) :
    Path registry.rules {l | l ∈ lx} {l | l ∈ ly} := by
  obtain ⟨bw, ⟨snapshot, intent, proof, hv, hr, hx, hb⟩,
          ⟨snapshot', intent', proof', hv', hr', hb', hl⟩⟩ := h
  have hin := verify_step wf hv
  rw [← (verify_rule hv).1, hr] at hin
  have hout := verify_step wf hv'
  rw [← exitLabel_eq hv' hr' hl, labelBefore_output ((verify_rule hv').1 ▸ hr')] at hout
  subst hx hb
  rw [Snapshot.wBindings, hb'] at hout
  exact .tail (.single hin) hout

/-- A path of hops is a path of the calculus. -/
theorem EnginePath.path (wf : registry.WellFormed) {lx ly : List String}
    (p : EnginePath registry lx ly) :
    Path registry.rules {l | l ∈ lx} {l | l ∈ ly} := by
  induction p with
  | refl => exact .refl
  | tail _ h ih => exact ih.trans (h.path wf)

/-- A.3 at the engine: along every path of verified hops, λ(x) ⊆ λ(y). -/
theorem enginePath_preservation (wf : registry.WellFormed) {lx ly : List String}
    (p : EnginePath registry lx ly) : {l | l ∈ lx} ⊆ {l | l ∈ ly} :=
  preservation (p.path wf)

/-- A.3, corollary at the engine: a verified `store` or `transfer` of an
object at the end of a path reaches only observers in R_Γ(λ(x)). -/
theorem enginePath_handover (wf : registry.WellFormed) {lx ly : List String}
    (p : EnginePath registry lx ly) {snapshot : Snapshot} {intent : Intent} {proof : Proof}
    (h : verify registry snapshot intent proof = .valid)
    (hr : handoverOperations.contains proof.rule = true)
    (hy : snapshot.objectLabels = ly) {env : List String}
    (henv : registry.environment? snapshot.environment = some env)
    {o : String} (ho : o ∈ env) : o ∈ recipients registry.rules {l | l ∈ lx} := by
  have hop : intent.operation ∈ handoverOperations :=
    (verify_rule h).1 ▸ List.contains_iff_mem.1 hr
  have hhand := handoverDerivable_iff_mayHandover.1 (verify_handoverDerivable wf hop h)
  subst hy
  by_contra hno
  exact no_forbidden_recipient registry.rules (outputSituation registry snapshot intent.operation)
      hno (p.path wf)
    ⟨env, henv, ho⟩ hhand.permitted

/-- Hence no verified `store` or `transfer` of anything that depends on x
reaches an observer outside R_Γ(λ(x)) without a Lockerung. -/
theorem enginePath_no_forbidden (wf : registry.WellFormed) {lx ly : List String}
    (p : EnginePath registry lx ly) {snapshot : Snapshot} {intent : Intent} {proof : Proof}
    (hr : handoverOperations.contains proof.rule = true) (hy : snapshot.objectLabels = ly)
    {env : List String} (henv : registry.environment? snapshot.environment = some env) {o : String}
    (ho : o ∈ env)
    (hno : o ∉ recipients registry.rules {l | l ∈ lx}) : verify registry snapshot intent
      proof ≠ .valid :=
  fun h => hno (enginePath_handover wf p h hr hy henv ho)

end KomkiSpec
