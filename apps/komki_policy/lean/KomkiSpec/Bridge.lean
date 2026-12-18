import Lean.Data.Json
import KomkiSpec.Derive
import KomkiSpec.Domain
import KomkiSpec.Input
import KomkiSpec.CallHash
import KomkiSpec.ContextInput
import KomkiSpec.RegistryInput
import KomkiSpec.JsonPath

/-!
# Bridge: decoding the CLI's JSON into the model

Reads the records `komki-policy verify` and `decide` read and turns them
into the structures of `Model.lean`. It assumes they passed Elixir's input
validation; any other input is a decoding error, never a verdict. Sorting
mirrors `Registry.compile/1`. A registry or snapshot outside the domain the
theorems assume (`Registry.wellFormed`, `Snapshot.wellFormed`) is a
decoding error too. On the way out it writes `derive`'s decision in the
shape of `Derive.decide/3`, without the remedies. Kept deliberately thin,
because no theorem covers it.
-/

namespace KomkiSpec

open Lean (Json)

/-- `abbrev`, so `do` sees through the name to `Except`'s `Monad` instance. -/
abbrev Decode := Except String

def field (j : JVal) (k : String) : Decode JVal :=
  match j.get? k with
  | some v => pure v
  | none => throw s!"missing field {k}"

def asStr : JVal → Decode String
  | .str s => pure s
  | _ => throw "expected a string"

def asBool : JVal → Decode Bool
  | .bool b => pure b
  | _ => throw "expected a boolean"

def asArr : JVal → Decode (List JVal)
  | .arr xs => pure xs
  | _ => throw "expected an array"

def asObj : JVal → Decode (List (String × JVal))
  | .obj kvs => pure kvs
  | _ => throw "expected an object"

def asStrs (j : JVal) : Decode (List String) := do
  (← asArr j).mapM asStr

def strAt (j : JVal) (k : String) : Decode String := do
  asStr (← field j k)

def decodeEnvironment (p : String × JVal) : Decode (String × List String) := do
  pure (p.1, sortStrings (← asStrs (← field p.2 "observers")))

def decodeAuthority (e : JVal) : Decode (String × String × String) := do
  pure (← strAt e "authority", ← strAt e "restriction", ← strAt e "output")

def decodeAuthorities : Option JVal → Decode (List (String × String × String))
  | some (.arr es) => es.mapM decodeAuthority
  | _ => pure []

def decodeBinding (p : String × JVal) : Decode (String × Binding) := do
  let readers := sortStrings (← asStrs (← field p.2 "readers"))
  let befugnisse ← decodeAuthorities (p.2.get? "relaxation_authorities")
  pure (p.1, { readers, operations := ← asObj (← field p.2 "operations"), befugnisse : Binding })

def decodeTransformation (p : String × JVal) : Decode (String × List String × List String) := do
  pure (p.1, ← asStrs (← field p.2 "input_labels"), ← asStrs (← field p.2 "output_labels"))

def decodeFactField (p : String × JVal) : Decode (String × String) := do
  pure (p.1, ← asStr p.2)

def decodeTransformations : Option JVal → Decode (List (String × List String × List String))
  | some (.obj ts) => ts.mapM decodeTransformation
  | _ => pure []

def decodeFactFields : Option JVal → Decode (List (String × String))
  | some (.obj fs) => fs.mapM decodeFactField
  | _ => pure []

def decodeRegistry (j : JVal) : Decode Registry := do
  let environments ← (← asObj (← field j "environments")).mapM decodeEnvironment
  let bindings ← (← asObj (← field j "bindings")).mapM decodeBinding
  let transformations ← decodeTransformations (j.get? "transformations")
  pure {
    registryId := ← strAt j "registry_id"
    observers := sortStrings (← asStrs (← field j "observers"))
    environments, bindings
    factFields := ← decodeFactFields (j.get? "fact_fields")
    transformations := transformations.mergeSort fun a b => !decide (b.1 < a.1) }

def decodeFact (p : String × JVal) : Decode (String × JVal) := do
  pure (p.1, ← field p.2 "value")

