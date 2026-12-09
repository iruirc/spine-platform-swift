#!/usr/bin/env bats
# The branches the golden workspace of workspace-docs-regen.test.bats does not reach: apps, ungrouped
# packages, switched-off workspace files, Tasks/Docs modes, and public declarations beyond the stub.
load "$(dirname "$BATS_TEST_FILENAME")/../helpers/ws-test-helpers"

setup() { WS_TEST_TMPDIRS=(); }
teardown() { ws_cleanup_tmpdirs; }

# Usage: docs <yml> <zsh commands>
docs() {
  local lib; lib="$(ws_repo_root)/templates/workspace/lib"
  zsh -c "for f in workspace-yml-parser workspace-doc-markers workspace-archetypes workspace-docs; do source '$lib/'\$f.zsh; done
    wsyml::load '$1' || exit 9
    $2"
}

@test "apps: the long and the short form, ios before macos" {
  run docs "$(ws_fixture_path workspace-yml/with-project-full.yml)" 'wsdocs::apps'
  [ "$output" = $'ios FullApp-iOS\nmacos FullApp-macOS' ]
  run docs "$(ws_fixture_path workspace-yml/with-project-shortform.yml)" 'wsdocs::apps'
  [ "$output" = 'ios ShortApp-iOS' ]
}

@test "app_dir: the repo under its dir, normalized, default at the root, undeclared key fails" {
  run docs "$(ws_fixture_path workspace-yml/nested-apps.yml)" 'wsdocs::app_dir ios'
  [ "$output" = 'projects/App' ]
  run docs "$(ws_fixture_path workspace-yml/with-project-minimal.yml)" 'wsdocs::app_dir ios'
  [ "$output" = 'SimpleApp-iOS' ]
  run docs "$(ws_fixture_path workspace-yml/with-project-shortform.yml)" 'wsdocs::app_dir ios'
  [ "$output" = 'ShortApp-iOS' ]
  run docs "$(ws_fixture_path workspace-yml/with-project-minimal.yml)" 'wsdocs::app_dir macos'
  [ "$status" -eq 2 ]
}

@test "app_dir: ./projects/, projects/ and . normalize without a leading ./ or trailing /" {
  local d f want
  f="$(mktemp -d)"; WS_TEST_TMPDIRS+=("$f")
  for d in './projects/' 'projects' 'projects/' '.' './' './a/b/'; do
    sed "s|dir: projects/|dir: $d|" "$(ws_fixture_path workspace-yml/nested-apps.yml)" > "$f/w.yml"
    run docs "$f/w.yml" 'wsdocs::app_dir ios'
    case "$d" in
      .|./) want='App' ;;
      ./a/b/) want='a/b/App' ;;
      *) want='projects/App' ;;
    esac
    [ "$output" = "$want" ] || { echo "dir '$d': want '$want', got '$output'"; return 1; }
  done
}

