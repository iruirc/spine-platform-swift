## description
Bootstrap a new multi-package SPM workspace from an interactive Q&A or a supplied workspace.yml.

## preflight_header
workspace-init pre-flight:

## preflight_required_yq_ok
- required: yq        ✓ (v{version})

## preflight_required_yq_missing
- required: yq        ✗ (install: brew install yq)

## preflight_required_swift_ok
- required: swift     ✓ ({version})

## preflight_required_swift_missing
- required: swift     ✗ (install Xcode or a Swift toolchain)

## preflight_required_swift_too_old
- required: swift     ✗ ({version} < 6.0; a package is generated for Swift 6 language mode)

## preflight_optional_gh_ok
- optional: gh        ✓

## preflight_optional_gh_missing
- optional: gh        ✗ (install for use_gh: true)

## preflight_optional_xcodegen_ok
- optional: xcodegen  ✓

## preflight_optional_xcodegen_missing
- optional: xcodegen  ✗ (install for a project: block)

## qa_toolkit_lang
Language of the toolkit config and of the rest of this dialog: [en | ru]

## qa_workspace_name
Workspace name (must match [A-Za-z][A-Za-z0-9-]*):

## qa_project_block
Include a `project` block (host app)?

## qa_groups
Use package groups (split packages across subdirs)?

## qa_remotes
Top-level remote names (comma-separated, ≥1):

## qa_pkg_name
Next package name (leave EMPTY to finish adding packages):

## qa_pkg_archetype
Archetype:

## qa_pkg_version
Version (default 0.1.0):

## qa_pkg_deps
Workspace-internal deps (multiselect):

## qa_pkg_git_url
Git URL for remote '{remote}':

## qa_pkg_external_dep
Add an external SwiftPM dependency? [y/N]

## qa_pkg_external_dep_url
External dependency URL:

## qa_pkg_external_dep_version
Version requirement — from, exact, branch or revision, then the value (empty = none):

## qa_pkg_dep_exception
'{dep}' is {dep_archetype}; a package of archetype {archetype} may not depend on it: [allow = record as an allowed_deps exception | drop = remove {dep} from deps]

## qa_defaults_platforms
Deployment floor of this workspace's packages: [ios 17.0 + macos 14.0 (default) | ios 16.0 + macos 13.0 | ios 17.0 | custom]

## qa_defaults_platforms_custom
Platforms as a comma-separated list, e.g. ios=17.0,macos=14.0:

## qa_defaults_tests
Test framework this workspace is generated with — its packages, and the apps it creates: [swift-testing (default) | xctest | quick-nimble]

## qa_tasks_enabled
Provision a shared task root in the workspace (beside the app and package repos)? (Y/N, default Y)

## qa_tasks_mode
How should the task root be created? [sibling = a Work repo in the workspace root, tasks under Work/tasks (default) | path = the old layout: a task repo at a custom relative path, not ./Work | symlink = Work links to an existing external task repository]

## qa_tasks_path
Task root directory path (relative to the workspace root, default ./Tasks):

## qa_tasks_symlink_target
Target of the Work link (absolute, or relative to the workspace root and allowed to contain .., e.g. ../../<name>-Work). The target must already exist:

## qa_docs_enabled
Provision a shared Docs/ folder in the workspace root (beside the app and package repos)? (Y/N, default Y)

## qa_docs_mode
How should Docs/ be created? [sibling = mkdir + git init in the workspace root (default) | path = same, but at a custom relative path | symlink = ln -s to an external folder]

## qa_docs_path
Docs/ directory path (relative to the workspace root, default ./Docs):

## qa_docs_symlink_target
Symlink target for Docs/ (absolute, or relative to the workspace root and allowed to contain .., e.g. ../../Docs):

## qa_toolkit_mode
Toolkit mode — `manual` stops for your confirmation during a task run, `auto` runs straight through: [manual (default) | auto]

## qa_toolkit_progress
How much a task run narrates: [quiet | normal (default) | live]

## qa_bootstrap_use_gh
Create GitHub repos via gh?

## qa_bootstrap_push_after_init
Push initial commits to remotes?

## qa_bootstrap_commit_after_init
Auto-commit initial scaffolding?

## confirm_summary_header
Will create:

## confirm_prompt
Proceed? (Y/N)

## abort_no_changes
Aborted; no filesystem changes made.

## error_validation
workspace.yml validation failed; see errors above. exit 2.

## error_step_failed
error at step {step}: {details}
to resume after fixing: workspace-init --resume

## report_success
Workspace bootstrapped. Next: open {workspace_name}.xcworkspace

## qa_project_name
Project name (used for app target naming):

## qa_add_ios_app
Add an iOS app to this project? (Y/N)

## qa_add_macos_app
Add a macOS app to this project? (Y/N)

## qa_app_repo_name
Repo name for {platform} (default: {default}):

## report_app_swift_init_pending
Will trigger /swift-init for: {apps_csv}

## error_app_swift_init_failed
swift-init failed for {app}: {details}

## error_root_has_workspace
{root} already holds a workspace: workspace.yml is there and no interrupted run left .workspace-init.state. Run workspace-init in an empty folder (or pass --dir <path>); to finish an interrupted run, use --resume. exit 4.

## note_app_stack_reconfirm
{app}: the project is already on disk, but swift-init stopped before SPINE.md recorded it (the config itself for the first app, its ## Modules row for a later one). Stack to record: {stack}. Confirm it, or give the corrected values, and it is recorded without running swift-init again.

## error_xcodegen_missing
xcodegen not on PATH (required for project generation when project block is present). Install: brew install xcodegen

## qa_tasks_symlink_target_missing
No task repository at {target} (counted from the workspace root). Create it first, or give another target:

## error_work_target_missing
No task repository at {target}; create it and run workspace-init --resume. Nothing was created. exit 4.

## error_work_link_missing
Work is not a link to {target}: setup did not finish declaring the task repository. Run /setup in the workspace root, then workspace-init --resume. exit 4.

## error_work_line_missing
SPINE.md has no "- Work:" line in ## Paths: setup did not finish declaring the task repository, and /Work is not in .gitignore yet. Nothing was created. Run /setup in the workspace root, then workspace-init --resume. exit 4.
