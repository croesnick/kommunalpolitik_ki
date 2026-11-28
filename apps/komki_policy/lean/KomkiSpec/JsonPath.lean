import KomkiSpec.Json

/-!
# Error paths of the JSON parser

`JSON.parse/1` reports where an error lies: `$` for the document, `.key` for
each object member whose value is being read, and for a duplicate key;
array elements keep the array's path, a key's own string errors the
object's. `parseP` is `parse` with that path threaded through; objects and
arrays it reads itself, scalar values (strings, numbers, literals) are left
to `parse`'s readers. `parseP_fst` shows it returns the same value and code
as `parse`, so statements about the value and the code carry over
(`parseP_ok`), and `errorPath` is the path of the error `parse` reports
(`parseP_error`).
-/

namespace KomkiSpec.Json

/-- An error code of `parse`'s readers at `path`. -/
def atPath {α : Type} (path : String) : Except String α → Except (String × String) α
  | .error c => .error (c, path)
  | .ok a => .ok a

mutual
def readValueP : Nat → ByteArray → Nat → String → Except (String × String) (JVal × Nat)
  | 0, _, _, path => .error ("fuel", path)
  | fuel + 1, s, pos, path =>
    match at? s pos with
    | none => .error ("incomplete_document", path)
    | some b =>
      if b == 0x7B then readObjectP fuel s (pos + 1) path
      else if b == 0x5B then readArrayP fuel s (pos + 1) path
      else atPath path (readValue (fuel + 1) s pos)

def readObjectP : Nat → ByteArray → Nat → String → Except (String × String) (JVal × Nat)
  | 0, _, _, path => .error ("fuel", path)
  | fuel + 1, s, pos, path =>
    let w := skipWs s pos
    match at? s w with
    | none => .error ("incomplete_document", path)
    | some b =>
      if b == 0x7D then .ok (.obj [], w + 1)
      else if b == 0x22 then readEntriesP fuel s w [] path
      else .error ("unexpected_byte", path)

