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
#print axioms verify_emitDerivable
#print axioms verify_handoverDerivable
#print axioms Examples.verify_sound_needs_wellFormed
#print axioms verify_valid_tree
#print axioms verify_emit_assigns
#print axioms verifyReport_verdict
#print axioms proofError_decodes
#print axioms verify_sound_rfc
#print axioms admitDerivable_iff_mayAdmit
#print axioms emitDerivable_iff_mayEmit
#print axioms handoverDerivable_iff_mayHandover
#print axioms derivable_iff_mayPerform
#print axioms derive_sound
#print axioms derive_complete
#print axioms derive_verifies
#print axioms verify_complete
#print axioms derive_permit_stable
#print axioms derive_deny_stable
#print axioms Registry.wellFormed_sound
#print axioms Snapshot.wellFormed_sound
#print axioms Registry.wellFormed_authorities
#print axioms Registry.compiledOk_sound
#print axioms Snapshot.validated_sound
#print axioms snapshotError_validated
#print axioms registryError_compiledOk
#print axioms Json.canonical_injective
#print axioms callHashInput_isSome
#print axioms callHashInput_injective
#print axioms enginePath_preservation
#print axioms enginePath_handover
#print axioms enginePath_no_forbidden
#print axioms emit_assignment
#print axioms Json.parse_strict
#print axioms Json.parse_canon
#print axioms Json.parse_canonical_injective
#print axioms Json.parse_canonical
#print axioms Json.parse_canonical_iff
#print axioms Json.parse_noFuel
#print axioms Sha256.known_answers
#print axioms ReleaseGap.aktion_bridges_recipient
#print axioms ReleaseGap638.offenlegung_drops_without_befugnis
#print axioms ReleaseGap673.release_any_environment
#print axioms jsonCase_canonical
#print axioms Json.finiteDouble_iff
#print axioms Json.parse_floatsOk
#print axioms Json.parse_validUTF8
#print axioms Json.parse_invalid_utf8
#print axioms Json.parseP_fst
#print axioms Json.parseP_error
#print axioms Json.parseP_ok
#print axioms Json.surrogate_answers
#print axioms advances_ledger_decoded
#print axioms deriveCase_decides
#print axioms domainCase_rejected
#print axioms domainCase_accepted
#print axioms releaseCase_decides
#print axioms deriveCase_unsupported
#print axioms advanceCase_decides
#print axioms verifyCase_decides
#print axioms verifyCase_verdict
#print axioms verifyCase_outputError
#print axioms cliCase_verify
#print axioms cliCase_decide
#print axioms cliCase_decide_release
#print axioms cliCase_advance
#print axioms cliCase_registry_parseError
#print axioms cliCase_registry_rejected
#print axioms cliCase_stand_parseError
#print axioms cliCase_validate
#print axioms cliCase_plan
#print axioms decodeRegistry_transformations_sorted
#print axioms matchingTransformations_sorted
#print axioms verifyReasons_grounded
#print axioms aktion_permit
#print axioms offenlegung_permit
#print axioms release_single_use
#print axioms advance_cas
#print axioms catalog_aktion_effective
#print axioms catalog_offenlegung_effective
#print axioms catalog_gos
#print axioms release_catalog_aktion_effective
#print axioms release_catalog_offenlegung_effective
#print axioms release_catalog_offenlegung_grantable
#print axioms release_remedies_aktion_effective
#print axioms release_remedies_offenlegung_effective
#print axioms remedies_aktion_effective
#print axioms remedies_offenlegung_effective
#print axioms catalog_ascending
#print axioms derive_blockers_named
#print axioms derive_evidence_named
#print axioms derive_fakt_deny
#print axioms derive_fakt_indeterminate
#print axioms derive_transformations_listed
#print axioms remedies_transformation
#print axioms catalog_neuerRaum
#print axioms neuer_raum_necessary
#print axioms neuer_raum_recipients_necessary
#print axioms derive_deny_remedied
#print axioms derive_indeterminate_remedied
#print axioms release_remedied
#print axioms eval_mono
#print axioms recipients_antitone
#print axioms permitted_antitone
#print axioms no_forbidden_recipient
#print axioms step_iff_subset
#print axioms verify_step
#print axioms handover_within_admitted
#print axioms isLowerSet_visible
#print axioms MayAdmit.visible
#print axioms MayEmit.visible
#print axioms visible_eq_powerset
