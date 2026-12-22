import KomkiSpec

/-!
Prints the axioms each main theorem rests on. `check-axioms.sh` runs this
file and fails unless every theorem below depends only on Lean's standard
axioms (`propext`, `Classical.choice`, `Quot.sound`): a `sorry` shows up as
`sorryAx`, a home-made `axiom` under its own name. `lake build` already
fails on any `sorry`, since every warning is an error.
-/

open KomkiSpec

#print axioms verify_sound
#print axioms verify_admitDerivable
#print axioms Examples.verify_sound_needs_wellFormed
#print axioms verify_valid_tree
#print axioms verify_sound_rfc
#print axioms admitDerivable_iff_mayAdmit
#print axioms eval_mono
#print axioms recipients_antitone
#print axioms permitted_antitone
#print axioms no_forbidden_recipient
#print axioms step_iff_subset
#print axioms verify_step
#print axioms isLowerSet_visible
#print axioms MayAdmit.visible
#print axioms visible_eq_powerset
