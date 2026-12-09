#!/usr/bin/env bats

load "$(dirname "$BATS_TEST_FILENAME")/../helpers/ws-test-helpers"

setup() {
  WS_TEST_TMPDIRS=()
}

teardown() {
  ws_cleanup_tmpdirs
}

@test "wsyml::load on minimal.yml succeeds" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/minimal.yml)'"
  [ "$status" -eq 0 ]
}

@test "wsyml::get returns workspace.name" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/minimal.yml)'; wsyml::get '.workspace.name'"
  [ "$status" -eq 0 ]
  [ "$output" = "minimal-ws" ]
}

@test "wsyml::get returns 1 when key missing" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/minimal.yml)'; wsyml::get '.nope.missing'"
  [ "$status" -eq 1 ]
}

@test "wsyml::packages echoes one name per line" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/grouped.yml)'; wsyml::packages"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "AKit" ]
  [ "${lines[1]}" = "BEngine" ]
  [ "${lines[2]}" = "CFeature" ]
}

@test "wsyml::groups echoes group names" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/grouped.yml)'; wsyml::groups"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "common" ]
  [ "${lines[1]}" = "domain" ]
}

@test "wsyml::remotes echoes remote names" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/grouped.yml)'; wsyml::remotes"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "origin" ]
  [ "${lines[1]}" = "mirror" ]
}

@test "wsyml::package_field returns archetype for a package" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/grouped.yml)'; wsyml::package_field BEngine archetype"
  [ "$status" -eq 0 ]
  [ "$output" = "engine" ]
}

@test "validate accepts grouped.yml" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/grouped.yml)' && wsyml::validate"
  [ "$status" -eq 0 ]
}

@test "validate rejects missing workspace.name" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/missing-name.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"workspace.name is required"* ]] || false
}

@test "validate rejects empty packages" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/empty-packages.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"packages must have"* ]] || false
}

@test "validate rejects duplicate package name" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/duplicate-pkg.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"duplicate package name"* ]] || false
}

@test "validate reports a duplicate package name once and checks none of its fields" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/duplicate-pkg.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [ "$(grep -c 'duplicate package name' <<<"$output")" -eq 1 ]
  [ "$(grep -c "package 'A'" <<<"$output")" -eq 0 ]
}

@test "validate rejects unknown group reference" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/bad-group-ref.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown group"* ]] || false
}

@test "validate rejects unknown deps reference" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/bad-dep-ref.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown package 'Nope'"* ]] || false
}

@test "validate rejects git remote key not in top-level remotes" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/bad-remote-key.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown remote 'gitolite'"* ]] || false
}

@test "validate rejects an app dir that is absolute or leaves the workspace" {
  local f
  for f in bad-app-dir-absolute bad-app-dir-parent; do
    run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/$f.yml)' && wsyml::validate"
    [ "$status" -eq 2 ]
    [[ "$output" == *"project.apps.ios.dir must be relative and stay inside the workspace"* ]] || false
  done
}

@test "validate rejects an app git remote not in top-level remotes" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/bad-app-git-remote.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"project.apps.ios uses unknown remote 'x'"* ]] || false
}

@test "validate rejects an app git url that is empty" {
  local yml; yml="$(ws_mktemp_dir)/w.yml"
  sed 's|git: { origin: git@x:o/app.git }|git: { origin: "" }|' "$(ws_fixture_path workspace-yml/nested-apps.yml)" > "$yml"
  run cmp -s "$yml" "$(ws_fixture_path workspace-yml/nested-apps.yml)"
  [ "$status" -ne 0 ] || { echo "the sed changed nothing; the test went vacuous"; return 1; }
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$yml' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"project.apps.ios has empty git URL for remote 'origin'"* ]] || { echo "$output"; return 1; }
}

@test "validate accepts an app with dir and git" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/nested-apps.yml)' && wsyml::validate"
  [ "$status" -eq 0 ]
}

