#!/usr/bin/env bats
# Coverage for the workspace.tasks / workspace.docs mode matrix (sibling / path / symlink)
# plus preservation of pre-existing Docs symlinks across rerun.
load "$(dirname "$BATS_TEST_FILENAME")/../helpers/ws-test-helpers"

setup() { WS_TEST_TMPDIRS=(); }
teardown() { ws_cleanup_tmpdirs; }

@test "ws-init-driver provisions Docs/ sibling repo by default (no docs block in yml)" {
  local root="$(ws_mktemp_dir)"
  run "$(ws_repo_root)/tests/foundation/helpers/ws-init-driver.zsh" \
    "$(ws_fixture_path workspace-yml/grouped.yml)" "$root"
  [ "$status" -eq 0 ]
  [ -d "$root/Docs" ]
  [ -d "$root/Docs/.git" ]
  [ -f "$root/Docs/README.md" ]
  [ -d "$root/Tasks" ]
  [ -d "$root/Tasks/.git" ]
}

@test "ws-init-driver provisions Tasks/ + Docs/ as symlinks when mode=symlink" {
  local root="$(ws_mktemp_dir)"
  # Create the external targets the symlinks should point at.
  mkdir -p "$root/external-tasks" "$root/external-docs"
  touch "$root/external-tasks/.keep" "$root/external-docs/.keep"

  # Render a workspace.yml that uses absolute symlink targets.
  local yml="$root/workspace.yml"
  cat > "$yml" <<EOF
workspace:
  name: symlink-ws
  tasks:
    enabled: true
    mode: symlink
    symlink_target: $root/external-tasks
  docs:
    enabled: true
    mode: symlink
    symlink_target: $root/external-docs
remotes: [origin]
packages:
  - { name: A, archetype: api-contract, git: {origin: x}, version: 0.1.0 }
EOF
  run "$(ws_repo_root)/tests/foundation/helpers/ws-init-driver.zsh" "$yml" "$root"
  [ "$status" -eq 0 ]
  [ -L "$root/Tasks" ]
  [ -L "$root/Docs" ]
  [ ! -d "$root/Tasks/.git" ]
  [ ! -d "$root/Docs/.git" ]
  # Symlinks resolve to the prepared external targets.
  # `[ ]`, not `[[ ]]`: a failing `[[ ]]` anywhere but a test's last line does not
  # trip bats' set -e, so the first of these two asserted nothing.
  run readlink "$root/Tasks"
  [ "$status" -eq 0 ]
  [ "$output" = "$root/external-tasks" ]
  run readlink "$root/Docs"
  [ "$status" -eq 0 ]
  [ "$output" = "$root/external-docs" ]
}

@test "ws-init-driver preserves a pre-existing Docs symlink (does not overwrite)" {
  local root="$(ws_mktemp_dir)"
  mkdir -p "$root/manual-docs"
  ln -s "$root/manual-docs" "$root/Docs"
  run "$(ws_repo_root)/tests/foundation/helpers/ws-init-driver.zsh" \
    "$(ws_fixture_path workspace-yml/grouped.yml)" "$root"
  [ "$status" -eq 0 ]
  # Symlink still in place; the driver did NOT mkdir + git init on top of it.
  [ -L "$root/Docs" ]
  [ ! -d "$root/Docs/.git" ]
  run readlink "$root/Docs"
  [ "$status" -eq 0 ]
  [[ "$output" == "$root/manual-docs" ]] || false
}

@test "ws-init-driver honors docs.enabled=false" {
  local root="$(ws_mktemp_dir)"
  local yml="$root/workspace.yml"
  cat > "$yml" <<'EOF'
workspace:
  name: nodocs-ws
  docs:
    enabled: false
remotes: [origin]
packages:
  - { name: A, archetype: api-contract, git: {origin: x}, version: 0.1.0 }
EOF
  run "$(ws_repo_root)/tests/foundation/helpers/ws-init-driver.zsh" "$yml" "$root"
  [ "$status" -eq 0 ]
  [ ! -e "$root/Docs" ]
  [ -d "$root/Tasks" ]
}

@test "a relative symlink target counts from the root, and the link is committed with the meta repo" {
  local base="$(ws_mktemp_dir)"
  local root="$base/a/b"
  mkdir -p "$base/ext-tasks" "$root"
  touch "$base/ext-tasks/.keep"
  local yml="$base/workspace.yml"
  cat > "$yml" <<'YML'
workspace:
  name: rel-link
  tasks: { enabled: true, mode: symlink, symlink_target: ../../ext-tasks }
  docs: { enabled: false }
remotes: [origin]
packages:
  - { name: A, archetype: api-contract, git: {origin: x}, version: 0.1.0 }
YML
  run "$(ws_repo_root)/tests/foundation/helpers/ws-init-driver.zsh" "$yml" "$root"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  run readlink "$root/Tasks"
  [ "$output" = ../../ext-tasks ]
  [ -f "$root/Tasks/.keep" ]
  run git -C "$root" ls-files Tasks
  [ "$output" = Tasks ] || { echo "$output"; return 1; }
  run git -C "$root" status --porcelain
  [ -z "$output" ] || { echo "$output"; return 1; }
}