def decodeFactSource (p : String × JVal) : Decode (String × String × String) := do
  pure (p.1, ← strAt p.2 "source", ← strAt p.2 "source_kind")

def decodeSnapshot (j : JVal) : Decode Snapshot := do
  let ws ← field j "workspace"
  let obj ← field j "object"
  let entries ← asObj (← field j "facts")
  let facts ← entries.mapM decodeFact
  let factSources ← entries.mapM decodeFactSource
  pure {
    snapshotId := ← strAt j "snapshot_id"
    workspaceBindings := ← asStrs (← field ws "bindings")
    workspaceValid := ← asBool (← field ws "valid")
    environment := ← strAt ws "environment"
    classification := ← strAt obj "classification"
    objectLabels := ← asStrs (← field obj "labels")
    facts
    objectRef := (← strAt obj "object_id") ++ "@" ++ (← strAt obj "version")
    workspaceId := ← strAt ws "workspace_id"
    factSources }

def decodeWorld (j : JVal) : Decode (Registry × Snapshot) := do
  let registry ← decodeRegistry (← field j "registry")
  let snapshot ← decodeSnapshot (← field j "snapshot")
  unless registry.wellFormed do throw "registry outside the validated domain"
  unless snapshot.wellFormed do throw "snapshot outside the validated domain"
  pure (registry, snapshot)

def decodeIntent (j : JVal) : Decode Intent := do
  pure { intentId := ← strAt j "intent_id", operation := ← strAt j "operation" }

def decodePremise (j : JVal) : Decode Premise := do
  pure {
    name := ← strAt j "name"
    kind := ← strAt j "kind"
    value := ← asBool (← field j "value")
    fields := ← asObj j }

def decodeProof (j : JVal) : Decode Proof := do
  pure {
    rule := ← strAt j "rule"
    conclusion := ← strAt j "conclusion"
    registryRef := ← strAt j "registry_ref"
    snapshotRef := ← strAt j "snapshot_ref"
    intentRef := ← strAt j "intent_ref"
    checkedLabel := ← asStrs (← field j "checked_label")
    premises := ← (← asArr (← field j "premises")).mapM decodePremise }

def Reason.toJson (r : Reason) : Json :=
  let opt : Option String → Json := fun o => (o.map Json.str).getD .null
  Json.mkObj [("binding", opt r.binding), ("code", .str r.code), ("fact", opt r.fact)]

/-- `check/4`'s outcome `{"reasons", "result"}`, or `{"input_error": code, "path"}`. -/
def Report.toJson : Report → Json
  | .error e => Json.mkObj [("input_error", .str e.code), ("path", .str e.path)]
  | .ok rs =>
    Json.mkObj [("reasons", .arr (rs.map Reason.toJson).toArray),
      ("result", .str (if rs.isEmpty then "valid" else "invalid"))]

/-- `validate_intent/1`, `validate_snapshot/2`, `ensure_coherence/2`, in that order. -/
def contextError (registry : Registry) (intentJson snapshotJson : JVal) : Option InputError :=
  (intentError intentJson).or
      ((snapshotError registry snapshotJson).or (coherenceError intentJson snapshotJson))

/-- One case `{"registry", "snapshot", "intent", "proof"}` → report. As in
`check/4`: intent, snapshot and coherence first, then the output
prerequisites, then the proof's validation; only validated input is decoded. -/
def verifyCase (j : JVal) : Decode Report := do
  let registry₀ ← decodeRegistry (← field j "registry")
  if let some e := contextError registry₀ (← field j "intent") (← field j "snapshot") then
    return .error e
  let (registry, snapshot) ← decodeWorld j
  let intent ← decodeIntent (← field j "intent")
  let raw ← field j "proof"
  match outputInputError? snapshot intent.operation, proofError raw with
  | some e, _ | none, some e => pure (.error e)
  | none, none => pure (verifyReport registry snapshot intent (← decodeProof raw))

/-! ## `derive`'s decision as JSON -/