@test "validate rejects bad archetype" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/bad-archetype.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"invalid archetype 'widget'"* ]] || false
}

@test "validate rejects non-semver version" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/bad-version.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"invalid version 'v1'"* ]] || false
}

@test "validate enforces archetype rules, with allowed_deps as exceptions" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/disallowed-deps.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"package 'C' (engine) may not depend on 'F' (feature); list 'F' in allowed_deps to allow it"* ]] || return 1
  [[ "$output" == *"package 'E' allowed_deps entry 'library' is not a package"* ]] || return 1
  [[ "$output" != *"package 'B'"* ]] || return 1
  [[ "$output" != *"package 'D'"* ]] || return 1
  [[ "$output" == *"2 error(s)."* ]] || false
}

@test "every archetype's default rule is what ARCHETYPE_RULES.md tabulates" {
  local lib="$(ws_lib_path workspace-archetypes.zsh)" doc="$(ws_repo_root)/templates/workspace/sections/ARCHETYPE_RULES.md"
  local a allowed row
  for a in api-contract engine library feature; do
    allowed="$(zsh -c "source '$lib'; wsarch::default_allowed $a")"
    row="$(grep -E "^\| $a \|" "$doc")"
    [ -n "$row" ] || { echo "no row for $a"; return 1; }
    for d in $allowed; do
      awk -F'|' '{print $4}' <<<"$row" | grep -qw -- "$d" || { echo "$a: '$d' allowed by code, not by the table"; return 1; }
    done
  done
}

@test "validate rejects tasks.path that is absolute" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/tasks-absolute-path.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"tasks.path must be relative to the workspace root"* ]] || false
}

@test "validate rejects tasks.enabled that is not a boolean" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/tasks-bad-enabled.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"tasks.enabled must be boolean"* ]] || false
}

@test "validate accepts tasks.enabled: false" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/tasks-disabled.yml)' && wsyml::validate"
  [ "$status" -eq 0 ]
}

@test "validate rejects tasks.mode that is not sibling|path|symlink" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/tasks-bad-mode.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"tasks.mode must be one of sibling|path|symlink"* ]] || false
}

@test "validate rejects tasks.mode=symlink without symlink_target" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/tasks-symlink-no-target.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"tasks.mode=symlink requires non-empty tasks.symlink_target"* ]] || false
}

@test "validate rejects docs.path that is absolute" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/docs-absolute-path.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"docs.path must be relative to the workspace root"* ]] || false
}

@test "validate rejects docs.mode that is not sibling|path|symlink" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/docs-bad-mode.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"docs.mode must be one of sibling|path|symlink"* ]] || false
}

@test "validate rejects docs.mode=symlink without symlink_target" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/docs-symlink-no-target.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"docs.mode=symlink requires non-empty docs.symlink_target"* ]] || false
}

@test "validate accepts docs.enabled: false" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/docs-disabled.yml)' && wsyml::validate"
  [ "$status" -eq 0 ]
}

@test "validate accepts tasks + docs in symlink mode with targets" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/tasks-docs-symlink.yml)' && wsyml::validate"
  [ "$status" -eq 0 ]
}

_wsyml_run() { # <yml> <expr>
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$1' && $2"
}

@test "tasks_layout: ./Work, Work and Work/ in sibling and symlink are work" {
  local mode p yml
  for mode in sibling symlink; do
    for p in ./Work Work Work/ ./Work/; do
      local d; d="$(ws_mktemp_dir)"
      printf 'workspace:\n  name: W\n  tasks:\n    mode: %s\n    path: %s\n    symlink_target: ../myapp-work\nremotes: [origin]\npackages:\n  - { name: A, archetype: api-contract, git: {origin: x}, version: 0.1.0 }\n' "$mode" "$p" > "$d/w.yml"
      _wsyml_run "$d/w.yml" "wsyml::tasks_layout"
      [ "$status" -eq 0 ]
      [ "$output" = "work" ] || { echo "mode=$mode path=$p got '$output'"; false; }
    done
  done
}