@test "a Tasks repo in path mode sits at its path under the root and is ignored by the meta repo" {
  local root="$(ws_mktemp_dir)"
  local yml="$(ws_mktemp_dir)/workspace.yml"
  cat > "$yml" <<'YML'
workspace:
  name: path-ws
  tasks: { enabled: true, mode: path, path: ./work/Tasks }
remotes: [origin]
packages:
  - { name: A, archetype: api-contract, git: {origin: x}, version: 0.1.0 }
YML
  run "$(ws_repo_root)/tests/foundation/helpers/ws-init-driver.zsh" "$yml" "$root"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -d "$root/work/Tasks/.git" ]
  grep -Fxq -- '/work/Tasks' "$root/.gitignore"
  grep -Fxq -- '- Roots: /work/Tasks' "$root/SPINE.md"
  run git -C "$root" status --porcelain
  [ -z "$output" ] || { echo "$output"; return 1; }
}

# The Work layout: the toolkit's work-root.sh writes the `- Work:` line, the link and the ignore line,
# so these tests run the real one from the spine-toolkit checkout beside this repo.
work_core() {
  # shellcheck source=/dev/null
  . "$(ws_repo_root)/scripts/lib/dev-conf.sh"
  dev_toolkit_core
}

@test "a Work sibling is its own repo with tasks/ inside, declared and ignored" {
  local core="$(work_core)"
  [ -x "$core/scripts/work-root.sh" ] || skip "no spine-toolkit checkout beside this one"
  local root="$(ws_mktemp_dir)/ws"
  run "$(ws_repo_root)/tests/foundation/helpers/ws-init-driver.zsh" \
    "$(ws_fixture_path workspace-yml/tasks-work-sibling.yml)" "$root"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -d "$root/Work/.git" ]
  [ -f "$root/Work/tasks/TODO/.gitkeep" ]
  [ -f "$root/Work/tasks/ACTIVE/.gitkeep" ]
  [ -f "$root/Work/tasks/DONE/.gitkeep" ]
  [ -f "$root/Work/README.md" ]
  [ ! -e "$root/Work/TODO" ]
  [ ! -e "$root/Tasks" ]
  grep -qx -- '- Work: /Work' "$root/SPINE.md"
  [ "$(grep -cx '/Work' "$root/.gitignore")" -eq 1 ]
  run git -C "$root" status --porcelain
  [ -z "$output" ] || { echo "$output"; return 1; }
  run git -C "$root/Work" rev-parse -q --verify HEAD
  [ "$status" -eq 0 ]
  run "$core/scripts/work-root.sh" check "$root"
  [ "$status" -eq 0 ]
  [ "$output" = none ] || { echo "$output"; return 1; }
  run bash -c 'cd "$1" && "$2/scripts/resolve-settings.sh" tasks-layout' _ "$root" "$core"
  [ "$status" -eq 0 ]
  [ "$output" = work ] || { echo "$output"; return 1; }
}

@test "a Work symlink to an existing repo is declared and ignored" {
  local core="$(work_core)"
  [ -x "$core/scripts/work-root.sh" ] || skip "no spine-toolkit checkout beside this one"
  local base="$(ws_mktemp_dir)"
  local root="$base/ws"
  mkdir -p "$base/myapp-work/tasks/TODO"
  git -C "$base/myapp-work" init -q
  run bash -c 'cd / && "$1" "$2" "$3"' _ "$(ws_repo_root)/tests/foundation/helpers/ws-init-driver.zsh" \
    "$(ws_fixture_path workspace-yml/tasks-work-symlink.yml)" "$root"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -L "$root/Work" ]
  run readlink "$root/Work"
  [ "$output" = ../myapp-work ] || { echo "$output"; return 1; }
  grep -qx -- '- Work: /Work -> ../myapp-work' "$root/SPINE.md"
  [ "$(grep -cx '/Work' "$root/.gitignore")" -eq 1 ]
  run "$core/scripts/work-root.sh" check "$root"
  [ "$status" -eq 0 ]
  [ "$output" = ok ] || { echo "$output"; return 1; }
  run git -C "$root" status --porcelain
  [ -z "$output" ] || { echo "$output"; return 1; }
}

@test "a Work symlink with no target stops with 4 and touches nothing" {
  local root="$(ws_mktemp_dir)/ws"
  run env SPINE_TOOLKIT_CORE=/nonexistent "$(ws_repo_root)/tests/foundation/helpers/ws-init-driver.zsh" \
    "$(ws_fixture_path workspace-yml/tasks-work-symlink.yml)" "$root"
  [ "$status" -eq 4 ] || { echo "$output"; return 1; }
  [[ "$output" == *"no task repository at ../myapp-work"* ]] || { echo "$output"; return 1; }
  [ ! -e "$root" ] || { ls -A "$root"; return 1; }
}