@test "app_url: the url of the first remote, empty when the app has no git" {
  run docs "$(ws_fixture_path workspace-yml/nested-apps.yml)" 'wsdocs::app_url ios'
  [ "$status" -eq 0 ]
  [ "$output" = 'git@x:o/app.git' ]
  run docs "$(ws_fixture_path workspace-yml/with-project-minimal.yml)" 'wsdocs::app_url ios'
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "an ungrouped package lives under packages/ and sits in the — row" {
  run docs "$(ws_fixture_path workspace-yml/minimal.yml)" 'wsdocs::pkg_dir OnePkg; wsdocs::layers; wsdocs::pkg_meta OnePkg'
  [ "$output" = "packages/OnePkg
| Group | api-contract | engine | library | feature |
|---|---|---|---|---|
| — | OnePkg | — | — | — |
**Archetype**: api-contract
**Group**: —
**Workspace**: minimal-ws (../..)
**Archetype rule exceptions**: —
**External deps**: —
**Version**: 0.1.0" ] || { echo "$output"; return 1; }
}

@test "apps get a project ref and a folder; the clone block is the four lines of a fresh checkout" {
  local yml="$(ws_fixture_path workspace-yml/with-project-full.yml)"
  run docs "$yml" 'wsdocs::clone'
  [ "$output" = '```bash
git clone <meta-repo-url> FullProj
cd FullProj
./bootstrap.sh
open FullProj.xcworkspace
```' ] || { echo "$output"; return 1; }
  run docs "$yml" 'wsdocs::xcworkspace'
  [ "$output" = '<?xml version="1.0" encoding="UTF-8"?>
<Workspace
   version = "1.0">
<!-- WORKSPACE_PROJECT_REFS_BEGIN -->
   <FileRef location="group:FullApp-iOS/FullApp-iOS.xcodeproj"></FileRef>
   <FileRef location="group:FullApp-macOS/FullApp-macOS.xcodeproj"></FileRef>
<!-- WORKSPACE_PROJECT_REFS_END -->
<!-- WORKSPACE_PKG_REFS_BEGIN -->
   <FileRef location="group:packages/CoreKit"></FileRef>
   <FileRef location="group:packages/Engine"></FileRef>
<!-- WORKSPACE_PKG_REFS_END -->
</Workspace>' ] || { echo "$output"; return 1; }
  run docs "$yml" 'wsdocs::code_workspace_folders'
  [ "$output" = '[{"name": "FullProj", "path": "."},{"name": "FullApp-iOS", "path": "FullApp-iOS"},{"name": "FullApp-macOS", "path": "FullApp-macOS"},{"name": "CoreKit", "path": "packages/CoreKit"},{"name": "Engine", "path": "packages/Engine"},{"name": "Tasks", "path": "Tasks"},{"name": "Docs", "path": "Docs"}]' ] || { echo "$output"; return 1; }
}

@test "an app nested under projects/ keeps its dir in the xcworkspace ref and the folder path" {
  local yml="$(ws_fixture_path workspace-yml/nested-apps.yml)"
  run docs "$yml" 'wsdocs::xcworkspace'
  [[ "$output" == *'<FileRef location="group:projects/App/App.xcodeproj"></FileRef>'* ]] || false
  [[ "$output" == *'<FileRef location="group:packages/OnePkg"></FileRef>'* ]] || false
  run docs "$yml" 'wsdocs::code_workspace_folders'
  [[ "$output" == '[{"name": "Nested", "path": "."},'* ]] || false
  [[ "$output" == *'{"name": "App", "path": "projects/App"}'* ]] || false
  [[ "$output" == *'{"name": "Tasks", "path": "Tasks"}'* ]] || false
}

@test "Tasks in path mode is named after its last segment; disabled Docs and xcworkspace are left out" {
  local yml="$(ws_mktemp_dir)/workspace.yml"
  cat > "$yml" <<'YML'
workspace:
  name: Modes
  xcworkspace: false
  tasks: { enabled: true, mode: path, path: ./work/Tasks }
  docs: { enabled: false }
remotes: [origin]
packages:
  - { name: A, archetype: library, git: { origin: x }, version: 0.1.0 }
YML
  run docs "$yml" 'wsdocs::code_workspace_folders; wsdocs::clone'
  [ "$output" = '[{"name": "Modes", "path": "."},{"name": "A", "path": "packages/A"},{"name": "Tasks", "path": "work/Tasks"}]
```bash
git clone <meta-repo-url> Modes
cd Modes
./bootstrap.sh
```' ] || { echo "$output"; return 1; }
}

@test "pkg_meta climbs one .. per segment of the package dir, without a trailing slash" {
  run docs "$(ws_fixture_path workspace-yml/grouped.yml)" 'wsdocs::pkg_meta BEngine'
  [[ "$output" == *'**Workspace**: GroupedWS (../..)'* ]] || false
}

@test "external deps: a map version, a bare-string version, a bare-string entry, and no version" {
  local yml="$(ws_mktemp_dir)/workspace.yml"
  cat > "$yml" <<'YML'
workspace:
  name: ExtDeps
remotes: [origin]
packages:
  - name: P
    archetype: library
    git: { origin: x }
    version: 0.1.0
    external_deps:
      - url: https://a.git
        version: { from: "1.0.0" }
      - url: https://b.git
        version: "2.0.0"
      - https://c.git
      - url: https://d.git
YML
  run docs "$yml" 'wsdocs::pkg_deps P'
  [ "$output" = '## Dependencies

Workspace packages:

- none

External packages:

- https://a.git (from 1.0.0)
- https://b.git (2.0.0)
- https://c.git
- https://d.git' ] || { echo "$output"; return 1; }
}

@test "public API lists top-level public and open declarations in byte order, cut at the brace; files without any add no line" {
  local pkg="$(ws_mktemp_dir)"
  mkdir -p "$pkg/Sources/OnePkg/Sub"
  printf '%s\n' 'import Foundation' 'public import Other' 'public struct Item: Sendable {' '    public let id: Int' '}' 'open class Base {}' 'struct Hidden {}' > "$pkg/Sources/OnePkg/OnePkg.swift"
  printf '%s\n' 'public func make() -> Int { 1 }' > "$pkg/Sources/OnePkg/Sub/Make.swift"
  : > "$pkg/Sources/OnePkg/P1.swift"
  : > "$pkg/Sources/OnePkg/P2.swift"
  run docs "$(ws_fixture_path workspace-yml/minimal.yml)" "wsdocs::pkg_public_api OnePkg '$pkg'; wsdocs::pkg_public_api OnePkg '$pkg/absent'"
  [ "$output" = '## Public API

- `public struct Item: Sendable`
- `open class Base`
- `public func make() -> Int`
## Public API

- none' ] || { echo "$output"; return 1; }
}

@test "public API reads Sources/<pkg> alone when it exists, ignoring the other target folders" {
  local pkg="$(ws_mktemp_dir)"
  mkdir -p "$pkg/Sources/OnePkg" "$pkg/Sources/Other"
  printf '%s\n' 'public struct Own {}' > "$pkg/Sources/OnePkg/Own.swift"
  printf '%s\n' 'public struct Foreign {}' > "$pkg/Sources/Other/Foreign.swift"
  run docs "$(ws_fixture_path workspace-yml/minimal.yml)" "wsdocs::pkg_public_api OnePkg '$pkg'"
  [ "$status" -eq 0 ]
  [ "$output" = '## Public API

- `public struct Own`' ] || { echo "$output"; return 1; }
}

@test "public API of a package whose only target folder is named differently reads that folder" {
  local pkg="$(ws_mktemp_dir)"
  mkdir -p "$pkg/Sources/Core"
  printf '%s\n' 'public enum Core {}' > "$pkg/Sources/Core/Core.swift"
  run docs "$(ws_fixture_path workspace-yml/minimal.yml)" "wsdocs::pkg_public_api myapp-core '$pkg'"
  [ "$status" -eq 0 ]
  [ "$output" = '## Public API

- `public enum Core`' ] || { echo "$output"; return 1; }
}

@test "public API of a package with several target folders groups them under ### <folder> in byte order, none for an empty one" {
  local pkg="$(ws_mktemp_dir)"
  mkdir -p "$pkg/Sources/B" "$pkg/Sources/A" "$pkg/Sources/alpha"
  printf '%s\n' 'public struct InA {}' 'open class AlsoA {}' > "$pkg/Sources/A/A.swift"
  printf '%s\n' 'struct Hidden {}' > "$pkg/Sources/B/B.swift"
  printf '%s\n' 'public func lower() {}' > "$pkg/Sources/alpha/L.swift"
  printf '%s\n' 'public struct Stray {}' > "$pkg/Sources/Stray.swift"
  run docs "$(ws_fixture_path workspace-yml/minimal.yml)" "wsdocs::pkg_public_api MediaKit '$pkg'"
  [ "$status" -eq 0 ]
  [ "$output" = '## Public API

### A

- `public struct InA`
- `open class AlsoA`

### B

- none

### alpha

- `public func lower()`' ] || { echo "$output"; return 1; }
}

@test "public API ignores a hidden folder under Sources, so one real folder still gives the flat list" {
  local pkg="$(ws_mktemp_dir)"
  mkdir -p "$pkg/Sources/Real" "$pkg/Sources/.swiftpm"
  printf '%s\n' 'public struct Real {}' > "$pkg/Sources/Real/R.swift"
  printf '%s\n' 'public struct Hidden {}' > "$pkg/Sources/.swiftpm/x.swift"
  run docs "$(ws_fixture_path workspace-yml/minimal.yml)" "wsdocs::pkg_public_api Whatever '$pkg'"
  [ "$status" -eq 0 ]
  [ "$output" = '## Public API

- `public struct Real`' ] || { echo "$output"; return 1; }
}

@test "public API counts a symlink to a directory as a target folder; a symlink to a file or a dangling one is not" {
  local pkg="$(ws_mktemp_dir)" real="$(ws_mktemp_dir)"
  mkdir -p "$pkg/Sources/Own" "$real/Linked"
  printf '%s\n' 'public struct Own {}' > "$pkg/Sources/Own/O.swift"
  printf '%s\n' 'public struct Linked {}' > "$real/Linked/L.swift"
  printf '%s\n' 'public struct File {}' > "$real/F.swift"
  ln -s "$real/Linked" "$pkg/Sources/Linked"
  ln -s "$real/F.swift" "$pkg/Sources/AFile"
  ln -s "$real/missing" "$pkg/Sources/Dangling"
  run docs "$(ws_fixture_path workspace-yml/minimal.yml)" "wsdocs::pkg_public_api Whatever '$pkg'"
  [ "$status" -eq 0 ]
  [ "$output" = '## Public API

### Linked

- `public struct Linked`

### Own

- `public struct Own`' ] || { echo "$output"; return 1; }
}

@test "public API keeps a folder name with a space or a dot whole" {
  local pkg="$(ws_mktemp_dir)"
  mkdir -p "$pkg/Sources/My Target" "$pkg/Sources/Kit.Core"
  printf '%s\n' 'public struct Spaced {}' > "$pkg/Sources/My Target/S.swift"
  printf '%s\n' 'public struct Dotted {}' > "$pkg/Sources/Kit.Core/D.swift"
  run docs "$(ws_fixture_path workspace-yml/minimal.yml)" "wsdocs::pkg_public_api Whatever '$pkg'"
  [ "$status" -eq 0 ]
  [ "$output" = '## Public API

### Kit.Core

- `public struct Dotted`

### My Target

- `public struct Spaced`' ] || { echo "$output"; return 1; }
}

@test "public API without a Sources folder, or with an empty one, is none" {
  local pkg="$(ws_mktemp_dir)" empty="$(ws_mktemp_dir)"
  mkdir -p "$empty/Sources"
  run docs "$(ws_fixture_path workspace-yml/minimal.yml)" "wsdocs::pkg_public_api Whatever '$pkg'; wsdocs::pkg_public_api Whatever '$empty'"
  [ "$status" -eq 0 ]
  [ "$output" = '## Public API

- none
## Public API

- none' ] || { echo "$output"; return 1; }
}

@test "repos: apps first, then packages, as <path><TAB><url>; no url leaves the url empty" {
  run docs "$(ws_fixture_path workspace-yml/nested-apps.yml)" 'wsdocs::repos'
  [ "$status" -eq 0 ]
  [ "$output" = $'projects/App\tgit@x:o/app.git\npackages/OnePkg\tgit@x:o/one.git' ]
  run docs "$(ws_fixture_path workspace-yml/with-project-minimal.yml)" 'wsdocs::repos | head -n 1'
  [ "$output" = $'SimpleApp-iOS\t' ]
}

@test "repos: both apps come ios first, then macos, then the packages in packages[] order" {
  run docs "$(ws_fixture_path workspace-yml/with-project-full.yml)" 'wsdocs::repos | cut -f1'
  [ "$status" -eq 0 ]
  [ "$output" = $'FullApp-iOS\nFullApp-macOS\npackages/CoreKit\npackages/Engine' ] || { echo "$output"; return 1; }
}

@test "gitignore_repos: one /<path> line per repository, without a trailing slash, then the Tasks and Docs repos" {
  run docs "$(ws_fixture_path workspace-yml/nested-apps.yml)" 'wsdocs::gitignore_repos'
  [ "$output" = $'/projects/App\n/packages/OnePkg\n/Tasks\n/Docs' ] || { echo "$output"; return 1; }
}

@test "gitignore_repos: a Tasks repo in path mode by its path; a Docs symlink is ignored, a Tasks symlink and a disabled block are not" {
  local yml="$(ws_mktemp_dir)/workspace.yml"
  cat > "$yml" <<'YML'
workspace:
  name: Modes
  tasks: { enabled: true, mode: path, path: ./work/Tasks/ }
  docs: { enabled: true, mode: symlink, symlink_target: ../../Docs }
remotes: [origin]
packages:
  - { name: A, archetype: library, git: { origin: x }, version: 0.1.0 }
YML
  run docs "$yml" 'wsdocs::gitignore_repos'
  [ "$output" = $'/packages/A\n/work/Tasks\n/Docs' ] || { echo "$output"; return 1; }
  run docs "$(ws_fixture_path workspace-yml/docs-disabled.yml)" 'wsdocs::gitignore_repos'
  [[ "$output" != *'/Docs'* ]] || { echo "$output"; return 1; }
  [[ "$output" == *'/Tasks'* ]] || { echo "$output"; return 1; }
}

@test "gitignore_repos: in symlink mode Docs is ignored and Tasks is not" {
  run docs "$(ws_fixture_path workspace-yml/tasks-docs-symlink.yml)" 'wsdocs::gitignore_repos'
  [ "$status" -eq 0 ]
  grep -qx -- '/Docs' <<<"$output" || { echo "$output"; return 1; }
  ! grep -qx -- '/Tasks' <<<"$output" || { echo "$output"; return 1; }
}

@test "gitignore_repos: a Work block is not listed; setup owns /Work" {
  local f
  for f in tasks-work-sibling tasks-work-symlink; do
    run docs "$(ws_fixture_path workspace-yml/$f.yml)" 'wsdocs::gitignore_repos'
    [ "$status" -eq 0 ]
    ! grep -qx -- '/Work' <<<"$output" || { echo "$f: $output"; return 1; }
    ! grep -qx -- '/Tasks' <<<"$output" || { echo "$f: $output"; return 1; }
  done
}

@test "gitignore_repos: a Work block does not hide a Docs repo" {
  run docs "$(ws_fixture_path workspace-yml/tasks-work-sibling.yml)" 'wsdocs::gitignore_repos'
  [ "$status" -eq 0 ]
  grep -qx -- '/Docs' <<<"$output" || { echo "$output"; return 1; }
}

# Usage: block <.gitignore> — wsdocs::gitignore_block on the Docs-symlink fixture, whose
# gitignore_repos is /packages/A then /Docs.
block() { docs "$(ws_fixture_path workspace-yml/tasks-docs-symlink.yml)" "wsdocs::gitignore_block '$1'"; }

@test "gitignore_block: /Docs or Docs outside the markers is left out of the block" {
  local gi="$(ws_mktemp_dir)/.gitignore" form
  for form in /Docs Docs; do
    printf '%s\n# WORKSPACE_REPOS_BEGIN\n# WORKSPACE_REPOS_END\n' "$form" > "$gi"
    run block "$gi"
    [ "$status" -eq 0 ]
    [ "$output" = '/packages/A' ] || { echo "$form: $output"; return 1; }
  done
}

@test "gitignore_block: Docs/ or /Docs/ outside does not cover the block's /Docs, since git applies it to no symlink" {
  local gi="$(ws_mktemp_dir)/.gitignore" form
  for form in Docs/ /Docs/; do
    printf '%s\n# WORKSPACE_REPOS_BEGIN\n# WORKSPACE_REPOS_END\n' "$form" > "$gi"
    run block "$gi"
    [ "$status" -eq 0 ]
    [ "$output" = $'/packages/A\n/Docs' ] || { echo "$form: $output"; return 1; }
  done
}

@test "gitignore_block: an outside line after the END marker, with trailing spaces or CRLF, counts too" {
  local d="$(ws_mktemp_dir)"
  printf '# WORKSPACE_REPOS_BEGIN\n# WORKSPACE_REPOS_END\n/Docs\n' > "$d/after"
  printf '/Docs   \n# WORKSPACE_REPOS_BEGIN\n# WORKSPACE_REPOS_END\n' > "$d/spaces"
  printf '.build/\n# WORKSPACE_REPOS_BEGIN\n/packages/A\n# WORKSPACE_REPOS_END\n/Docs\r\n' > "$d/crlf"
  for f in after spaces crlf; do
    run block "$d/$f"
    [ "$status" -eq 0 ]
    [ "$output" = '/packages/A' ] || { echo "$f: $output"; return 1; }
  done
}

@test "gitignore_block: markers with CR are no pair, as wsmark reads them, and a leading space is part of the pattern" {
  local d="$(ws_mktemp_dir)" f
  printf '/Docs\r\n# WORKSPACE_REPOS_BEGIN\r\n# WORKSPACE_REPOS_END\r\n' > "$d/crmarkers"
  printf ' /Docs\n# WORKSPACE_REPOS_BEGIN\n# WORKSPACE_REPOS_END\n' > "$d/leading"
  for f in crmarkers leading; do
    run block "$d/$f"
    [ "$status" -eq 0 ]
    [ "$output" = $'/packages/A\n/Docs' ] || { echo "$f: $output"; return 1; }
  done
}

@test "gitignore_block: a package line above the block is left out too" {
  local gi="$(ws_mktemp_dir)/.gitignore"
  printf '/packages/A\n# WORKSPACE_REPOS_BEGIN\n# WORKSPACE_REPOS_END\n' > "$gi"
  run block "$gi"
  [ "$output" = '/Docs' ] || { echo "$output"; return 1; }
}

@test "gitignore_block: a line only inside the block, a comment and a negation do not count" {
  local gi="$(ws_mktemp_dir)/.gitignore"
  printf '# /Docs\n!/Docs\n# WORKSPACE_REPOS_BEGIN\n/Docs\n# WORKSPACE_REPOS_END\n' > "$gi"
  run block "$gi"
  [ "$output" = $'/packages/A\n/Docs' ] || { echo "$output"; return 1; }
}

@test "gitignore_block: unrelated outside lines, no pair, or no file change nothing" {
  local d="$(ws_mktemp_dir)" f
  printf '/build\n# WORKSPACE_REPOS_BEGIN\n# WORKSPACE_REPOS_END\n' > "$d/unrelated"
  printf '/Docs\n/packages/A\n' > "$d/nopair"
  for f in unrelated nopair absent; do
    run block "$d/$f"
    [ "$status" -eq 0 ]
    [ "$output" = $'/packages/A\n/Docs' ] || { echo "$f: $output"; return 1; }
  done
}

@test "gitignore_block: /Docs twice outside drops the block line once" {
  local gi="$(ws_mktemp_dir)/.gitignore"
  printf '/Docs\n# WORKSPACE_REPOS_BEGIN\n# WORKSPACE_REPOS_END\nDocs\n' > "$gi"
  run block "$gi"
  [ "$output" = '/packages/A' ] || { echo "$output"; return 1; }
}

@test "code_workspace_folders: the Work folder for both Work modes" {
  local f
  for f in tasks-work-sibling tasks-work-symlink; do
    run docs "$(ws_fixture_path workspace-yml/$f.yml)" 'wsdocs::code_workspace_folders'
    [ "$status" -eq 0 ]
    [[ "$output" == *'{"name": "Work", "path": "Work"}'* ]] || { echo "$f: $output"; return 1; }
    [[ "$output" != *'"Tasks"'* ]] || { echo "$f: $output"; return 1; }
  done
}

@test "code_workspace_folders: a legacy symlink block keeps the Tasks folder" {
  run docs "$(ws_fixture_path workspace-yml/tasks-docs-symlink.yml)" 'wsdocs::code_workspace_folders'
  [ "$status" -eq 0 ]
  [[ "$output" == *'{"name": "Tasks", "path": "Tasks"}'* ]] || { echo "$output"; return 1; }
}

@test "repo_map: the workspace line, one line per repository, the commit rule" {
  run docs "$(ws_fixture_path workspace-yml/nested-apps.yml)" 'wsdocs::repo_map'
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = '- Workspace: Nested; launch agents from this folder' ]
  [ "${lines[1]}" = '- projects/App — app (ios)' ]
  [ "${lines[2]}" = '- packages/OnePkg — api-contract package' ]
  [ "${lines[3]}" = '- Before editing inside a repository, read its CLAUDE.md when it has one; commit in each repository separately' ]
  [ "${#lines[@]}" -eq 4 ]
}

@test "app_xcodeproj: the one project the app folder holds, else <repo>.xcodeproj" {
  local root; root="$(ws_mktemp_dir)"
  cp "$(ws_fixture_path workspace-yml/with-project-minimal.yml)" "$root/workspace.yml"
  mkdir -p "$root/SimpleApp-iOS"
  run docs "$root/workspace.yml" 'wsdocs::app_xcodeproj ios'
  [ "$output" = 'SimpleApp-iOS/SimpleApp-iOS.xcodeproj' ] || { echo "none: $output"; return 1; }
  mkdir "$root/SimpleApp-iOS/Other.xcodeproj"
  run docs "$root/workspace.yml" 'wsdocs::xcworkspace'
  [[ "$output" == *'<FileRef location="group:SimpleApp-iOS/Other.xcodeproj"></FileRef>'* ]] || { echo "one: $output"; return 1; }
  mkdir "$root/SimpleApp-iOS/Second.xcodeproj"
  run docs "$root/workspace.yml" 'wsdocs::app_xcodeproj ios'
  [ "$output" = 'SimpleApp-iOS/SimpleApp-iOS.xcodeproj' ] || { echo "two: $output"; return 1; }
}

@test "refuse_old_layout: a <name>-meta folder that differs from workspace.name only in case is the old layout" {
  local ws; ws="$(ws_mktemp_dir)"
  mkdir -p "$ws/myapp-meta" "$ws/myapp" "$ws/packages/myapp-core"
  printf '%s\n' 'workspace: { name: MyApp }' 'remotes: [origin]' \
    'project: { name: MyApp, apps: { ios: { repo: myapp } } }' \
    'packages:' '  - { name: myapp-core, archetype: library, git: { origin: git@x:c.git }, version: 0.1.0 }' \
    > "$ws/myapp-meta/workspace.yml"
  run docs "$ws/myapp-meta/workspace.yml" "wsdocs::refuse_old_layout '$ws/myapp-meta/workspace.yml'"
  [ "$status" -eq 4 ] || { echo "$status: $output"; return 1; }
  [[ "$output" == *"docs/migrations/workspace-nested-layout.md ($(cd -P -- "$(ws_repo_root)" && pwd)/docs/migrations/workspace-nested-layout.md)"* ]] || { echo "$output"; return 1; }
}

@test "migration_guide: the absolute path of the guide in the plugin that holds the library" {
  run docs "$(ws_fixture_path workspace-yml/nested-apps.yml)" 'wsdocs::migration_guide'
  [ "$status" -eq 0 ]
  [ "$output" = "$(cd -P -- "$(ws_repo_root)" && pwd)/docs/migrations/workspace-nested-layout.md" ] || { echo "$output"; return 1; }
  [ -f "$output" ]
}

@test "error_old_layout carries the {guide} placeholder in both locales of workspace-docs-regen and workspace-add" {
  local s l body
  for s in workspace-docs-regen workspace-add; do
    for l in en ru; do
      body="$(awk '/^## error_old_layout$/ {on = 1; next} /^## / {on = 0} on' "$(ws_repo_root)/skills/$s/locales/$l.md")"
      [[ "$body" == *'docs/migrations/workspace-nested-layout.md ({guide})'* ]] || { echo "$s/$l lacks {guide}: $body"; return 1; }
    done
  done
}

@test "refuse_old_layout: a new root named <ws>-meta in another case that holds its repositories is a root" {
  local root; root="$(ws_mktemp_dir)/myapp-meta"
  mkdir -p "$root/myapp" "$root/packages/myapp-core"
  printf '%s\n' 'workspace: { name: MyApp }' 'remotes: [origin]' \
    'project: { name: MyApp, apps: { ios: { repo: myapp } } }' \
    'packages:' '  - { name: myapp-core, archetype: library, git: { origin: git@x:c.git }, version: 0.1.0 }' \
    > "$root/workspace.yml"
  run docs "$root/workspace.yml" "wsdocs::refuse_old_layout '$root/workspace.yml'"
  [ "$status" -eq 0 ] || { echo "$status: $output"; return 1; }
}

@test "rel_between: drops the shared head, one .. per segment left on the from side" {
  run docs "$(ws_fixture_path workspace-yml/minimal.yml)" 'wsdocs::rel_between a/B a/C; wsdocs::rel_between a/b/C a/d/E; wsdocs::rel_between packages/A sharedPackages/B'
  [ "$status" -eq 0 ]
  [ "$output" = $'../C\n../../d/E\n../../sharedPackages/B' ] || { echo "$output"; return 1; }
}

@test "rel_between: never drops the last segment of either side" {
  run docs "$(ws_fixture_path workspace-yml/minimal.yml)" 'wsdocs::rel_between packages/P packages/P; wsdocs::rel_between packages/App packages/App/Sub'
  [ "$output" = $'../P\n../App/Sub' ] || { echo "$output"; return 1; }
}

@test "rel_between: a nested app reaches a package at the top with one .. per segment" {
  run docs "$(ws_fixture_path workspace-yml/minimal.yml)" 'wsdocs::rel_between projects/ios/App packages/Core; wsdocs::rel_between App packages/Core'
  [ "$output" = $'../../../packages/Core\n../packages/Core' ] || { echo "$output"; return 1; }
}

@test "rel_between: ./-prefixed, trailing-/ and . dirs are normalized" {
  run docs "$(ws_fixture_path workspace-yml/minimal.yml)" 'wsdocs::rel_between ./projects/App/ ./projects/Lib//; wsdocs::rel_between . packages/Core; wsdocs::rel_between ./App ./packages/Core'
  [ "$output" = $'../Lib\npackages/Core\n../packages/Core' ] || { echo "$output"; return 1; }
}

@test "rel_between: needs both dirs" {
  run docs "$(ws_fixture_path workspace-yml/minimal.yml)" 'wsdocs::rel_between a'
  [ "$status" -eq 4 ]
}