@test "tasks_layout: no tasks block, ./Tasks, path mode, enabled false are legacy" {
  local d; d="$(ws_mktemp_dir)"
  printf 'workspace:\n  name: W\n  tasks:\n    mode: path\n    path: ./tasks-repo\nremotes: [origin]\npackages:\n  - { name: A, archetype: api-contract, git: {origin: x}, version: 0.1.0 }\n' > "$d/path.yml"
  printf 'workspace:\n  name: W\n  tasks:\n    enabled: false\n    mode: sibling\n    path: ./Work\nremotes: [origin]\npackages:\n  - { name: A, archetype: api-contract, git: {origin: x}, version: 0.1.0 }\n' > "$d/off.yml"
  local f
  for f in "$(ws_fixture_path workspace-yml/grouped.yml)" "$(ws_fixture_path workspace-yml/tasks-docs-symlink.yml)" "$d/path.yml" "$d/off.yml"; do
    _wsyml_run "$f" "wsyml::tasks_layout"
    [ "$status" -eq 0 ]
    [ "$output" = "legacy" ] || { echo "$f got '$output'"; false; }
  done
}

@test "tasks_name: Work, Tasks, and the basename in path mode" {
  _wsyml_run "$(ws_fixture_path workspace-yml/tasks-work-symlink.yml)" "wsyml::tasks_name"
  [ "$status" -eq 0 ]
  [ "$output" = "Work" ]
  _wsyml_run "$(ws_fixture_path workspace-yml/grouped.yml)" "wsyml::tasks_name"
  [ "$status" -eq 0 ]
  [ "$output" = "Tasks" ]
  local d; d="$(ws_mktemp_dir)"
  printf 'workspace:\n  name: W\n  tasks:\n    mode: path\n    path: ./x/tasks-repo/\nremotes: [origin]\npackages:\n  - { name: A, archetype: api-contract, git: {origin: x}, version: 0.1.0 }\n' > "$d/path.yml"
  _wsyml_run "$d/path.yml" "wsyml::tasks_name"
  [ "$status" -eq 0 ]
  [ "$output" = "tasks-repo" ]
}

@test "validate rejects path mode at ./Work" {
  _wsyml_run "$(ws_fixture_path workspace-yml/tasks-work-path-bad.yml)" "wsyml::validate"
  [ "$status" -ne 0 ]
  [[ "$output" == *"tasks.path ./Work is the sibling layout; use mode: sibling"* ]] || false
}

@test "validate rejects a symlink named other than Work or Tasks" {
  _wsyml_run "$(ws_fixture_path workspace-yml/tasks-symlink-bad-name.yml)" "wsyml::validate"
  [ "$status" -ne 0 ]
  [[ "$output" == *"names the link: Work or Tasks"* ]] || false
  [[ "$output" == *"got './Stuff'"* ]] || false
}

@test "validate accepts the Work fixtures" {
  local f
  for f in tasks-work-sibling.yml tasks-work-symlink.yml; do
    _wsyml_run "$(ws_fixture_path workspace-yml/$f)" "wsyml::validate"
    [ "$status" -eq 0 ] || { echo "$f: $output"; false; }
  done
}

@test "an example_app key left in an old workspace.yml is ignored" {
  local d="$(ws_mktemp_dir)"
  cat > "$d/ws.yml" <<'YML'
workspace: { name: old }
remotes: [origin]
packages:
  - { name: A, archetype: library, git: {origin: x}, version: 0.1.0, example_app: true }
YML
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$d/ws.yml' && wsyml::validate"
  [ "$status" -eq 0 ]
}

