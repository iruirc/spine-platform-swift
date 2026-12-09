---
name: workspace-docs-regen
description: |
  Regenerate the marker-delimited sections of workspace docs and the workspace files.
  Use when (en): "regen docs", "refresh workspace docs", "/workspace-docs-regen"
  Use when (ru): "обнови docs", "регенерация docs", "/workspace-docs-regen"
---

# workspace-docs-regen

Rewrites what `workspace.yml` and the package sources determine: the content between the `WORKSPACE_*_BEGIN` / `_END` markers of the meta-repo files and package docs and of each package's `Package.swift`, `<workspace>.xcworkspace`, and the `folders` of `<workspace>.code-workspace`. A marker is an HTML comment in a markdown file, a `//` line comment in a Swift one and a `#` line comment in `bootstrap.sh` and `.gitignore`. Text outside the markers, the rest of the `.code-workspace` and the rest of the manifest are never touched.

`<platform-root>` is the plugin root two directories above this `SKILL.md`. Resolve it from the
loaded skill location, not from the project working directory.

## Language Resolution

Read `[LANG]` from the meta root's project config (`SPINE.md`, or `CLAUDE-spine-toolkit.md` where it has not migrated). Fallback: `en`.

## Run

`<platform-root>/scripts/workspace-docs-regen.zsh` holds every format. Run it; never write a marked section by hand:

```bash
"<platform-root>/scripts/workspace-docs-regen.zsh" [--check | --repair | --adopt] [--yes] [--pkg <name>]
```

It runs from the meta root or any folder inside it — the meta-repo is the workspace root, and the package repositories sit under it — and finds `workspace.yml` itself: the nearest ancestor that holds one is the root.

| Flag | Behaviour |
|------|-----------|
| (none) | Regenerate every section and workspace file. A file with malformed markers is skipped and reported. |
| `--check` | Write nothing; print a unified diff per file that would change. |
| `--repair` | Propose fixes for malformed markers. A repair only adds or removes marker lines: a lost `_END` is restored right after its `_BEGIN`, a duplicate pair loses its markers and keeps its text, and each move is reported by file and marker so the duplicates regen then writes can be found. |
| `--adopt` | Propose markers for sections an older workspace kept outside them, listed below. |
| `--yes` | Apply what `--repair` or `--adopt` proposed, then regenerate. |
| `--pkg <name>` | Only that package's files; the meta-repo files still run. |

## Confirmation

`--repair` and `--adopt` without `--yes` print their diffs and change nothing. Show the diffs, ask `repair_prompt`, and on yes run the same command with `--yes`.

## Result

The last line is `workspace-docs-regen: regenerated=<n> drifted=<n> malformed=<n> missing=<n> pending=<n>`; `missing` counts registered files that are not here: packages not cloned yet, or a meta file such as `SPINE.md` that has not been created.

| Exit | Emit |
|------|------|
| 0, no `--check` | `report_regenerated_files` with `regenerated` |
| 0, `--check` | `report_no_drift` |
| 1, `--check` | `report_drift_detected` with `drifted`, then the diffs |
| 1, `--repair` / `--adopt` | the confirmation above |
| 2, `malformed` > 0 | `error_malformed_markers` with `malformed` |
| 2, otherwise | `error_validation`, then the script's stderr — unless it opens with `usage:`, a bug in the call: show that line instead |
| 3 | `error_yq_missing` when stderr names yq (`yq not on PATH`); otherwise jq is missing or older than 1.7 — the script's stderr names what was found, show that line as is |
| 4 | `error_old_layout` when stderr names `docs/migrations/workspace-nested-layout.md` (the meta repo still sits beside the packages in a `*-meta` folder), with `guide` the absolute path in the parentheses after that name; `error_missing_workspace_yml` when stderr names the search (`no workspace.yml`); otherwise a write failed — the script's stderr names the file, show that line as is |

## What it owns

