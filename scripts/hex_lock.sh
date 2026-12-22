#!/bin/sh
# Brings apps/workspace.lock and workspace.lock in line with the mix.exs files
# and updates the packages whose version was changed in apps/workspace.lock
# (#555). Renovate runs this in its container (renovate.json, postUpgradeTasks):
# it can edit a version in the lock, but not the checksums that go with it.
# By hand: change a requirement in a mix.exs, then `sh scripts/hex_lock.sh`.
set -eu
cd "$(dirname "$0")/.."

# mix evaluates the mix.exs of every package. Renovate hands its GitHub token
# to child processes as git configuration (GIT_CONFIG_KEY_n=url.https://…);
# all our packages are public.
for name in $(env | sed -n 's/^\(GIT_CONFIG_KEY_[0-9]*\)=url\..*/\1/p'); do
  export "$name=url.removed"
done

# Same waiting time as minimumReleaseAge in renovate.json, here also for the
# transitive packages. Hex lifts it for a locked version with an advisory.
export HEX_COOLDOWN=7d

lock=apps/workspace.lock
# If a step below fails, leave the lock as it came. It does not fit then, and
# the CI rejects the PR (--check-locked); half an update could pass there.
before=$(cat "$lock")
trap '[ $? -eq 0 ] || printf "%s\n" "$before" > "$lock"' EXIT

changed=$(git diff --unified=0 HEAD -- "$lock" | sed -n 's/^+  "\([a-z0-9_]*\)": .*/\1/p')
git checkout --quiet HEAD -- "$lock"

mix deps.get
mix workspace.run -t deps.get

# What Renovate's mix manager does for a mix.lock: `mix deps.update` with the
# names. The lock belongs to all apps, and mix rejects a name an app lacks.
if [ -n "$changed" ]; then
  for project in apps/*/mix.exs; do
    (
      cd "$(dirname "$project")"
      known=$(mix deps --all | sed -n 's/^\* \([a-z0-9_]*\) .*(Hex package).*/\1/p')
      names=$(printf '%s\n' "$changed" | grep -Fx "$known" || true)
      # shellcheck disable=SC2086 # one argument per name
      [ -z "$names" ] || mix deps.update $names
    )
  done
  # An app with a tighter requirement may have to move a package back.
  mix workspace.run -t deps.get
  if git diff --quiet HEAD -- "$lock"; then
    echo "$lock stays as it is, other packages hold these back:" $changed >&2
    exit 1
  fi
fi

mix workspace.run -t deps.get -- --check-locked