@test "a resume to a Work sibling setup never declared stops with 4 before making Work" {
  local core="$(work_core)"
  [ -x "$core/scripts/work-root.sh" ] || skip "no spine-toolkit checkout beside this one"
  local yml="$(ws_fixture_path workspace-yml/tasks-work-sibling.yml)"
  local root="$(ws_mktemp_dir)/ws"
  local driver="$(ws_repo_root)/tests/foundation/helpers/ws-init-driver.zsh"
  WS_DRIVER_STOP_AT=s09_tasks run "$driver" "$yml" "$root"
  [ "$status" -eq 75 ] || { echo "$output"; return 1; }
  grep -qx -- '- Work: /Work' "$root/SPINE.md"
  # an interrupted setup: the line is not there, and neither is the ignored folder
  grep -vx -- '- Work: /Work' "$root/SPINE.md" > "$root/SPINE.md.new"
  mv "$root/SPINE.md.new" "$root/SPINE.md"
  rm -rf "$root/Work"
  run "$driver" "$yml" "$root"
  [ "$status" -eq 4 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Work line missing"* ]] || { echo "$output"; return 1; }
  [ ! -e "$root/Work" ]
  run git -C "$root" rev-parse -q --verify HEAD
  [ "$status" -ne 0 ] || { echo "the meta repo was committed"; return 1; }
}

@test "a resume to a Work symlink whose link is gone stops with 4" {
  local core="$(work_core)"
  [ -x "$core/scripts/work-root.sh" ] || skip "no spine-toolkit checkout beside this one"
  local base="$(ws_mktemp_dir)"
  local root="$base/ws"
  local driver="$(ws_repo_root)/tests/foundation/helpers/ws-init-driver.zsh"
  local yml="$(ws_fixture_path workspace-yml/tasks-work-symlink.yml)"
  mkdir -p "$base/myapp-work/tasks/TODO"
  git -C "$base/myapp-work" init -q
  WS_DRIVER_STOP_AT=s09_tasks run bash -c 'cd / && "$1" "$2" "$3"' _ "$driver" "$yml" "$root"
  [ "$status" -eq 75 ] || { echo "$output"; return 1; }
  [ -L "$root/Work" ]
  rm "$root/Work"
  run bash -c 'cd / && "$1" "$2" "$3"' _ "$driver" "$yml" "$root"
  [ "$status" -eq 4 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Work link missing"* ]] || { echo "$output"; return 1; }
  [ ! -e "$root/Work" ] && [ ! -L "$root/Work" ]
  run git -C "$root" rev-parse -q --verify HEAD
  [ "$status" -ne 0 ] || { echo "the meta repo was committed"; return 1; }
}

@test "a second pass over a finished Work workspace changes nothing" {
  local core="$(work_core)"
  [ -x "$core/scripts/work-root.sh" ] || skip "no spine-toolkit checkout beside this one"
  local yml="$(ws_fixture_path workspace-yml/tasks-work-sibling.yml)"
  local root="$(ws_mktemp_dir)/ws"
  local driver="$(ws_repo_root)/tests/foundation/helpers/ws-init-driver.zsh"
  run "$driver" "$yml" "$root"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  local head config ignore
  head="$(git -C "$root/Work" rev-parse HEAD)"
  config="$(cat "$root/SPINE.md")"
  ignore="$(cat "$root/.gitignore")"
  printf '%s\n' s01_meta_dir s02_meta_files s03_meta_git s04_meta_yml s05_groups s06_pkg_A \
    s02b_meta_config s07_regen s09b_docs s10_meta_initial_commit s10c_docs_initial_commit \
    s11_pkg_initial_commit_A > "$root/.workspace-init.state"
  run "$driver" "$yml" "$root"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(git -C "$root/Work" rev-parse HEAD)" = "$head" ]
  [ "$(cat "$root/SPINE.md")" = "$config" ]
  [ "$(cat "$root/.gitignore")" = "$ignore" ]
}

@test "an old workspace.yml keeps the Tasks layout" {
  local root="$(ws_mktemp_dir)"
  run env SPINE_TOOLKIT_CORE=/nonexistent "$(ws_repo_root)/tests/foundation/helpers/ws-init-driver.zsh" \
    "$(ws_fixture_path workspace-yml/grouped.yml)" "$root"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -d "$root/Tasks/TODO" ]
  [ -d "$root/Tasks/ACTIVE" ]
  [ -d "$root/Tasks/DONE" ]
  [ ! -e "$root/Tasks/tasks" ]
  [ -f "$root/Tasks/README.md" ]
  run grep -q '^- Work:' "$root/SPINE.md"
  [ "$status" -eq 1 ]
  grep -Fxq -- '- Roots: /Tasks' "$root/SPINE.md"
  grep -Fxq -- '/Tasks' "$root/.gitignore"
  run yq -p=json -o=tsv '.folders[] | select(.name == "Tasks") | .path' "$root/GroupedWS.code-workspace"
  [ "$output" = Tasks ] || { echo "$output"; return 1; }
}