/-- `partial`: no theorem unfolds this function. -/
partial def JVal.toJson : JVal → Json
  | .null => .null
  | .bool b => .bool b
  | .int i => .num (Lean.JsonNumber.fromInt i)
  | .float m e => .num ⟨m, e⟩
  | .str s => .str s
  | .arr xs => .arr (xs.map JVal.toJson).toArray
  | .obj kvs => Json.mkObj (kvs.map fun (k, v) => (k, JVal.toJson v))

def optStr : Option String → Json
  | some s => .str s
  | none => .null

def Blocker.toJson (b : Blocker) : Json :=
  Json.mkObj <|
    [("code", .str b.code), ("binding", optStr b.binding), ("condition", optStr b.condition)] ++
    match b.outside with
    | some os => [("recipients_outside", Lean.toJson os)]
    | none => []

def Evidence.toJson (e : Evidence) : Json :=
  Json.mkObj [("code", .str e.code), ("fact", optStr e.fact), ("binding", optStr e.binding)]

def Proof.toJson (proof : Proof) : Json :=
  Json.mkObj [("schema", .str "komki-proof/1"), ("rule", .str proof.rule),
    ("conclusion", .str proof.conclusion), ("registry_ref", .str proof.registryRef),
    ("snapshot_ref", .str proof.snapshotRef), ("intent_ref", .str proof.intentRef),
    ("checked_label", Lean.toJson proof.checkedLabel),
    ("premises", .arr (proof.premises.map fun p => (JVal.obj p.fields).toJson).toArray)]

def Go.toJson : Go → Json
  | .aktion h => Json.mkObj [("type", "aktionsfreigabe"), ("scope", "call"), ("call_hash", h)]
  | .object r => Json.mkObj [("type", "aktionsfreigabe"), ("scope", "object"), ("object", r)]
  | .offenlegung h art zl => Json.mkObj [("type", "offenlegungsfreigabe"), ("scope", "call"),
      ("call_hash", h), ("ausgabeart", art), ("ziellabel", Lean.toJson zl)]

def Transition.toJson : Transition → Json
  | .fakt facts => Json.mkObj [("type", "fakt_nachreichen"), ("facts", Lean.toJson facts)]
  | .transformation id out => Json.mkObj [("type", "registrierte_transformation"),
      ("transformation", .str id), ("output_labels", Lean.toJson out)]
  | .neuerRaum rb rr => Json.mkObj [("type", "neuer_raum"), ("required_bindings", Lean.toJson rb),
      ("required_recipients", Lean.toJson rr)]
  | .go g => g.toJson

/-- The `remedies` entries: each finding with its transitions. -/
def remediesJson (findings : List Json) (catalogue : List (List Transition)) : Json :=
  .arr ((findings.zip catalogue).map fun (f, ts) =>
    match f with
    | .obj kvs => Json.obj (kvs.insert "transitions" (.arr (ts.map Transition.toJson).toArray))
    | other => other).toArray

def gosJson (gos : List (List Go)) : Json :=
  .arr (gos.map fun g => Json.arr (g.map Go.toJson).toArray).toArray

/-- The fields of `Derive.decide/3` this model decides: everything but the
echoes of the input; the remedies come from `decisionRemedies`, the GO
offers the theorems are about from `decisionGos`. -/
def decisionJson (snapshot : Snapshot) (rule : String) (d : Decision) : Json :=
  let checked := Lean.toJson (checkedLabel rule snapshot)
  let (name, blockers, evidence, proofJson, assigned) : String × Json × Json × Json × Json :=
    match d with
    | .permit proof => ("permit", .null, .null, proof.toJson, checked)
    | .deny bs => ("deny", .arr (bs.map Blocker.toJson).toArray, .null, .null, .null)
    | .indeterminate es => ("indeterminate", .null, .arr (es.map Evidence.toJson).toArray, .null, .null)
  let digest := ((snapshot.facts.lookup "output_content_digest").map JVal.toJson).getD .null
  let output :=
    if rule == "admit" then []
    else if rule == "emit" then [("assigned_label", assigned), ("content_digest", digest)]
    else [("content_digest", digest)]
  Json.mkObj <|
    [("decision", .str name), ("rule", .str rule), ("checked_label", checked),
     ("blockers", blockers), ("missing_evidence", evidence), ("proof", proofJson)] ++ output

