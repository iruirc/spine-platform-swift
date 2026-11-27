#!/usr/bin/env bats
# A Codex validator read "Stuff the raw output into Validation.md" literally and wrote a
# Validation.md of 105 515 lines. The log stays in the file long-run.sh wrote; Validation.md names
# that file and carries the result line, the tail and every error line.

setup() {
  ROOT="$(cd -- "$(dirname -- "$BATS_TEST_FILENAME")/../../.." && pwd)"
}

@test "no validator asks for the whole log in Validation.md" {
  for f in "$ROOT"/agents/*-validator.md; do
    for bad in 'Stuff the raw' 'Capture full stdout' 'Capture full output' 'Full stdout of' 'Full output of' 'Raw build/test logs are attached'; do
      ! grep -qF -- "$bad" "$f" || { echo "$(basename "$f"): $bad"; return 1; }
    done
  done
}

@test "every validator names the log file, the tail and the error lines, never the whole log" {
  for f in "$ROOT"/agents/*-validator.md; do
    grep -qF 'never the whole log' "$f" || { echo "$(basename "$f"): no rule"; return 1; }
    grep -qF 'the path of the log' "$f" || { echo "$(basename "$f"): no log path"; return 1; }
  done
}

# Milestone 7: a Codex validator read "If a tool errored out, the verdict is FAILED" as covering a
# call it had fixed and rerun — a wrong JDK, a wrong driver action — and wrote FAILED over a green
# build, green tests and a driven scenario. FAILED is a step that never produced its evidence.
@test "every validator fails a step that never produced its evidence, not an error a rerun fixed" {
  for f in "$ROOT"/agents/*-validator.md; do
    grep -qF 'a rerun that succeeded' "$f" || { echo "$(basename "$f"): no rerun rule"; return 1; }
  done
}

@test "a rerun excuses only an error in how a step was invoked, never a failing build or test" {
  for f in "$ROOT"/agents/*-validator.md; do
    grep -qF 'never a build or test failure' "$f" || { echo "$(basename "$f"): rerun rule too wide"; return 1; }
  done
}

# Open items after 2.29.0: Validation.md linked logs in the temporary folder long-run.sh writes to
# (/var/folders/…/long-run.*), gone after the session; one run kept its own validation-evidence/.
# The logs Validation.md names are kept in the task folder, one subfolder per run.
@test "every validator keeps the logs Validation.md names in the task folder" {
  for f in "$ROOT"/agents/*-validator.md; do
    grep -qF 'validation-evidence/<timestamp>/' "$f" || { echo "$(basename "$f"): no evidence folder"; return 1; }
    ! grep -qF 'Logs stay on disk, in the file `long-run.sh`' "$f" || { echo "$(basename "$f"): still the temporary log"; return 1; }
  done
}

# Final review: Validation.md moves with its task (ACTIVE to DONE) and into _archive/, so a path to
# the copy from the project root or from the file itself breaks; the template sections named the
# temporary log.
@test "every validator names the excerpt by its path relative to the task folder" {
  for f in "$ROOT"/agents/*-validator.md; do
    grep -qF 'relative to the task folder' "$f" || { echo "$(basename "$f"): no path form"; return 1; }
    n="$(grep -c 'the path of the log excerpt' "$f")"
    [ "$n" -ge 2 ] || { echo "$(basename "$f"): $n template lines name the log excerpt"; return 1; }
  done
}

# A validator copied every log into validation-evidence/ and redacted only what it wrote to
# Validation.md, so the copy went into history unscrubbed. spine-toolkit 2.51.0 ships
# scripts/evidence.sh: `keep` puts the raw log into a git-ignored raw/ and writes a scrubbed excerpt
# beside it; `keep-image` moves a viewed screenshot out of raw/.
@test "every validator keeps its logs through evidence.sh" {
  for f in "$ROOT"/agents/*-validator.md; do
    grep -qF 'evidence.sh keep ' "$f" || { echo "$(basename "$f"): no evidence.sh keep"; return 1; }
    grep -qF 'keep-image' "$f" || { echo "$(basename "$f"): no keep-image"; return 1; }
    grep -qF -- '--match' "$f" || { echo "$(basename "$f"): no --match"; return 1; }
    grep -qF 'Test run with' "$f" || { echo "$(basename "$f"): no Swift Testing result line"; return 1; }
    grep -qF 'Validation.md` quotes only the excerpt, never `raw/`' "$f" || { echo "$(basename "$f"): no excerpt-only rule"; return 1; }
    grep -qF 'viewed: no secrets on screen' "$f" || { echo "$(basename "$f"): no viewed line"; return 1; }
    grep -qF 'Logs kept through `evidence.sh keep`; screenshots through `keep-image` after viewing' "$f" \
      || { echo "$(basename "$f"): no checklist line"; return 1; }
  done
}

@test "no validator redacts only Validation.md" {
  for f in "$ROOT"/agents/*-validator.md; do
    ! grep -qF 'before writing to `Validation.md`' "$f" || { echo "$(basename "$f"): still redacts Validation.md only"; return 1; }
    ! grep -qF 'copy each log' "$f" || { echo "$(basename "$f"): still copies the raw log"; return 1; }
  done
}

@test "no validator names a log's raw copy in its own words, only the excerpt" {
  for f in "$ROOT"/agents/*-validator.md; do
    ! grep -qF 'the path of the copied log' "$f" || { echo "$(basename "$f"): names the copied log"; return 1; }
  done
}

# A --match that is anchored, or that counts only "tests", keeps no line: `Executed 1 test` and the
# tab that leads XCTest's summary slipped through, and the Swift Testing issue lines were never asked
# for. Each regex rule 4 documents is applied to the lines test-frameworks shows.
@test "every --match of rule 4 keeps the result and failure lines test-frameworks shows" {
  T="$ROOT/skills/test-frameworks/SKILL.md"
  run python3 -I - "$ROOT/agents/swift-validator.md" "$T" <<'PY'
import re, sys
rule = next(l for l in open(sys.argv[1], encoding="utf-8") if l.startswith("4. **Full logs"))
skill = open(sys.argv[2], encoding="utf-8").read()
regexes = re.findall(r"--match '([^']+)'", rule)
ZW = "\u200b"
# (line, shown in test-frameworks?) The leading tab and zero-width space are as the skill describes.
samples = [
    "\t Executed 1 test, with 1 failure (0 unexpected) in 0.081 (0.081) seconds",
    "\t Executed 12 tests, with 0 failures (0 unexpected) in 0.081 (0.081) seconds",
    "✔ Test run with N tests in K suites passed after 0.381 seconds.".replace("N", "3"),
    "✔ Test run with 1 test in 1 suite passed after 0.001 seconds.",
    "✘ Test run with 2 tests in 0 suites failed after 0.001 seconds with 2 issues.",
    ZW + "✘ Test submit_emptyCart_throwsEmptyCartError() recorded an issue at CheckoutServiceTests.swift:6:5: Expectation failed: sut.total == 2",
    "↳ sut.total == 2 → false",
    "Test Case '-[AppTests.CheckoutServiceTests test_submit]' failed (0.081 seconds).",
    "/path/to/CheckoutServiceTests.swift:16: error: -[AppTests.CheckoutServiceTests test_submit] : XCTAssertEqual failed: (\"1\") is not equal to (\"2\")",
    "** BUILD FAILED **",
    "** TEST FAILED **",
]
bad = []
for line in samples:
    shown = line.lstrip("\t " + ZW)
    if not any(m in skill for m in (shown, shown.replace("3 tests", "N tests"))) and not line.startswith("**") \
       and "1 test in 1 suite" not in line and "Executed 12 tests" not in line:
        bad.append("sample not in test-frameworks: " + line)
    if not any(re.search(r, line) for r in regexes):
        bad.append("no --match keeps: " + line)
for r in regexes:
    if not any(re.search(r, l) for l in samples):
        bad.append("--match keeps no sample: " + r)
for need in ("Executed", "Test run with", "Test Case", "✘", "↳", "error:", "BUILD FAILED", "TEST FAILED"):
    if not any(need in r for r in regexes):
        bad.append("no --match for " + need)
if any(r.startswith("^") for r in regexes):
    bad.append("an anchored --match")
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "a screenshot is saved into the raw/ that evidence.sh raw prints, never one made by hand" {
  for f in "$ROOT"/agents/*-validator.md; do
    grep -qF 'evidence.sh raw <task_path>/validation-evidence/<timestamp>/' "$f" || { echo "$(basename "$f"): no evidence.sh raw"; return 1; }
    ! grep -qF 'saved into `validation-evidence/<timestamp>/raw/`' "$f" || { echo "$(basename "$f"): a raw/ made by hand"; return 1; }
  done
}

# The validator runs from the project root, where a relative validation-evidence/ has no Task.md above
# it and evidence.sh exits 2: every evidence.sh command takes its evidence dir from task_path.
@test "no evidence.sh command takes a relative validation-evidence/ argument" {
  for f in "$ROOT"/agents/*-validator.md; do
    grep -qF 'evidence.sh keep <log> <task_path>/validation-evidence/<timestamp>/' "$f" || { echo "$(basename "$f"): keep has no task_path"; return 1; }
    grep -qF 'evidence.sh keep-image <task_path>/validation-evidence/<timestamp>/raw/<image> <task_path>/validation-evidence/<timestamp>/' "$f" \
      || { echo "$(basename "$f"): keep-image has no task_path"; return 1; }
    ! grep -oE 'evidence\.sh[^`]*`' "$f" | grep -qE '(^|[ `])validation-evidence/|(^|[ `])phase-evidence/' \
      || { echo "$(basename "$f"): an evidence.sh command with a relative evidence dir"; return 1; }
  done
}

# Spec section 5: what a driver's `logs` returns and a crash log are tool output too; they go through
# `keep` and Validation.md quotes the excerpt.
@test "rule 4 keeps a device or simulator log the run quotes through evidence.sh keep" {
  for f in "$ROOT"/agents/*-validator.md; do
    r="$(grep '^4\. \*\*Full logs' "$f")"
    grep -qF "A device or simulator log the run quotes" <<<"$r" || { echo "$(basename "$f"): no device log rule"; return 1; }
    grep -qF "what a driver's \`logs\` returns, or a crash log" <<<"$r" || { echo "$(basename "$f"): no logs/crash log"; return 1; }
    grep -qF 'evidence.sh keep <file> <task_path>/validation-evidence/<timestamp>/ --name <slug>' <<<"$r" || { echo "$(basename "$f"): no keep <file> form"; return 1; }
    grep -qF 'a slug with no `/` or spaces' <<<"$r" || { echo "$(basename "$f"): no slug rule"; return 1; }
  done
}

# evidence.sh exits 2 on a ## Redact line that does not parse, on no project config and on an evidence
# dir with no task folder above it. Read as a usage error, that exit sent the validator to "A core
# script or flag that is not there" and the user to restart the session instead of fixing the config.
@test "rule 4 says an evidence.sh exit 2 about the config is a configuration error, not an older core" {
  for f in "$ROOT"/agents/*-validator.md; do
    r="$(grep '^4\. \*\*Full logs' "$f")"
    grep -qF 'An `evidence.sh` exit 2 whose message names `## Redact`, the project config or the task folder is a configuration error: the step fails with that message; it is not an older core, and "A core script or flag that is not there" does not apply.' <<<"$r" \
      || { echo "$(basename "$f"): no configuration-error rule"; return 1; }
  done
}

# A bare `evidence.sh raw` or `evidence.sh keep-image` runs from the project root, where there is none.
@test "every evidence.sh raw and keep-image command is written from the core root" {
  for f in "$ROOT"/agents/*-validator.md; do
    ! grep -oE '`[^`]*evidence\.sh (raw|keep-image)[^`]*`' "$f" | grep -vqF '`<core root>/scripts/evidence.sh ' \
      || { echo "$(basename "$f"): $(grep -oE '`[^`]*evidence\.sh (raw|keep-image)[^`]*`' "$f" | grep -vF '`<core root>/scripts/')"; return 1; }
  done
}
