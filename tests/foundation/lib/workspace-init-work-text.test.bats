#!/usr/bin/env bats
# workspace-init's text describes the Work layout the way the drivers run it: tasks.path ./Work in
# sibling or symlink mode hands setup `work` / `work_link`, a symlink target is checked before
# anything is created, and s09 fills Work/tasks or finds setup's link. The old Tasks layout stays.

setup() {
  ROOT="$(cd -- "$(dirname -- "$BATS_TEST_FILENAME")/../../.." && pwd)"
  WS="$ROOT/skills/workspace-init/SKILL.md"
  LOC="$ROOT/skills/workspace-init/locales"
}

step_row() { grep -E "^\| $1 \|" "$WS"; }

# The body of a locale key: the lines after its heading up to the next one.
locale_body() { awk -v k="## $2" '$0 == k {on = 1; next} on && /^## / {exit} on' "$LOC/$1.md"; }

# A section of SKILL.md from its heading to the next heading of the same or a higher level.
section() { awk -v h="$1" '$0 == h {on = 1; next} on && /^##+ / {exit} on' "$WS"; }

@test "the three Work keys are in both locales with {target}, and SKILL.md names each" {
  local k l body
  for k in qa_tasks_symlink_target_missing error_work_target_missing error_work_link_missing; do
    grep -qF -- "\`$k\`" "$WS" || { echo "SKILL.md never names $k"; return 1; }
    for l in en ru; do
      body="$(locale_body $l $k)"
      [ -n "$body" ] || { echo "$l.md lacks $k"; return 1; }
      grep -qF '{target}' <<<"$body" || { echo "$l.md: $k has no {target}"; return 1; }
    done
  done
}

@test "error_work_line_missing is in both locales, names - Work: and /setup, and s09 and --resume name it" {
  local l body
  for l in en ru; do
    body="$(locale_body $l error_work_line_missing)"
    [ -n "$body" ] || { echo "$l.md lacks error_work_line_missing"; return 1; }
    grep -qF -- '- Work:' <<<"$body" || { echo "$l: no - Work:"; return 1; }
    grep -qF '/setup' <<<"$body" || { echo "$l: no /setup"; return 1; }
  done
  run step_row s09_tasks
  [[ "$output" == *'`wsproj::has_work_line <root>`'*'`error_work_line_missing`, exit 4'* ]] || { echo "$output"; return 1; }
  run section '### Tasks and Docs provisioning'
  [[ "$output" == *'`wsproj::has_work_line <root>`'*'`error_work_line_missing`'*'`/setup`'*'exit 4 with nothing created'* ]] \
    || { echo "$output"; return 1; }
  run section '## --resume'
  [[ "$output" == *'`error_work_line_missing`'*'`error_work_link_missing`'*'`/setup`'* ]] || { echo "$output"; return 1; }
}

@test "SKILL.md names the Work functions, values and paths" {
  local want
  for want in '`wsproj::work_input`' '`wsproj::work_target_check' '`wsyml::tasks_name`' \
              '`work = skip`' '`- Work: /Work`' 'Work/tasks'; do
    grep -qF -- "$want" "$WS" || { echo "SKILL.md never names $want"; return 1; }
  done
}

@test "s10 scopes the committed Tasks symlink to the old layout and keeps the Work link out of git" {
  run step_row s10_meta_initial_commit
  [ -n "$output" ] || { echo "no s10 row"; return 1; }
  [[ "$output" == *'old layout'*'Tasks symlink'* ]] || { echo "$output"; return 1; }
  [[ "$output" == *'`Work` link is declared in `## Paths`'*'kept out of git'* ]] || { echo "$output"; return 1; }
}

@test "s06b re-entry (a) and s02b (1) hand setup work / work_link from wsproj::work_input" {
  local id row
  for id in 's06b_project_<app>' s02b_meta_config; do
    row="$(step_row "$id")"
    [ -n "$row" ] || { echo "no $id row"; return 1; }
    grep -qF '`directions = skip`, `work` / `work_link` from `wsproj::work_input`' <<<"$row" \
      || { echo "$id: no work / work_link beside directions = skip"; return 1; }
  done
}

@test "batch and --resume check a Work symlink target after validation and stop with exit 4" {
  local s
  for s in '## Batch flow' '## --resume'; do
    run section "$s"
    [ -n "$output" ] || { echo "no section $s"; return 1; }
    [[ "$output" == *'`wsproj::work_target_check <root>`'* ]] || { echo "$s: $output"; return 1; }
    [[ "$output" == *'`error_work_target_missing`'*'exit 4'* ]] || { echo "$s: $output"; return 1; }
  done
}

@test "--resume says setup is not re-run and /setup mends a missing Work line" {
  run section '## --resume'
  [[ "$output" == *'`error_work_link_missing`'* ]] || { echo "$output"; return 1; }
  [[ "$output" == *'`/setup`'* ]] || { echo "$output"; return 1; }
}

@test "s09 provisioning: Work sibling is done at <root>/Work/.git, a Work symlink is never made" {
  run section '### Tasks and Docs provisioning'
  [ -n "$output" ] || { echo "no provisioning section"; return 1; }
  [[ "$output" == *'`<root>/Work/.git`'* ]] || { echo "$output"; return 1; }
  [[ "$output" == *'never `ln -s`'* ]] || { echo "$output"; return 1; }
  [[ "$output" == *'`error_work_link_missing`'*'`/setup`'*'exit 4'* ]] || { echo "$output"; return 1; }
  [[ "$output" == *'contents of `tasks/`'* ]] || { echo "old layout lacks the flattened tasks/"; return 1; }
}

@test "interactive step 7 records ./Work for sibling and symlink, and path mode rejects ./Work" {
  run grep -cF '`workspace.tasks.path = ./Work`' "$WS"
  [ "$output" -ge 2 ] || { echo "sibling and symlink do not both record ./Work"; return 1; }
  grep -qF 'rejects `./Work`' "$WS" || { echo "path mode does not reject ./Work"; return 1; }
  grep -qF '`Work (symlink → ' "$WS" || { echo "the summary does not show the Work symlink"; return 1; }
}

@test "qa_tasks_mode names Work and qa_tasks_symlink_target shows a -Work target in both locales" {
  local l
  for l in en ru; do
    locale_body $l qa_tasks_mode | grep -qF 'Work' || { echo "$l: qa_tasks_mode lacks Work"; return 1; }
    locale_body $l qa_tasks_symlink_target | grep -qF -- '-Work' || { echo "$l: qa_tasks_symlink_target lacks -Work"; return 1; }
  done
}