/-- The GO offers per finding of a `deny` or `indeterminate`. -/
def decisionGos (registry : Registry) (snapshot : Snapshot)
    (rule callHash : String) : Decision → Json
  | .permit _ => .null
  | .deny bs =>
    gosJson (catalogGos registry (normalCatalogCtx registry snapshot rule callHash)
      (bs.map (·.code)))
  | .indeterminate es =>
    gosJson (catalogGos registry (normalCatalogCtx registry snapshot rule callHash)
      (es.map (·.code)))

/-- The whole catalog of a `deny` or `indeterminate` (§ 2.8). -/
def decisionRemedies (registry : Registry) (snapshot : Snapshot)
    (rule callHash : String) : Decision → Json
  | .permit _ => .null
  | .deny bs => remediesJson (bs.map Blocker.toJson)
      (catalog registry (normalCatalogCtx registry snapshot rule callHash) (bs.map Blocker.finding))
  | .indeterminate es => remediesJson (es.map Evidence.toJson)
      (catalog registry (normalCatalogCtx registry snapshot rule callHash)
        (es.map Evidence.finding))

/-- An input error of a decision: `{"input_error", "path"}`. -/
def inputErrorJson (e : InputError) : Json :=
  Json.mkObj [("input_error", .str e.code), ("path", .str e.path)]

/-- The path of an input error the decision model raises itself. -/
def modelErrorPath : String → String
  | "unknown_environment" => "$.workspace.environment"
  | "emit_digest_missing" => "$.facts.output_content_digest"
  | _ => "$.object.classification"

def withField (j : Json) (k : String) (v : Json) : Json :=
  match j with
  | .obj kvs => .obj (kvs.insert k v)
  | other => other

def Derived.toJson (registry : Registry) (snapshot : Snapshot)
    (rule callHash : String) : Derived → Json
  | .decision d => withField
    (withField (decisionJson snapshot rule d) "gos" (decisionGos registry snapshot rule callHash d))
      "remedies" (decisionRemedies registry snapshot rule callHash d)
  | .inputError code => inputErrorJson ⟨code, modelErrorPath code⟩
  | .unsupported => Json.mkObj [("unsupported", .bool true)]

def optStrAt (j : JVal) (k : String) : Decode (Option String) :=
  match j.get? k with
  | some (.str s) => pure (some s)
  | _ => pure none

