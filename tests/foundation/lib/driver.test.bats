#!/usr/bin/env bats
# The platform half of core's driver contract: what this manifest declares to a
# driver, and the guarantee that no file here decides for the project which MCP
# server drives its app.

setup() {
  ROOT="$(cd -- "$(dirname -- "$BATS_TEST_FILENAME")/../../.." && pwd)"
  M="$ROOT/skills/manifest/SKILL.md"
}

@test "the manifest declares a Driver block with both rows" {
  block="$(sed -n '/^## Driver$/,/^## /p' "$M")"
  grep -qE '^default[[:space:]]*=[[:space:]]*spine-driver-mobile$' <<<"$block"
  grep -qE '^surfaces[[:space:]]*=' <<<"$block"
}

@test "the declared surfaces are exactly the three Apple projects run on" {
  # The vendored lint rejects a name outside core's eight; this pins which three
  # of the eight we mean, so a silent narrowing to two still fails here.
  block="$(sed -n '/^## Driver$/,/^## /p' "$M")"
  got="$(sed -n 's/^surfaces[[:space:]]*=[[:space:]]*//p' <<<"$block" | tr -d '[:space:]')"
  [ "$got" = "ios-simulator,ios-device,macos" ] || { echo "surfaces: $got"; return 1; }
}

@test "the declared core floor reads everything this plugin relies on" {
  # The surfaces, the answers workspace-init hands to setup and the unpinned agent
  # models all arrive by 1.12.0; 2.0 held the floor while the reason was the config
  # format — every config this plugin's skills and agents read names `[FIELD] =
  # [value]` lines, which a 1.x core neither writes nor parses. 2.7.0 raises it: the
  # tester and the reviewer point at sections of `spine-toolkit:test-authoring`, the
  # developer and diagnostics at one 2.6.0 does not have, and test-discipline.test.bats
  # checks them all at this floor. 2.8.0: the validator's fallback for a stalled direct test
  # run names `long-run.sh` and its `stalled` status.
  # 2.12.0: the reviewer reviews the ranges core computes, per conventions/task-ranges.md.
  # 2.30.0: core ships the artifact-reader skill the agents and conventions/i18n.md name.
  # 2.31.0: core ships the Impact line, the Review.md closing block and the Research.md Short answer the agents write to.
  # 2.36.0: core ships ## What a case must prove and ## Code references, on top of 2.32.0 ## Does this check need a person?, which the validator applies before it writes a case.
  # 2.37.0: core ships ## Marks for a collective pass, which the validator points at when the epic asks for one.
  # 2.39.0: core hands Validation the regression set, validation_ranges and lint-validation-scope.sh, which the validator runs.
  # 2.44.0: core classifies failures outside the task, returns PASSED_WITH_FLAKES and carries green whole-module runs, which the validator follows.
  # 2.46.0: core retires ops-checklist for ops-risks, so a platform no longer names the skill that is gone.
  # 2.55.0: core's lint-validation-scope.sh accepts the none row the validator writes.
  # 2.56.0: core adds the directions answer to setup, which swift-init and workspace-init pass,
  # and defines <Tasks>, the configurable task root, which the agents and skills now name.
  # 2.66.0: core reads the `- Link:` lines of ## Paths, which workspace-init writes for a Docs symlink.
  # 2.78.0: core's driver vocabulary has hold, which the validator plans a held finger with.
  # 2.82.0: core judges a known failure inside the task and prints the [FAILED_COMMIT] lines, `tips --kind failed`, which the validator follows and writes.
  run python3 -c 'import json,sys; d=json.load(open(sys.argv[1]))["dependencies"]; print([x["version"] for x in d if x["name"]=="spine-toolkit"][0])' "$ROOT/.claude-plugin/plugin.json"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$output" = ">=2.82.0 <3" ] || { echo "floor: $output"; return 1; }
}

@test "the vendored manifest lint is the copy that knows the Driver block" {
  # A pre-1.7.0 copy passes this manifest by never parsing the block at all — a
  # green run that checked nothing, which is worse than a red one.
  grep -q '^SURFACES=' "$ROOT/scripts/lint-manifest.sh"
}

@test "the vendored lint rejects a surface outside core's vocabulary" {
  # The negative control for the test above: proves the copy not only carries the
  # list but reaches it. Without this the guard is a grep for a variable name.
  tmp="$BATS_TEST_TMPDIR/plugin"
  mkdir -p "$tmp"
  cp -R "$ROOT/.claude-plugin" "$ROOT/agents" "$ROOT/skills" "$tmp/"
  sed 's/^surfaces[[:space:]]*=.*$/surfaces = ios-simulator, iphone, macos/' "$M" \
    > "$tmp/skills/manifest/SKILL.md"
  run "$ROOT/scripts/lint-manifest.sh" "$tmp"
  [ "$status" -eq 1 ] || { echo "expected exit 1, got $status: $output"; return 1; }
  grep -q "surface outside core's vocabulary: iphone" <<<"$output" || { echo "$output"; return 1; }
}

@test "the validator glosses all four driver states" {
  V="$ROOT/agents/swift-validator.md"
  bad=""
  for s in ok none unavailable incompatible; do
    grep -qF "\`$s\`" "$V" || bad="$bad $s"
  done
  [ -z "$bad" ] || { echo "states not glossed:$bad"; return 1; }
}

@test "the return contract carries driver_status with core's four values" {
  # core's profile scripts declare driver_status with exactly this enum under
  # additionalProperties:false, so a fifth value is a field the orchestrator drops.
  grep -qF 'driver_status: ok | none | unavailable | incompatible' \
    "$ROOT/agents/swift-validator.md"
}

