# The workflow installs once per machine, as a plugin

**Date:** 2026-12-09
**Status:** accepted
**Docs:** [Setup](../../workflow/setup.md), [README](../../README.md#install-it-on-a-machine)

## Context

1.x copied the pages, templates, scripts and skills into every project (`sync.sh`), locked them by hash, and kept
them current with a SessionStart hook (`behind.sh`) that sent the agent to open an update PR (`update.sh`). With six
projects, every release meant six update PRs, and most releases only changed pages or skills. The copy existed so
fresh worktrees and cloud sessions could read the workflow; a plugin reaches both without it.

The owner uses only Claude Code today but wants to stay free to add other agents.

## Decision

- This repo is a Claude Code plugin marketplace (`mainframe`) with one plugin, `mainframe-workflow`, whose root is the
  repo. People install it once per machine; the skills find the pages, templates and scripts two folders above their
  own folder (`$WF`).
- A project holds only what it owns: `.agents/workflow.md`, `AGENTS.md`, the scaffold, and a `.claude/settings.json`
  that names the marketplace and enables the plugin, so Claude Code offers the install to a new machine or a cloud
  session.
- CI runs `check.sh` from a clone of this repo at a tag the project pins. Only a change to `check.sh` needs a project
  PR.
- The pages stay plain Markdown and the skills plain `SKILL.md` folders. Another agent reads them from a clone; the
  plugin manifest is the only Claude-specific file.
- The version lives in `.claude-plugin/plugin.json`; `VERSION` is gone. This is 2.0.0.
- `sync.sh`, `update.sh`, `behind.sh`, the lock and `mf-update` are removed.

## Ruled out

- Inlining each page into its `SKILL.md`: a larger change, and the pages stop being readable as one set on GitHub.
- A per-machine install script that links skills into each agent's folder: works for any agent, but needs its own
  update path, and Claude Code already has one.
- Keeping the vendored copy and automating the update PRs: the PRs stay, only their typing goes.

## Consequences

- A machine without the plugin has no `mf-*` skills until someone installs it. Project settings prompt for it.
- Plugins update by version, so main between releases reaches nobody until `version` is bumped.
- Opening a public project in Claude Code offers to add this marketplace. It is an offer, not an install, and it
  names only the project's own workflow, not the owner's companions ([[2026-12-09-companion-skills]]).
- Each 1.x project moves once, by hand ([README](../../README.md#move-a-project-from-1x)).
