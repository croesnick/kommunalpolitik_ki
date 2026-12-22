#!/bin/sh
# Prints the axioms of the main theorems (Axioms.lean) and fails unless each
# one rests only on Lean's standard axioms. A `sorry` shows up as `sorryAx`,
# a home-made `axiom` under its own name; both fail here, and so does a main
# theorem that Axioms.lean no longer prints.
set -eu
cd "$(dirname "$0")"
if ! out=$(lake env lean Axioms.lean 2>&1); then
  printf '%s\n' "$out"
  exit 1
fi
printf '%s\n' "$out"
for theorem in verify_sound verify_admitDerivable verify_emitDerivable verify_handoverDerivable \
  Examples.verify_sound_needs_wellFormed verify_valid_tree verify_emit_assigns \
  verifyReport_verdict proofError_decodes verify_sound_rfc admitDerivable_iff_mayAdmit \
  emitDerivable_iff_mayEmit handoverDerivable_iff_mayHandover derivable_iff_mayPerform \
  derive_sound derive_complete derive_verifies verify_complete derive_permit_stable \
  derive_deny_stable Registry.wellFormed_sound Snapshot.wellFormed_sound \
  Registry.wellFormed_authorities Registry.compiledOk_sound Snapshot.validated_sound \
  snapshotError_validated registryError_compiledOk Json.canonical_injective callHashInput_isSome \
  callHashInput_injective enginePath_preservation enginePath_handover enginePath_no_forbidden \
  emit_assignment Json.parse_strict Json.parse_canon Json.parse_canonical_injective \
  Json.parse_canonical Json.parse_canonical_iff Json.parse_noFuel Sha256.known_answers \
  ReleaseGap.aktion_bridges_recipient ReleaseGap638.offenlegung_drops_without_befugnis \
  ReleaseGap673.release_any_environment jsonCase_canonical Json.finiteDouble_iff \
  Json.parse_floatsOk Json.parse_validUTF8 Json.parse_invalid_utf8 Json.parseP_fst \
  Json.parseP_error Json.parseP_ok Json.surrogate_answers advances_ledger_decoded \
  deriveCase_decides domainCase_rejected domainCase_accepted releaseCase_decides \
  deriveCase_unsupported advanceCase_decides verifyCase_decides verifyCase_verdict \
  verifyCase_outputError cliCase_verify cliCase_decide cliCase_decide_release cliCase_advance \
  cliCase_registry_parseError cliCase_registry_rejected cliCase_stand_parseError \
  cliCase_validate cliCase_plan decodeRegistry_transformations_sorted \
  matchingTransformations_sorted verifyReasons_grounded aktion_permit offenlegung_permit \
  release_single_use advance_cas catalog_aktion_effective catalog_offenlegung_effective \
  catalog_gos release_catalog_aktion_effective release_catalog_offenlegung_effective \
  release_catalog_offenlegung_grantable release_remedies_aktion_effective \
  release_remedies_offenlegung_effective remedies_aktion_effective \
  remedies_offenlegung_effective catalog_ascending derive_blockers_named derive_evidence_named \
  derive_fakt_deny derive_fakt_indeterminate derive_transformations_listed \
  remedies_transformation catalog_neuerRaum neuer_raum_necessary neuer_raum_recipients_necessary \
  derive_deny_remedied derive_indeterminate_remedied release_remedied eval_mono \
  recipients_antitone permitted_antitone no_forbidden_recipient step_iff_subset verify_step \
  handover_within_admitted isLowerSet_visible MayAdmit.visible MayEmit.visible \
  visible_eq_powerset; do
  if ! printf '%s\n' "$out" | grep -q "^'KomkiSpec\.$theorem' "; then
    echo "Axioms.lean gibt den Hauptsatz $theorem nicht aus." >&2
    exit 1
  fi
done
allowed='(propext|Classical\.choice|Quot\.sound)'
if printf '%s\n' "$out" | grep -Ev "does not depend on any axioms\$|depends on axioms: \[$allowed(, $allowed)*\]\$"; then
  echo "Axiom außerhalb der Positivliste (Zeile oben)." >&2
  exit 1
fi