@test "the validator names capabilities from core's vocabulary and no call names" {
  # The contract this replaces was a table of six call names, every one of which
  # had stopped existing at a server release with nothing noticing.
  V="$ROOT/agents/swift-validator.md"
  bad=""
  for c in launch stop ui_tree find assert screenshot tap type swipe reset_state; do
    grep -qF "\`$c\`" "$V" || bad="$bad $c"
  done
  [ -z "$bad" ] || { echo "capabilities not named:$bad"; return 1; }
}

@test "no retired call name survives in the validator" {
  # This contract replaced a table of six call names, every one of which had
  # stopped existing at a server release with nothing noticing.
  V="$ROOT/agents/swift-validator.md"
  grep -qF 'driver_status' "$V" || { echo "not the validator, or it lost driver_status"; return 1; }
  bad=""
  for c in app_launch app_stop input_tap input_text input_swipe ui_assert_visible ui_assert_gone screen_capture; do
    grep -qF "$c" "$V" && bad="$bad $c"
  done
  [ -z "$bad" ] || { echo "retired call names present:$bad"; return 1; }
}

@test "no file in this plugin decides which MCP server drives the app" {
  # Which server drives is the project's choice from core 1.7.1 on. A name written
  # here is that choice made for them, wrong for every project that made another.
  # No --include: a YAML agent definition decides this as much as a Markdown one,
  # and enumerating types is how the first version of this guard missed 52 files.
  # tests/ is excluded because this guard carries the very strings it forbids.
  scanned="$(grep -rl --exclude-dir=.git --exclude-dir=tests --exclude-dir=.superpowers \
               -e . "$ROOT" | wc -l | tr -d ' ')"
  [ "$scanned" -ge 80 ] || { echo "scan went vacuous: $scanned file(s)"; return 1; }
  # Case-insensitive: the first version of this guard matched only `mobile MCP` with a
  # space and let a `mobile-MCP` through, reporting clean.
  offenders="$(grep -rliE 'mcp__mobile|mobile[ -]mcp' "$ROOT" \
                 --exclude-dir=.git --exclude-dir=tests --exclude-dir=.superpowers || true)"
  [ -z "$offenders" ] || { echo "$offenders"; return 1; }
}

@test "the brief's drive_app and manual_checks outrank the validator's file chain" {
  # Core resolves drive_app and manual_checks before dispatch and may override them for one run,
  # which neither Task.md nor CLAUDE-spine-toolkit.md records; the file chain must yield to the brief.
  bad=""
  for V in "$ROOT/agents/swift-validator.md"; do
    sw="$(sed -n '/^### The drive_app switch$/,/^### /p' "$V")"
    grep -qF 'that value is final' <<<"$sw" || bad="$bad ${V##*/}:switch"
    grep -qF 'the stage brief outranks both files' "$V" || bad="$bad ${V##*/}:inputs"
  done
  [ -z "$bad" ] || { echo "file chain not subordinate to the brief:$bad"; return 1; }
}

@test "the owner's directive outranks the files, and picks the simulator" {
  # Core puts the owner's words for one run into the brief (spine-toolkit
  # conventions/stage-dispatch.md → Owner's directive); a simulator they name must beat the session's
  # pre-set one and the project's, for packages too.
  V="$ROOT/agents/swift-validator.md"
  grep -qF "and so does the owner's directive it carries, on everything it names" "$V" || { echo "inputs"; return 1; }
  x="$(sed -n '/^### XcodeBuildMCP$/,/^### /p' "$V")"
  grep -qF "A simulator or device the brief's owner's directive names wins" <<<"$x" || { echo "XcodeBuildMCP"; return 1; }
  grep -qF 'packages included' <<<"$x" || { echo "packages"; return 1; }
}

@test "the validator plans a multi-finger or held move as gesture or drag, never as swipe" {
  # A pinch driven as a swipe passes a step nothing checked; core names both motions.
  V="$ROOT/agents/swift-validator.md"
  grep -qF '`gesture`' "$V" || { echo "gesture not named"; return 1; }
  grep -qF '`drag`' "$V" || { echo "drag not named"; return 1; }
  grep -qF 'never stands in for either' "$V" || { echo "no swipe stand-in rule"; return 1; }
}

@test "the validator plans a finger kept at one point as hold, and reads the screen during it off a video" {
  # A held finger planned as a tap passes a step nothing held; the screen cannot be read mid-hold.
  V="$ROOT/agents/swift-validator.md"
  grep -qF 'for a finger kept at one point for as long as the scenario says, `hold`, and no other motion stands in for it — not `drag`, not `tap`, not a `swipe` that does not move' "$V" || { echo "no hold rule"; return 1; }
  grep -qF 'what it shows during the hold is read off a recording, frame by frame, which needs `video` as well' "$V" || { echo "no video rule"; return 1; }
  grep -qF 'names `video` as its missing capability' "$V" || { echo "no deferral reason"; return 1; }
  grep -qF 'keep the frames that show the state with `<core root>/scripts/evidence.sh keep-image`' "$V" || { echo "no evidence path for frames"; return 1; }
  grep -qF 'the recording stays in `raw/`' "$V" || { echo "recording not kept in raw"; return 1; }
  grep -qF '`tap` / `type` / `swipe` / `gesture` / `drag` / `hold`' "$V" || { echo "drive step lacks hold"; return 1; }
}

@test "the validator looks a hyphenated prefix up the way Codex names it" {
  V="$ROOT/agents/swift-validator.md"
  grep -qF '[A-Za-z0-9_]' "$V"
  grep -qF 'mcp__agent_device__' "$V"
}