def readEntriesP : Nat → ByteArray → Nat → List (String × JVal) → String →
    Except (String × String) (JVal × Nat)
  | 0, _, _, _, path => .error ("fuel", path)
  | fuel + 1, s, pos, acc, path => do
    let (key, kpos) ← atPath path (readString fuel s (pos + 1) #[])
    let colon := skipWs s kpos
    match at? s colon with
    | none => .error ("incomplete_document", path)
    | some c =>
      if c != 0x3A then .error ("unexpected_byte", path) else
      let (v, vpos) ← readValueP fuel s (skipWs s (colon + 1)) (path ++ "." ++ key)
      if acc.any (·.1 == key) then .error ("duplicate_json_key", path ++ "." ++ key) else
      let acc := acc ++ [(key, v)]
      let w := skipWs s vpos
      match at? s w with
      | none => .error ("incomplete_document", path)
      | some b =>
        if b == 0x7D then .ok (.obj (sortEntries acc), w + 1)
        else if b == 0x2C then
          let k := skipWs s (w + 1)
          match at? s k with
          | none => .error ("incomplete_document", path)
          | some n =>
            if n == 0x7D then .error ("trailing_comma", path)
            else if n == 0x22 then readEntriesP fuel s k acc path
            else .error ("unexpected_byte", path)
        else .error ("unexpected_byte", path)

def readArrayP : Nat → ByteArray → Nat → String → Except (String × String) (JVal × Nat)
  | 0, _, _, path => .error ("fuel", path)
  | fuel + 1, s, pos, path =>
    let w := skipWs s pos
    match at? s w with
    | none => .error ("incomplete_document", path)
    | some b =>
      if b == 0x5D then .ok (.arr [], w + 1)
      else if b == 0x2C then .error ("unexpected_byte", path)
      else readItemsP fuel s w [] path

def readItemsP : Nat → ByteArray → Nat → List JVal → String →
    Except (String × String) (JVal × Nat)
  | 0, _, _, _, path => .error ("fuel", path)
  | fuel + 1, s, pos, acc, path => do
    let (v, vpos) ← readValueP fuel s pos path
    let acc := acc ++ [v]
    let w := skipWs s vpos
    match at? s w with
    | none => .error ("incomplete_document", path)
    | some b =>
      if b == 0x5D then .ok (.arr acc, w + 1)
      else if b == 0x2C then
        let k := skipWs s (w + 1)
        match at? s k with
        | none => .error ("incomplete_document", path)
        | some n =>
          if n == 0x5D then .error ("trailing_comma", path) else readItemsP fuel s k acc path
      else .error ("unexpected_byte", path)
end

/-- `JSON.parse/1` with the error's path. -/
def parseP (s : ByteArray) : Except (String × String) JVal := do
  let w := skipWs s 0
  if w ≥ s.size then .error ("empty_input", "$") else
  let (v, pos) ← readValueP (4 * s.size + 4) s w "$"
  if skipWs s pos < s.size then .error ("trailing_data", "$") else .ok v

/-- The path `JSON.parse/1` reports with its error; on a value `$`, which is
never printed. -/
def errorPath (s : ByteArray) : String :=
  match parseP s with
  | .error (_, path) => path
  | .ok _ => "$"

/-! ## `parseP` is `parse` -/

theorem atPath_fst {α : Type} (path : String) (x : Except String α) :
    (atPath path x).mapError Prod.fst = x := by
  cases x <;> rfl

theorem mapError_bind {ε ε' α β : Type} (g : ε → ε') (x : Except ε α) (f : α → Except ε β) :
    (x >>= f).mapError g = x.mapError g >>= fun a => (f a).mapError g := by
  cases x <;> rfl

mutual
theorem readValueP_fst : ∀ (f : Nat) (s : ByteArray) (pos : Nat) (path : String),
    (readValueP f s pos path).mapError Prod.fst = readValue f s pos
  | 0, _, _, _ => by rw [readValueP, readValue]; rfl
  | f + 1, s, pos, path => by
    rw [readValueP]
    cases h : at? s pos with
    | none => rw [readValue, h]; rfl
    | some b =>
      dsimp only
      by_cases h1 : (b == 0x7B) = true
      · simp only [h1, ↓reduceIte]; rw [readObjectP_fst, readValue, h]; simp only [h1, ↓reduceIte]
      by_cases h2 : (b == 0x5B) = true
      · simp only [h1, h2, Bool.false_eq_true, ↓reduceIte]; rw [readArrayP_fst, readValue, h]
        simp only [h1, h2, Bool.false_eq_true, ↓reduceIte]
      · simp only [h1, h2, Bool.false_eq_true, ↓reduceIte]; rw [atPath_fst]

theorem readObjectP_fst : ∀ (f : Nat) (s : ByteArray) (pos : Nat) (path : String),
    (readObjectP f s pos path).mapError Prod.fst = readObject f s pos
  | 0, _, _, _ => by rw [readObjectP, readObject]; rfl
  | f + 1, s, pos, path => by
    rw [readObjectP, readObject]
    cases at? s (skipWs s pos) with
    | none => rfl
    | some b =>
      dsimp only
      by_cases h1 : (b == 0x7D) = true
      · simp only [h1, ↓reduceIte]; rfl
      by_cases h2 : (b == 0x22) = true
      · simp only [h1, h2, Bool.false_eq_true, ↓reduceIte]; exact readEntriesP_fst ..
      · simp only [h1, h2, Bool.false_eq_true, ↓reduceIte]; rfl

theorem readEntriesP_fst : ∀ (f : Nat) (s : ByteArray) (pos : Nat) (acc : List (String × JVal))
    (path : String), (readEntriesP f s pos acc path).mapError Prod.fst = readEntries f s pos acc
  | 0, _, _, _, _ => by rw [readEntriesP, readEntries]; rfl
  | f + 1, s, pos, acc, path => by
    simp only [readEntriesP, readEntries, mapError_bind, atPath_fst]
    cases readString f s (pos + 1) #[] with
    | error e => rfl
    | ok kr =>
      obtain ⟨key, kpos⟩ := kr
      simp only [bind, Except.bind]
      cases at? s (skipWs s kpos) with
      | none => rfl
      | some c =>
        dsimp only
        by_cases hc : (c != 0x3A) = true
        · simp only [hc, ↓reduceIte]; rfl
        simp only [hc, Bool.false_eq_true, ↓reduceIte]
        have ih := readValueP_fst f s (skipWs s (skipWs s kpos + 1)) (path ++ "." ++ key)
        cases hv : readValueP f s (skipWs s (skipWs s kpos + 1)) (path ++ "." ++ key) with
        | error e => rw [hv] at ih; rw [← ih]; rfl
        | ok vr =>
          rw [hv] at ih; rw [← ih]
          obtain ⟨v, vpos⟩ := vr
          dsimp only [Except.mapError]
          by_cases hd : (acc.any (·.1 == key)) = true
          · simp only [hd, ↓reduceIte]
          simp only [hd, Bool.false_eq_true, ↓reduceIte]
          cases at? s (skipWs s vpos) with
          | none => rfl
          | some b =>
            dsimp only
            by_cases h1 : (b == 0x7D) = true
            · simp only [h1, ↓reduceIte]
            by_cases h2 : (b == 0x2C) = true
            · simp only [h1, h2, Bool.false_eq_true, ↓reduceIte]
              cases at? s (skipWs s (skipWs s vpos + 1)) with
              | none => rfl
              | some n =>
                dsimp only
                by_cases h3 : (n == 0x7D) = true
                · simp only [h3, ↓reduceIte]
                by_cases h4 : (n == 0x22) = true
                · simp only [h3, h4, Bool.false_eq_true, ↓reduceIte]; exact readEntriesP_fst ..
                · simp only [h3, h4, Bool.false_eq_true, ↓reduceIte]
            · simp only [h1, h2, Bool.false_eq_true, ↓reduceIte]

theorem readArrayP_fst : ∀ (f : Nat) (s : ByteArray) (pos : Nat) (path : String),
    (readArrayP f s pos path).mapError Prod.fst = readArray f s pos
  | 0, _, _, _ => by rw [readArrayP, readArray]; rfl
  | f + 1, s, pos, path => by
    rw [readArrayP, readArray]
    cases at? s (skipWs s pos) with
    | none => rfl
    | some b =>
      dsimp only
      by_cases h1 : (b == 0x5D) = true
      · simp only [h1, ↓reduceIte]; rfl
      by_cases h2 : (b == 0x2C) = true
      · simp only [h1, h2, Bool.false_eq_true, ↓reduceIte]; rfl
      · simp only [h1, h2, Bool.false_eq_true, ↓reduceIte]; exact readItemsP_fst ..

theorem readItemsP_fst : ∀ (f : Nat) (s : ByteArray) (pos : Nat) (acc : List JVal)
    (path : String), (readItemsP f s pos acc path).mapError Prod.fst = readItems f s pos acc
  | 0, _, _, _, _ => by rw [readItemsP, readItems]; rfl
  | f + 1, s, pos, acc, path => by
    simp only [readItemsP, readItems, mapError_bind, readValueP_fst f s pos path]
    cases readValue f s pos with
    | error e => rfl
    | ok vr =>
      obtain ⟨v, vpos⟩ := vr
      simp only [bind, Except.bind]
      cases at? s (skipWs s vpos) with
      | none => rfl
      | some b =>
        dsimp only
        by_cases h1 : (b == 0x5D) = true
        · simp only [h1, ↓reduceIte]; rfl
        by_cases h2 : (b == 0x2C) = true
        · simp only [h1, h2, Bool.false_eq_true, ↓reduceIte]
          cases at? s (skipWs s (skipWs s vpos + 1)) with
          | none => rfl
          | some n =>
            dsimp only
            by_cases h3 : (n == 0x5D) = true
            · simp only [h3, ↓reduceIte]; rfl
            · simp only [h3, Bool.false_eq_true, ↓reduceIte]; exact readItemsP_fst ..
        · simp only [h1, h2, Bool.false_eq_true, ↓reduceIte]; rfl
end

/-- `parseP` returns `parse`'s value and error code. -/
theorem parseP_fst (s : ByteArray) : (parseP s).mapError Prod.fst = parse s := by
  simp only [parseP, parse]
  by_cases h : skipWs s 0 ≥ s.size
  · simp only [h, ↓reduceIte]; rfl
  simp only [h, ↓reduceIte, mapError_bind, readValueP_fst]
  cases readValue (4 * s.size + 4) s (skipWs s 0) with
  | error e => rfl
  | ok vr =>
    obtain ⟨v, pos⟩ := vr
    simp only [bind, Except.bind]
    by_cases ht : skipWs s pos < s.size
    · simp only [ht, ↓reduceIte]; rfl
    · simp only [ht, ↓reduceIte]; rfl

/-- `errorPath` is the path of the error `parse` reports. -/
theorem parseP_error {s : ByteArray} {code : String} (h : parse s = .error code) :
    parseP s = .error (code, errorPath s) := by
  have hf := parseP_fst s
  rw [h] at hf
  unfold errorPath
  cases hp : parseP s with
  | ok v => rw [hp] at hf; cases hf
  | error e => rw [hp] at hf; cases hf; rfl

/-- On a value, `parseP` agrees with `parse`. -/
theorem parseP_ok {s : ByteArray} {v : JVal} : parseP s = .ok v ↔ parse s = .ok v := by
  rw [← parseP_fst]
  cases parseP s <;> simp [Except.mapError]

end KomkiSpec.Json