@test "nothing but this test names the Example/ keys" {
  local root="$(ws_repo_root)"
  hits="$(cd "$root" && grep -rlE --exclude-dir=.git --exclude-dir=.superpowers 'example_app|example_platform|qa_pkg_example' . || true)"
  grep -qF 'workspace-yml-parser.test.bats' <<<"$hits" || { echo "the scan did not reach this file"; return 1; }
  rest="$(grep -vF 'workspace-yml-parser.test.bats' <<<"$hits" || true)"
  [ -z "$rest" ] || { echo "$rest"; return 1; }
}

@test "validate rejects malformed git_author" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/bad-author.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"git_author"* ]] || false
}

@test "validate accepts with-project-full.yml" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/with-project-full.yml)' && wsyml::validate"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "validate rejects bad app key (watchos)" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/with-project-bad-app-key.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"apps.watchos rejected (MVP supports ios|macos only)"* ]] || false
}

@test "validate rejects repo-package collision" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/with-project-repo-pkg-collision.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"repo name 'CoreKit' collides with package name 'CoreKit'"* ]] || false
}

@test "validate rejects duplicate repo names across apps" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/with-project-duplicate-repos.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"duplicate repo name 'MyApp' in project.apps"* ]] || false
}

@test "validate rejects bad stack.di" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/with-project-bad-stack-di.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"stack.di 'nonexistent'"* ]] || false
}

@test "validate accepts stack.architecture mvi" {
  local tmp="$(ws_mktemp_dir)/mvi.yml"
  cat > "$tmp" <<'EOF'
workspace:
  name: MviWS
remotes: [origin]
project:
  name: MviApp
  apps:
    ios:
      repo: MviApp-iOS
      stack:
        architecture: mvi
packages:
  - name: A
    archetype: api-contract
    git: { origin: git@github.com:user/A.git }
    version: 0.1.0
EOF
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$tmp' && wsyml::validate"
  [ "$status" -eq 0 ]
}

@test "validate rejects a stack.architecture no flag spells" {
  local tmp="$(ws_mktemp_dir)/router.yml"
  cat > "$tmp" <<'EOF'
workspace:
  name: RouterWS
remotes: [origin]
project:
  name: RouterApp
  apps:
    ios:
      repo: RouterApp-iOS
      stack:
        architecture: mvvm-router
packages:
  - name: A
    archetype: api-contract
    git: { origin: git@github.com:user/A.git }
    version: 0.1.0
EOF
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$tmp' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"stack.architecture 'mvvm-router'"* ]] || false
}

@test "validate rejects bad stack.min_platforms.ios (non-semver)" {
  local tmp="$(ws_mktemp_dir)/bad-min.yml"
  cat > "$tmp" <<'EOF'
workspace:
  name: BadMin
remotes: [origin]
project:
  name: BadMinApp
  apps:
    ios:
      repo: BadMin-iOS
      stack:
        min_platforms:
          ios: vBadVersion
packages:
  - name: A
    archetype: api-contract
    git: { origin: git@github.com:user/A.git }
    version: 0.1.0
EOF
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$tmp' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"min_platforms.ios 'vBadVersion'"* ]] || false
}

@test "validate accepts with-project-shortform.yml (string-form apps.<platform>)" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/with-project-shortform.yml)' && wsyml::validate"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "validate accepts with-project-mixed.yml (full + empty stack mix)" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/with-project-mixed.yml)' && wsyml::validate"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "validate accepts with-project-partial-stack.yml (single stack field set)" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/with-project-partial-stack.yml)' && wsyml::validate"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "wsarch::boundary_text returns text for engine" {
  run zsh -c "source '$(ws_lib_path workspace-archetypes.zsh)'; wsarch::boundary_text engine"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Engine package"* ]] || false
}

@test "wsarch::boundary_text errors on unknown archetype" {
  run zsh -c "source '$(ws_lib_path workspace-archetypes.zsh)'; wsarch::boundary_text widget"
  [ "$status" -eq 4 ]
}

@test "validate rejects toolkit.lang that is not en|ru" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/toolkit-bad-lang.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"toolkit.lang must be one of en|ru; got 'de'"* ]] || false
}

