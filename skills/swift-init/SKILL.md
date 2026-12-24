---
name: swift-init
description: "Creates a new Swift project from scratch: an iOS or macOS app, or an SPM package / Создаёт новый Swift-проект с нуля: приложение iOS или macOS либо SPM-пакет"
---

# Swift Init

Runs the `swift-init` agent, which asks for the stack, generates the project and hands the answers to `spine-toolkit:setup`. An existing project is attached to the toolkit with `spine-toolkit:setup`, and a workspace of several repositories is created with `workspace-init`; neither is this skill's job.

Arguments: whatever the user typed after the skill's name — a project description, flags — goes to the agent as it stands. None is required: the agent asks for what is missing.

## In Claude Code

Activate the agent through the Task tool (`subagent_type=spine-platform-swift:swift-init`) with the arguments, and do none of its work yourself.

## In Codex

Do the agent's work in this context. Never hand it to a subagent: the agent asks the user questions, and Codex lets only the root thread ask.

1. Find the installed `spine-toolkit` plugin and read its `runtimes/codex-cli.md`: which Codex tool stands for each tool the instructions name, how a question is asked, and where another plugin's skills are. If the plugin is not installed, say that it has to be installed first and stop, before anything is generated: the last step belongs to it.
2. Read `<platform-root>/agents/swift-init.md` to its end, in parts when the output is cut. `<platform-root>` is the plugin root two directories above this file; resolve it from the loaded skill location, not from the working directory.
3. Follow the body of that file after its frontmatter, `spine-toolkit:setup` included.