/-- One case `{"registry", "snapshot", "intent"}` → decision; the call hash
is computed here (`callHashOf`). -/
def deriveCase (j : JVal) : Decode Json := do
  -- As `decide_validated?/4`: the intent, an unsupported operation, then
  -- snapshot and coherence. With a release the order differs (#644).
  let registry₀ ← decodeRegistry (← field j "registry")
  let intentJson ← field j "intent"
  let snapshotJson ← field j "snapshot"
  if let some e := intentError intentJson then return inputErrorJson e
  if !proofRules.contains (← decodeIntent intentJson).operation then
    return Json.mkObj [("unsupported", .bool true)]
  if let some e :=
      (snapshotError registry₀ snapshotJson).or (coherenceError intentJson snapshotJson) then
    return inputErrorJson e
  let (registry, snapshot) ← decodeWorld j
  let intent ← decodeIntent intentJson
  pure ((derive registry snapshot intent).toJson registry snapshot intent.operation
      (callHashOf snapshot intent))

/-! ## Release branches and `advance` -/

def asInt : JVal → Decode Int
  | .int i => pure i
  | _ => throw "expected an integer"

def asNat (j : JVal) : Decode Nat := do
  let i ← asInt j
  if i < 0 then throw "expected a non-negative integer" else pure i.toNat

def decodeRelease (j : JVal) : Decode Release := do
  pure {
    releaseId := ← strAt j "release_id", kind := ← strAt j "kind"
    callHash := ← strAt j "call_hash", scope := ← strAt j "scope"
    authority := ← strAt j "authority", validFrom := ← asInt (← field j "valid_from")
    validUntil := ← asInt (← field j "valid_until"), nonce := ← strAt j "nonce"
    ausgabeart := ← optStrAt j "ausgabeart"
    ziellabel := ← match j.get? "ziellabel" with
      | some v => asStrs v
      | none => pure [] }

def decodeStand (j : JVal) : Decode Stand := do
  let consumed ← (← asObj (← field j "consumed")).mapM fun (n, r) => do pure (n, ← asStr r)
  pure {
    standId := ← strAt j "stand_id", version := ← asNat (← field j "version")
    scope := ← strAt j "scope", asOf := ← asInt (← field j "as_of"), consumed }

def decodeProposal (j : JVal) : Decode Proposal := do
  pure {
    releaseId := ← strAt j "release_id", nonce := ← strAt j "nonce"
    standRef := ← strAt j "stand_ref"
    standVersionAfter := ← asNat (← field j "stand_version_after")
    callHash := ← strAt j "call_hash", ausgabeart := ← optStrAt j "ausgabeart"
    ziellabel := ← match j.get? "ziellabel" with
      | some v => asStrs v
      | none => pure [] }

def Proposal.toJson (proposal : Proposal) : Json :=
  Json.mkObj <|
    [("release_id", .str proposal.releaseId), ("nonce", .str proposal.nonce),
     ("stand_ref", .str proposal.standRef),
     ("stand_version_after", Lean.toJson proposal.standVersionAfter),
     ("call_hash", .str proposal.callHash)] ++
    match proposal.ausgabeart with
    | some art => [("ausgabeart", .str art), ("ziellabel", Lean.toJson proposal.ziellabel)]
    | none => []

def Stand.toJson (stand : Stand) : Json :=
  Json.mkObj [("stand_id", .str stand.standId), ("version", Lean.toJson stand.version),
    ("scope", .str stand.scope), ("as_of", Lean.toJson stand.asOf),
    ("consumed", Json.mkObj (stand.consumed.map fun (n, r) => (n, .str r)))]

def releaseDecisionJson (registry : Registry) (snapshot : Snapshot) (rule : String)
    (release : Release)
    (callHash : String) (d : ReleaseDecision) : Json :=
  let checked := Lean.toJson (checkedLabel rule snapshot)
  let (name, blockers, proposalJson, assigned, gos, remedies) :
      String × Json × Json × Json × Json × Json :=
    match d with
    | .permit proposal => ("permit", .null, proposal.toJson, checked, .null, .null)
    | .deny bs => ("deny", .arr (bs.map Blocker.toJson).toArray, .null, .null,
        gosJson (catalogGos registry (releaseCatalogCtx registry snapshot rule release callHash)
            (bs.map (·.code))),
        remediesJson (bs.map Blocker.toJson)
          (catalog registry (releaseCatalogCtx registry snapshot rule release callHash)
              (bs.map Blocker.finding)))
  let digest := ((snapshot.facts.lookup "output_content_digest").map JVal.toJson).getD .null
  Json.mkObj <|
    [("decision", .str name), ("rule", .str rule), ("checked_label", checked),
     ("blockers", blockers), ("release", proposalJson), ("content_digest", digest), ("gos", gos),
     ("remedies", remedies)] ++
    if rule == "emit" then [("assigned_label", assigned)] else []

/-- One case `{"registry", "snapshot", "intent", "release", "stand"}`. As
`release_validated?/5`: intent, snapshot and coherence, then the schemas of
release and stand. -/
def releaseCase (j : JVal) : Decode Json := do
  let registry₀ ← decodeRegistry (← field j "registry")
  let err := (contextError registry₀ (← field j "intent") (← field j "snapshot")).or <|
    (releaseError (← field j "release")).or (standError (← field j "stand"))
  if let some e := err then return inputErrorJson e
  let (registry, snapshot) ← decodeWorld j
  let intent ← decodeIntent (← field j "intent")
  let release ← decodeRelease (← field j "release")
  let stand ← decodeStand (← field j "stand")
  let c := callHashOf snapshot intent
  pure <| match deriveWithRelease registry snapshot intent release stand c with
    | .decision d => releaseDecisionJson registry snapshot intent.operation release c d
    | .inputError code => inputErrorJson ⟨code, modelErrorPath code⟩
    | .unsupported => Json.mkObj [("unsupported", .bool true)]

/-- One case `{"stand", "proposal"}`. -/
def advanceCase (j : JVal) : Decode Json := do
  let standJson ← field j "stand"
  let proposalJson ← field j "proposal"
  if let some e :=
      (standError standJson).or (proposalError proposalJson) then return inputErrorJson e
  let stand ← decodeStand standJson
  let proposal ← decodeProposal proposalJson
  pure <| match advance stand proposal with
    | .ok stand' => Json.mkObj [("ok", stand'.toJson)]
    | .refused code => Json.mkObj [("refused", .str code)]

