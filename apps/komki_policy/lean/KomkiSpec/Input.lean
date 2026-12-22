import KomkiSpec.Domain
import KomkiSpec.Remedies

/-!
# What the input checks guarantee (CONTRACT.md § 2.1, § 2.2, § 3)

The theorems assume what `Registry.compile/1` and `Context.validate_snapshot/2`
enforce. `Registry.compiledOk` and `Snapshot.validated` state that as
checks: the invariants the theorems use, plus well-typed expressions and
facts, so the evaluator only meets values of the declared type. The
differential test feeds corrupted registries and snapshots to Elixir;
whatever it accepts has to pass these checks.
-/

namespace KomkiSpec

/-- `type_compatible?/2`: a literal of the field's scalar type. -/
def literalFits (ty : String) : JVal → Bool
  | .str _ => ty == "string"
  | .bool _ => ty == "boolean"
  | .int _ => ty == "integer"
  | _ => false

def scalarType (ty : String) : Bool := ty == "string" || ty == "boolean" || ty == "integer"

/-- § 3: every field declared; `eq`/`member` on a scalar field with literals
of its type, `subset` on a `string_set` field, `at_most` on an `integer`
field with a non-negative bound. -/
def Expr.typed (ff : List (String × String)) : Expr → Bool
  | .tt | .ff => true
  | .eq f lit => match ff.lookup f with
    | some ty => literalFits ty lit
    | none => false
  | .member f lits => match ff.lookup f with
    | some ty => scalarType ty && lits.all (literalFits ty)
    | none => false
  | .subset f lits => match ff.lookup f with
    | some ty => ty == "string_set" && lits.all fun | .str _ => true | _ => false
    | none => false
  | .atMost f b => match ff.lookup f with
    | some ty => ty == "integer" && decide (0 ≤ b)
    | none => false
  | .all cs | .any cs => cs.attach.all fun ⟨c, _⟩ => c.typed ff

def subsetOfList (xs ys : List String) : Bool := xs.all ys.contains

/-- What `Registry.compile/1` guarantees and the model uses (§ 2.1). -/
def Registry.compiledOk (registry : Registry) : Bool :=
  registry.wellFormed &&
  registry.factFields.all (fun (_, ty) => scalarType ty || ty == "string_set") &&
  registry.environments.all (fun (_, obs) => !obs.isEmpty && subsetOfList obs registry.observers) &&
  registry.bindings.all (fun (_, bd) => !bd.readers.isEmpty &&
    bd.operations.all fun (_, j) => match Expr.ofJVal j with
      | some e => e.typed registry.factFields
      | none => false) &&
  registry.transformations.all (fun (_, input, output) => !input.isEmpty &&
    subsetOfList input (registry.bindings.map (·.1)) &&
        subsetOfList output (registry.bindings.map (·.1)))

/-- A fact value of its declared type. -/
def valueFits (ty : String) : JVal → Bool
  | .str _ => ty == "string"
  | .bool _ => ty == "boolean"
  | .int _ => ty == "integer"
  | .arr xs => ty == "string_set" && xs.all fun | .str _ => true | _ => false
  | _ => false

/-- What `Context.validate_snapshot/2` guarantees against a compiled registry (§ 2.2). -/
def Snapshot.validated (registry : Registry) (snapshot : Snapshot) : Bool :=
  snapshot.wellFormed && (registry.environment? snapshot.environment).isSome &&
  subsetOfList snapshot.workspaceBindings (registry.bindings.map (·.1)) &&
  subsetOfList snapshot.objectLabels (registry.bindings.map (·.1)) &&
  snapshot.facts.all fun (n, v) =>
    if admitBaseFacts.contains n then valueFits "boolean" v
    else match registry.factFields.lookup n with
      | some ty => valueFits ty v
      | none => false

/-- Every registry `Registry.compile/1` accepts meets the registry premises
of the theorems. -/
theorem Registry.compiledOk_sound {registry : Registry} (h : registry.compiledOk = true) :
    registry.WellFormed ∧ registry.AuthoritiesKnown := by
  simp only [Registry.compiledOk, Bool.and_eq_true] at h
  exact ⟨Registry.wellFormed_sound h.1.1.1.1, Registry.wellFormed_authorities h.1.1.1.1⟩

/-- Every snapshot `Context.validate_snapshot/2` accepts meets the snapshot
premise of the theorems, and its environment is registered. -/
theorem Snapshot.validated_sound {registry : Registry} {snapshot : Snapshot}
    (h : snapshot.validated registry = true) :
    snapshot.WellFormed ∧ (registry.environment? snapshot.environment).isSome := by
  simp only [Snapshot.validated, Bool.and_eq_true] at h
  exact ⟨Snapshot.wellFormed_sound h.1.1.1.1, h.1.1.1.2⟩

end KomkiSpec
