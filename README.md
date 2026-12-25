# spine-platform-swift

[![release](https://img.shields.io/github/v/tag/iruirc/spine-platform-swift?sort=semver&label=release&color=0969da)](https://github.com/iruirc/spine-platform-swift)
[![license](https://img.shields.io/github/license/iruirc/spine-platform-swift?color=555)](LICENSE)
[![requires spine-toolkit](https://img.shields.io/badge/requires-spine--toolkit-0969da)](https://github.com/iruirc/spine-toolkit)

The Swift/Apple platform plugin for **spine-toolkit**, with native manifests for Claude Code and
Codex. It carries the stack knowledge — nine Claude Code agents, architecture and infrastructure
skills, and multi-package SPM workspace tooling — and declares all of it to the orchestrator
through one manifest skill.

It is not a standalone toolkit: on its own it has skills you can invoke by hand, but nothing that
runs a task. spine-toolkit supplies the process; this plugin supplies who does the work and what
they know.

## Install

### Claude Code

```
/plugin marketplace add iruirc/spine-marketplace
/plugin install spine-platform-swift
```

`spine-toolkit` is declared as a dependency and installs with it. Then, in an existing project:

```
/setup
```

That is spine-toolkit's command: it writes `SPINE.md` (the project config; a project set up earlier still carries it as `CLAUDE-spine-toolkit.md`, read the same way), and when more than one
platform plugin is installed it asks which serves this project. The answer lands in `## Platform`:

```
## Platform

spine-platform-swift
```

That one line is the whole selection mechanism — the orchestrator invokes `spine-platform-swift:manifest`
and reads the rest from there. Editing it by hand is how you move an already-configured project to
a different platform; on a project with no config yet, run `/setup` instead — hand-writing only
this block leaves every other block the orchestrator reads missing.

A project from scratch is this plugin's own skill: `/swift-init` creates an iOS/macOS app or an
SPM package and hands the answers it collected to spine-toolkit's setup, which writes both
`CLAUDE.md` and the toolkit config and offers the task root.

### Codex

Install it from the `spine` marketplace together with `spine-toolkit` — the commands are in
[spine-toolkit's README](https://github.com/iruirc/spine-toolkit#codex-cli). Codex gets the whole plugin: `spine-toolkit` dispatches its agents as
Codex subagents, its knowledge skills are available, and `runtimes/codex-cli/rules/` carries the
build and device rules `$spine-toolkit:setup` writes into the project. `$spine-platform-swift:swift-init` creates a project from scratch there too. `workspace-init` is for Claude Code; in Codex, start from an existing workspace.

Codex caches a plugin by version. To pick up a change at an unchanged version, refresh the
marketplace and reinstall: `codex plugin marketplace upgrade`, then
`codex plugin remove spine-platform-swift@spine` and `codex plugin add spine-platform-swift@spine`.

## What it provides

**Nine agents**, one per role in the orchestrator's vocabulary:

| Agent | Role |
|---|---|
| `swift-architect` | architect — architecture design and review |
| `swift-developer` | developer — feature implementation and bug fixes |
| `swift-tester` | tester — unit / integration test generation |
| `swift-reviewer` | reviewer — code review |
| `swift-refactorer` | refactorer — refactoring without behavior change |
| `swift-validator` | validator — post-change validation, including driving the app through the project's driver |
| `swift-security` | security — OWASP Mobile Top-10 audit |
| `swift-diagnostics` | diagnostics — bug hunting, reproduction, instrumentation |
| `swift-init` | init — project bootstrap |

**Knowledge skills**, grouped by topic:

- *Architecture* — `architecture-choice` (the compass, run once), then one of `arch-mvc`,
  `arch-mvvm`, `arch-viper`, `arch-clean`, `arch-mvi`, `arch-tca`.
- *Navigation* — `arch-coordinator` (UIKit-first), `arch-swiftui-navigation` (SwiftUI-first),
  `nav-deeplinks`. Picked by UI framework, independently of the architecture. TCA covers its own.
- *DI* — `di-composition-root` (where the graph is assembled), `di-module-assembly`, `di-swinject`,
  `di-factory`. A separate decision from architecture; any pairing works.
- *Cross-cutting* — `error-architecture`, `net-architecture`, `net-openapi`,
  `persistence-architecture`, `persistence-migrations`, `concurrency-architecture`. Needed whatever
  the architecture is.
- *Binding tools* — `reactive-combine`, `reactive-rxswift`. Tools used inside an architecture, not
  architectures.
- *Packaging* — `pkg-spm-design` (package boundaries), plus the workspace skills below.
- *Release ops* — `release-ops`, the Apple-specific answers behind spine-toolkit's release-ops topic.
- *Testing* — `test-frameworks`, one section per value of the `tests` axis plus the surfaces that
  force a framework. Which value a file takes is core's `test-authoring`; this is what it means in
  code.

`concurrency-architecture` covers where concurrency primitives sit across layers. Language-level
questions — `Sendable`, isolation rules, Swift 6 migration, actor reentrancy — belong to the
separately installed `swift-concurrency:swift-concurrency` skill
(<https://github.com/iruirc/swift-concurrency>).

**Multi-package SPM workspaces** — `workspace-init` bootstraps a workspace (interactive Q&A or batch
from `workspace.yml`, optionally generating one git repo per platform with an xcodegen app project
wired to local-path package dependencies), `workspace-add` adds or incorporates a package, and
`workspace-docs-regen` regenerates the marker-delimited doc sections and the workspace files.
Templates live under `templates/workspace/`.

The workspace root is the meta repo. It holds `workspace.yml`, the one `SPINE.md` for every
repository, `CLAUDE.md` and `AGENTS.md`, the `.xcworkspace` and `bootstrap.sh`; each app repo sits at
`<dir>/<repo>` under it (`project.apps.<key>.dir`, `.` by default) and each package at
`packages/<name>` or `<group-dir>/<name>`, kept out of the meta repo by its `.gitignore`. A fresh
machine runs `git clone <meta-url> <Name> && cd <Name> && ./bootstrap.sh`, which clones every
repository that is missing and reports `ok` for the ones already there; run it before
`workspace-docs-regen --check`, since the `.xcworkspace` names the `.xcodeproj` each app folder holds. Launch `claude` or `codex`
from the root: from there they see every repository without extra flags. A workspace made before
this layout, with the meta repo in a `<name>-meta` folder beside the repositories, is refused by
the workspace commands; [docs/migrations/workspace-nested-layout.md](docs/migrations/workspace-nested-layout.md)
moves it.

**A `SessionStart` hook** — in a spine project, once a day, deletes XcodeBuildMCP `test_sim` packages
older than a day from every workspace on the machine; an agent removes its own when its stage ends.
Silent in other projects; runs `mobilebuildmcp` and `xcodebuildmcp`, whichever is installed.

## The manifest

`skills/manifest/SKILL.md` is the contract surface. Five required tables and `## Driver`, read by
invoking the skill:

| Table | Declares |
|---|---|
| `## Roles` | role → `spine-platform-swift:<agent>`, all nine, none absent |
| `## Axes` | `ecosystem = apple` plus `ui`, `async`, `di`, `architecture`, `baseline`, `tests` and their allowed values |
| `## Heuristics` | which repo signals (imports, tokens, paths) pin which axis value |
| `## Topics` | topic → the skills that cover it, for the orchestrator's methodology skills |
| `## Entrypoints` | `setup = swift-setup` — the platform half of installation |
| `## Driver` | the driver a project gets when it never chose one, and the surfaces its projects run on |

The manifest is the only thing spine-toolkit reads here. Everything else in this plugin is reached
through it, or invoked by name by an agent.

## Requirements

- `spine-toolkit` `>=2.82.0 <3`, declared as a dependency in `plugin.json`; 2.82.0 is the release that
  adds the subsection `### Known failures inside the task` of `phase-verification`, which the validator
  follows, and `task-ranges.sh tips --kind failed`, whose lines close a failed `Validation.md`.
  2.78.0 added `hold` to the driver vocabulary, which the validator plans a held finger with; it also carries the `- Link:` lines of `## Paths`, which `workspace-init` writes for a `Docs` symlink, and `<Tasks>`, the configurable task root the agents name (the task-settings convention of `spine-toolkit`).
  An installed core outside that range is not a warning: the host demotes this plugin and it does
  not load at all — no agents, no skills, no manifest.
- The workspace skills need `yq` v4+ (`brew install yq`). `gh` is optional, needed only for
  `bootstrap.use_gh: true`; `xcodegen` is required when a `workspace.yml` carries a `project:` block.
  With `jq` 1.7+ on PATH — macOS ships it — they read `workspace.yml` with it and run faster;
  without it they use `yq`. `workspace-docs-regen` needs `jq` 1.7+ to write a `.code-workspace`.
- Foundation tests need `bats-core` ≥ 1.10 (`brew install bats-core`).

## Internationalization

English is the source of truth. User-facing strings live in `skills/<name>/locales/en.md` with a
key-for-key `ru.md` beside it. The active language comes from the project config's `[LANG]`
field. Whatever it is, the agents, `swift-setup` and the three workspace skills list their triggers
in both languages; the knowledge skills list English ones. Convention: `conventions/i18n.md`.

## Development

```
scripts/test-foundation.sh changed
scripts/lint-i18n.sh
scripts/lint-locales.sh
scripts/lint-manifest.sh .
scripts/lint-core-refs.sh . --core "$(. scripts/lib/dev-conf.sh && dev_toolkit_core)"
```

`changed` runs only the suites the branch touches; the full suite, `scripts/test-foundation.sh all`,
takes about four minutes and runs before a merge and before a release. Which change needs which
suite, and why: `tests/foundation/README.md`. Both run one test file at a time unless `jobs` asks
for more (see Development settings below). The runner starts the longest files first, by the times of
past runs kept in `.git/spine-test-times`; files with no time go first, and deleting that file resets
the order.

The foundation suite also checks that the Claude Code and Codex manifests have the same plugin
identity and release version, and that shared skills contain no runtime-only
`${CLAUDE_PLUGIN_ROOT}` dependency. `spine-ops: scripts/release.sh` moves the version in both
manifests. Codex no longer bundles a plugin validator; validate each changed skill as
`AGENTS.md` says.

The suite reads a checkout of core, the one `toolkit_core` names (see Development settings below).
A check that needs it skips when there is none.

The six forked scripts under `scripts/` and `conventions/i18n.md` are **adapted forks** of
spine-toolkit's, not copies: each records the core file it came from and that file's sha256, and CI
goes red when the original moves, so a human decides whether the change belongs here.
`lint-manifest.sh` checks this plugin's manifest against the contract it came from; the suite runs
it too, so conformance is checked here rather than from core.

### Development settings

Settings of this machine for developing the plugin live in two files at the plugin root, read as
`key=value` lines and never run. `dev.conf` is committed and holds the defaults, with a comment on
each key. `dev.local.conf` is yours: git ignores it, and a key there wins over `dev.conf`. An
environment variable wins over both for one command. An empty value counts as unset. The plugin never
reads either file when it runs for a user.

| key | variable for one command | what it sets | unset |
|---|---|---|---|
| `jobs` | `SPINE_TEST_JOBS` | how many test files run at once; more than 1 needs GNU `parallel` (`brew install parallel`) | 1 |
| `toolkit_core` | `SPINE_TOOLKIT_CORE` | the spine-toolkit checkout the suite reads; relative to the plugin root, or absolute; `~` is not expanded | the spine-toolkit checkout beside this repository |

```
# dev.local.conf
jobs=8
toolkit_core=/path/to/spine-toolkit
```

`spine-ops/scripts/status.sh` shows each key, its value and where it came from.

Whatever `jobs` is, every run records the time of each test file in `.git/spine-test-times`, the sum
of the times of its tests, without `setup_file` and `teardown_file`, and starts the longest files first
next time, so a parallel run does not end on a long file that started late. Files with no recorded
time go first, and so does a file whose name holds characters XML escapes (`&`, `<`, `>`, quotes),
which never gets a time; deleting the file resets the order.