@test "validate rejects toolkit.mode that is not manual|auto" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/toolkit-bad-mode.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"toolkit.mode must be one of manual|auto; got 'semi'"* ]] || false
}

@test "validate rejects toolkit.progress that is not quiet|normal|live" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/toolkit-bad-progress.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"toolkit.progress must be one of quiet|normal|live; got 'verbose'"* ]] || false
}

@test "validate accepts a toolkit block that sets only some keys" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/toolkit-ru.yml)' && wsyml::validate"
  [ "$status" -eq 0 ]
}

@test "wsyml::toolkit prints the defaults when the block is absent" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/minimal.yml)' && print -r -- \$(wsyml::toolkit lang) \$(wsyml::toolkit mode) \$(wsyml::toolkit progress)"
  [ "$status" -eq 0 ]
  [ "$output" = "en manual normal" ]
}

@test "wsyml::toolkit prints what the yml sets and defaults the rest" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/toolkit-ru.yml)' && print -r -- \$(wsyml::toolkit lang) \$(wsyml::toolkit mode) \$(wsyml::toolkit progress)"
  [ "$status" -eq 0 ]
  [ "$output" = "ru manual normal" ]
}

@test "wsyml::toolkit rejects a key it does not know" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/minimal.yml)' && wsyml::toolkit colour"
  [ "$status" -eq 4 ]
  [[ "$output" == *"unknown key 'colour'"* ]] || false
}

@test "validate rejects a defaults.platforms key it does not support and a version that is not semver" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/bad-defaults-platforms.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"defaults.platforms.watchos rejected"* ]] || false
  [[ "$output" == *"defaults.platforms.ios 'seventeen' must match semver"* ]] || false
}

@test "validate rejects a defaults.tests value outside the accepted tokens" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/bad-defaults-tests.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"defaults.tests 'spock' must be swift-testing|xctest|quick-nimble"* ]] || false

  # A glob is not a token: membership is compared literally, so `*` must not pass as a member.
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/bad-defaults-tests-glob.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"defaults.tests '*' must be swift-testing|xctest|quick-nimble"* ]] || false
}

@test "validate rejects an app stack.tests outside the accepted tokens" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/bad-app-stack-tests.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"project.apps.ios.stack.tests 'spock' must be swift-testing|xctest|quick-nimble"* ]] || false
}

@test "validate rejects a defaults.platforms that is not a map" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/bad-defaults-platforms-scalar.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"defaults.platforms must be a map of ios/macos to a version"* ]] || false
}

@test "validate rejects a defaults.platforms that is an empty map" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/bad-defaults-platforms-empty.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"defaults.platforms must have at least one entry"* ]] || false
}

@test "validate rejects an external dep's unquoted-float version, an unknown requirement key, and a two-key map" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/bad-external-dep-version.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"external dep https://example.com/one.git version '1.0' must match M.m.p"* ]] || return 1
  [[ "$output" == *"external dep https://example.com/two.git version key 'range' must be one of from|exact|branch|revision"* ]] || return 1
  [[ "$output" == *"external dep https://example.com/three.git version must have exactly one key (from|exact|branch|revision)"* ]] || return 1
}

@test "validate accepts external_deps with all four requirement kinds, a URL-only map, and a bare URL string" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/pkg-manifest.yml)' && wsyml::validate"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "validate accepts a workspace that declares platforms and tests, and one that declares neither" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/minimal.yml)' && wsyml::validate"
  [ "$status" -eq 0 ]
}

