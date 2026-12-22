#!/bin/sh
# Brings apps/workspace.lock and workspace.lock in line with the mix.exs files
# and updates the packages whose version was changed in apps/workspace.lock
# (#555). Renovate runs this in its container (renovate.json, postUpgradeTasks):
# it can edit a version in the lock, but not the checksums that go with it.
# By hand: change a requirement in a mix.exs, then `sh scripts/hex_lock.sh`.
set -eu
cd "$(dirname "$0")/.."

# Fetching runs hardly any foreign code: mix evaluates the rebar.config.script
# of a rebar package or a git dependency and the mix.exs of a git dependency,
# if there is one, but no mix.exs of a Hex package. Still, hide the GitHub token
# that Renovate hands to child processes as git configuration
# (GIT_CONFIG_KEY_n=url.https://…). All our packages are public.
for name in $(env | sed -n 's/^\(GIT_CONFIG_KEY_[0-9]*\)=url\..*/\1/p'); do
  export "$name=url.removed"
done

# Same waiting time as minimumReleaseAge in renovate.json, here also for the
# transitive packages. Hex lifts it for a locked version with an advisory and
# for the direct dependencies of that package.
export HEX_COOLDOWN=7d

lock=apps/workspace.lock
# If a step below fails, leave the lock as it came. It does not fit then, and
# the CI rejects the PR (--check-locked); half an update could pass there.
before=$(cat "$lock")
trap '[ $? -eq 0 ] || printf "%s\n" "$before" > "$lock"' EXIT

# Not `mix workspace.run`: that compiles and starts three packages.
in_each_app() {
  for project in apps/*/mix.exs; do
    (cd "$(dirname "$project")" && echo "==> $PWD" && "$@")
  done
}

# What Renovate's mix manager does for a mix.lock: `mix deps.update` with the
# names. The lock belongs to all apps, and mix rejects a name an app lacks.
update_changed() {
  known=$(mix deps --all | sed -n 's/^\* \([a-z0-9_]*\) .*(Hex package).*/\1/p')
  names=$(printf '%s\n' "$changed" | grep -Fx "$known" || true)
  # shellcheck disable=SC2086 # one argument per name
  [ -z "$names" ] || mix deps.update $names
}

locked_version() {
  sed -n "s/^  \"$1\": {:hex, :[a-z0-9_]*, \"\([^\"]*\)\".*/\1/p"
}

changed=$(git diff --unified=0 HEAD -- "$lock" | sed -n 's/^+  "\([a-z0-9_]*\)": .*/\1/p')
git checkout --quiet HEAD -- "$lock"

mix deps.get
in_each_app mix deps.get

if [ -n "$changed" ]; then
  in_each_app update_changed
  # An app with a tighter requirement may have to move a package back.
  in_each_app mix deps.get
  for name in $changed; do
    wanted=$(printf '%s\n' "$before" | locked_version "$name")
    got=$(locked_version "$name" < "$lock")
    [ "$wanted" = "$got" ] || echo "$name: wanted $wanted, got $got" >&2
  done
  if git diff --quiet HEAD -- "$lock"; then
    echo "$lock stays as it is, other packages hold these back:" $changed >&2
    exit 1
  fi
fi

mix deps.get --check-locked
in_each_app mix deps.get --check-locked