/-- One case `{"expression", "facts"}` → the verdict of `eval` (§ 3). -/
def evalCase (j : JVal) : Decode Json := do
  let e ← match Expr.ofJVal (← field j "expression") with
    | some e => pure e
    | none => throw "expression outside B.4"
  let facts ← (← asObj (← field j "facts")).mapM fun (name, entry) => do
    pure (name, ← field entry "value")
  let verdict := match eval (fun n => facts.lookup n) e with
    | .true => "true"
    | .false => "false"
    | .unknown => "unknown"
  pure (Json.mkObj [("verdict", .str verdict)])

def InputError.json : Option InputError → Json
  | some e => Json.mkObj [("code", .str e.code), ("path", .str e.path)]
  | none => .null

/-- One case `{"registry", "snapshot", "intent"}` → the first error of
`Registry.compile/1`, or whether the registry lies in the domain the input
checks guarantee (`Registry.compiledOk`), the first
error of `validate_intent/1`, `validate_snapshot/2` and `ensure_coherence/2`,
and for an accepted snapshot whether it lies in that domain
(`Snapshot.validated`). -/
def domainCase (j : JVal) : Decode Json := do
  let raw ← field j "registry"
  if let some e := registryError raw then
    return Json.mkObj [("registry_error", InputError.json (some e))]
  let registry ← decodeRegistry raw
  let s ← field j "snapshot"
  let i ← field j "intent"
  let snapshotJson ← match snapshotError registry s with
    | none => do pure (Json.bool (Snapshot.validated registry (← decodeSnapshot s)))
    | some _ => pure Json.null
  let err := contextError registry i s
  pure (Json.mkObj [("context_error", InputError.json err), ("registry", .bool registry.compiledOk),
    ("snapshot", snapshotJson)])

/-! ## The JSON layer -/

mutual
/-- Floats as a marker: `Float.to_string/1` is not modelled. -/
def maskFloats : JVal → JVal
  | .float _ _ => .str "<float>"
  | .arr xs => .arr (maskFloatsList xs)
  | .obj kvs => .obj (maskFloatsObj kvs)
  | v => v

def maskFloatsList : List JVal → List JVal
  | [] => []
  | x :: xs => maskFloats x :: maskFloatsList xs

def maskFloatsObj : List (String × JVal) → List (String × JVal)
  | [] => []
  | (k, v) :: kvs => (k, maskFloats v) :: maskFloatsObj kvs
end

def hexBytes (s : String) : Decode ByteArray := do
  let digit := fun (c : Char) =>
    if '0' ≤ c && c ≤ '9' then pure (c.toNat - '0'.toNat)
    else if 'a' ≤ c && c ≤ 'f' then pure (c.toNat - 'a'.toNat + 10)
    else throw s!"not a hex digit: {c}"
  let rec go : List Char → Decode (List UInt8)
    | a :: b :: rest => do pure (((← digit a) * 16 + (← digit b)).toUInt8 :: (← go rest))
    | [] => pure []
    | _ => throw "odd number of hex digits"
  pure (ByteArray.mk (← go s.toList).toArray)