| File | Markers |
|------|---------|
| meta `README.md` | `PKG_LIST` under `## Packages`, `CLONE` under `## Quickstart`, `DAILY_OPS` under `## Daily ops`, `SCHEMA` under `## Schema` |
| meta `ARCHITECTURE.md` | `LAYERS`, `GRAPH` |
| meta `CONTRIBUTING.md` | `ARCHETYPE_RULES` under `## Archetype rules`; `## Project-specific rules` is the user's |
| meta `.gitignore` | `REPOS`: one `/<path>` line per repository (no trailing slash: it would not match a symlinked package) `bootstrap.sh` clones, then one per Tasks or Docs repo of `sibling` or `path` mode, so the root repo does not track them; a Tasks symlink is not listed — the root repo commits it — but a Docs symlink is, because it is declared in `## Paths` and kept out of git; a `Work` task root is not listed: setup writes `/Work` into `.gitignore` itself; a line the `.gitignore` already holds outside the markers, as `p` or `/p`, is not repeated in the block — the one who wrote it keeps it, `links.sh declare … ignore` among them; `p/` does not count, since git applies it to no symlink |
| meta `bootstrap.sh` | `REPOS`: one `<path>` and `<remote url>` line per repository, tab-separated, inside the script's heredoc; the script stays executable |
| meta `SPINE.md` | `META` under `## Workspace meta`: the repo map, where agents start and what each repository is |
| package `README.md` | `PKG_HEADER` (holds the title), `PKG_DEPS` (holds `## Dependencies`) |
| package `CLAUDE.md` | `PKG_META`; `PKG_BOUNDARY`, the archetype paragraph under `## Boundary contract` — lines below its end marker are the package's own constraints; `PKG_PUBLIC_API` (holds `## Public API`: the top-level `public` / `open` declarations of `Sources/<package>/` when that folder exists; otherwise of every folder directly under `Sources/`, in byte order — one folder gives the flat list, several give a `### <folder>` group each, with `- none` for a folder without declarations; no `Sources/` folder gives `- none`. `Package.swift` is not read, so a target with a `path:` outside `Sources/` is not listed) |
| package `Package.swift` | `PKG_MANIFEST_DEPS` inside `dependencies:` of the package, `PKG_TARGET_DEPS` inside `dependencies:` of its main target. The tools version, `platforms`, `products` and every other target are the user's |
| `<workspace>.xcworkspace` | the whole file: one ref per app — the one `*.xcodeproj` in the app's folder, whatever its name, or `<repo>.xcodeproj` when there is none or more than one — then one per package |
| `<workspace>.code-workspace` | `folders` only. The `.code-workspace` must be plain JSON: a `//` comment, which VS Code allows, stops regen for that file with "is not plain JSON". |

## Older workspaces

A workspace created before 1.14.0 keeps some of these sections outside markers, so regen cannot update them. `--adopt` proposes:

- in the meta `README.md`, markers around the bodies of `## Quickstart`, `## Daily ops` and `## Schema`;
- in the meta `CONTRIBUTING.md`, markers around the body of `## Archetype rules`, and removal of the `WORKSPACE_PROJECT_RULES` pair, keeping what it holds;
- in each package `CLAUDE.md`, markers around the first paragraph under `## Boundary contract`, and around a `## Public API` section that has none;
- in each package `Package.swift`, both marker pairs, when the two arrays are still the empty ones the template rendered. An array that already holds lines is reported instead — only the user hands those over.

After `--yes` the adopted sections are regenerated in the same run.

## What it reports and never changes

Every run and every `--check` also names each manifest that has fallen behind the stack this plugin generates today — an older `swift-tools-version`, a deployment floor below `defaults.platforms`, an `external_deps` entry with no version requirement (SwiftPM has no such form, so it is left out of the manifest). These lines change neither the counters nor the exit code: raising a tools version depends on the machine that happens to run regen, and a low floor may be deliberate. Show them as they are and let the user decide.