@test "the parser accepts exactly the tokens of the canonical table" {
  local skill="$(ws_repo_root)/skills/test-frameworks/SKILL.md"
  local tokens accepted
  tokens="$(awk -F'|' '$0 ~ /^\| `[a-z][a-z+-]*` \|/ { gsub(/[` ]/, "", $2); print $2 }' "$skill" | sort -u)"
  accepted="$(zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; print -l \$WSYML_TESTS_KINDS" | sort -u)"
  [ -n "$tokens" ] || { echo "no token table in the skill"; return 1; }
  [ "$tokens" = "$accepted" ] || {
    echo "the table and the parser disagree:"
    diff <(printf '%s\n' "$tokens") <(printf '%s\n' "$accepted")
    return 1
  }
}

@test "validate accepts zero packages when project.apps declares an app" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/with-project-zero-packages.yml)' && wsyml::validate"
  [ "$status" -eq 0 ]
}

@test "validate rejects an empty git URL and only that one" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/empty-git-url.yml)' && wsyml::validate"
  [ "$status" -eq 2 ]
  [[ "$output" == *"package 'A' has empty git URL for remote 'origin'"* ]] || return 1
  [[ "$output" != *"package 'B'"* ]] || return 1
  [[ "$output" == *"1 error(s)."* ]] || false
}

# The skeleton with its example keys switched on: prose lines (##) dropped, example lines (#) uncommented.
skeleton_live() {
  sed -e '/^[[:space:]]*## /d' -e '/^[[:space:]]*##$/d' \
      -e 's/^\([[:space:]]*\)# /\1/' -e 's/PLACEHOLDER_WS_NAME/Skel/' \
      "$(ws_repo_root)/templates/workspace/workspace-yml-skeleton.yml"
}

@test "the skeleton with its examples switched on is a valid workspace.yml" {
  local d="$(ws_mktemp_dir)"
  skeleton_live > "$d/ws.yml"
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$d/ws.yml' && wsyml::validate"
  [ "$status" -eq 0 ] || { cat "$d/ws.yml"; return 1; }
}

@test "the skeleton names every key the parser reads" {
  local s="$(ws_repo_root)/templates/workspace/workspace-yml-skeleton.yml" k
  for k in package_groups group allowed_deps external_deps project apps repo stack ui_framework di \
           architecture async tests min_platforms; do
    grep -qE "(^|[[:space:]#])$k:" "$s" || { echo "the skeleton never shows $k"; return 1; }
  done
}

@test "no template or lib speaks of a workspace-parent: the meta repo is the workspace root" {
  run grep -rIn -i 'workspace[- ]parent' "$(ws_repo_root)/templates"
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
}

@test "validate accepts a package with no remote, either git: {} or no git, and an app repo named My_App" {
  run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load '$(ws_fixture_path workspace-yml/package-no-remote.yml)' && wsyml::validate"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "a package with no remote is a url-less repos line, and the url check says it has none" {
  run zsh -c "for f in workspace-yml-parser workspace-docs workspace-package; do source '$(ws_repo_root)/templates/workspace/lib/'\$f.zsh; done
    wsyml::load '$(ws_fixture_path workspace-yml/package-no-remote.yml)' || exit 9
    wsdocs::repos; wspkg::url_matches_name A; print \"A=\$?\"; wspkg::url_matches_name B; print \"B=\$?\""
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  local tab=$'\t'
  [ "$output" = "My_App${tab}
packages/A${tab}
packages/B${tab}
packages/C${tab}git@x:C.git
A=2
B=2" ] || { echo "$output"; return 1; }
}

@test "validate rejects an app repo name that does not start with a letter or holds a slash" {
  local repo
  for repo in _IOS 'a/b'; do
    run zsh -c "source '$(ws_lib_path workspace-yml-parser.zsh)'; wsyml::load <(print -r -- 'workspace: { name: eg }
remotes: [origin]
project: { name: eg, apps: { ios: { repo: \"$repo\" } } }') && wsyml::validate"
    [ "$status" -eq 2 ] || { echo "$repo: $output"; return 1; }
    [[ "$output" == *"must match [A-Za-z][A-Za-z0-9._-]*"* ]] || { echo "$repo: $output"; return 1; }
  done
}
