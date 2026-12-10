#!/usr/bin/env bats
# changed: always
# The vendored copy of core's lint, run against this repository itself. Core's
# own suite runs its copy against a fixture; a real platform has something
# better to check — its own tree.
# reads SPINE_TOOLKIT_CORE (through dev_toolkit_core)

setup() {
  ROOT="$(cd -- "$(dirname -- "$BATS_TEST_FILENAME")/../../.." && pwd)"
  LINT="$ROOT/scripts/lint-core-refs.sh"
  # shellcheck source=/dev/null
  . "$ROOT/scripts/lib/dev-conf.sh"
  CORE="$(dev_toolkit_core)"
}

@test "this platform's core references are clean" {
  [ -d "$CORE/skills" ] || skip "no spine-toolkit checkout beside this one"
  run "$LINT" "$ROOT" --core "$CORE"
  [ "$status" -eq 0 ]
}