/-- A parser error as `JSON.parse/1` reports it, without the `detail` text:
the code and where it lies. -/
def parseErrorJson (code : String) (bytes : ByteArray) : Json :=
  Json.mkObj [("error", .str code), ("path", .str (KomkiSpec.Json.errorPath bytes))]

/-- One case `{"hex"}`: the bytes through `JSON.parse/1` and `JSON.canonical/1`
→ `{"ok": canonical, "sha256": hex}`, `{"error": code, "path": path}` for a
parser error, `{"error": code}` for an encoder error. -/
def jsonCase (j : JVal) : Decode Json := do
  let bytes ← hexBytes (← strAt j "hex")
  pure <| match KomkiSpec.Json.parse bytes with
    | .error code => parseErrorJson code bytes
    | .ok v => match Json.canonical (maskFloats v) with
      | .error code => Json.mkObj [("error", .str code)]
      | .ok text => Json.mkObj [("ok", .str text), ("sha256", .str (Sha256.hex text.toUTF8))]

/-! ## The CLI (CONTRACT.md § 7) -/

/-- The files each command reads, in the order `KomkiPolicy.CLI` reads them. -/
def cliFiles : String → List String
  | "validate" => ["registry"]
  | "verify" => ["registry", "snapshot", "intent", "proof"]
  | "advance" => ["stand", "proposal"]
  | "decide" => ["registry", "snapshot", "intent", "release", "stand"]
  | _ => []

def cliResult (exit : Nat) (result : Json) : Json :=
  Json.mkObj [("exit", Lean.toJson exit), ("result", result)]

/-- One case `{"command", "files": {name: hex}}`: `komki-policy <command>` on
those bytes. Each file goes through the strict parser in the CLI's order,
then the model decides; the exit code follows § 7 (0 decision or `valid` or
a new stand, 1 `invalid` or `refused`, 2 input error, 3 `unsupported`).
`plan` reads no file and is `unsupported`, as `cli.ex` ignores its
arguments. -/
def cliCase (j : JVal) : Decode Json := do
  let command ← strAt j "command"
  let files ← asObj (← field j "files")
  let mut parsed : List (String × JVal) := []
  for name in cliFiles command do
    match files.lookup name with
    | none => pure ()
    | some (.str hex) =>
      let bytes ← hexBytes hex
      match KomkiSpec.Json.parse bytes with
      | .error code => return cliResult 2 (parseErrorJson code bytes)
      | .ok v =>
        -- `load_registry/1` compiles right after parsing.
        if name == "registry" then
          if let some e := registryError v then return cliResult 2 (inputErrorJson e)
        parsed := parsed ++ [(name, v)]
    | some _ => throw s!"file {name} is not hex"
  let input := JVal.obj parsed
  match command with
  | "validate" =>
    let registry ← decodeRegistry (← field input "registry")
    pure (cliResult 0 (Json.mkObj [("result", .str "valid"),
                                   ("registry_id", .str registry.registryId)]))
  | "plan" => pure (cliResult 3 (Json.mkObj [("unsupported", .bool true)]))
  | "verify" =>
    let r ← verifyCase input
    pure (cliResult (match r.verdict with | .valid => 0 | .invalid => 1 | .inputError => 2)
      r.toJson)
  | "advance" =>
    let r ← advanceCase input
    let exit := if (r.getObjVal? "ok").toOption.isSome then 0
      else if (r.getObjVal? "input_error").toOption.isSome then 2 else 1
    pure (cliResult exit r)
  | "decide" =>
    let r ← if (input.get? "release").isSome then releaseCase input else deriveCase input
    let exit := if (r.getObjVal? "input_error").toOption.isSome then 2
      else if (r.getObjVal? "unsupported").toOption.isSome then 3 else 0
    pure (cliResult exit r)
  | other => throw s!"unknown command {other}"

end KomkiSpec
