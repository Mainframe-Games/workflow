# Current state

What is true and changes slowly, one fact per line. Per-release status lives in [[milestones]].

- The workflow installs once per machine as the Claude Code plugin `mainframe-workflow@mainframe`; this repo is the
  plugin and its marketplace. Projects hold only `.agents/workflow.md`, `AGENTS.md`, the scaffold and settings that
  enable the plugin ([[2026-12-09-install-once-per-machine]]). CI runs `check.sh` from a clone at a pinned tag.
- Skills follow [[skill-authoring]] and are one-line shims that point at a page in `workflow/`: `mf-new-project`, `mf-start`, `mf-propose`,
  `mf-plan`, `mf-decide`, `mf-ship`, `mf-engine-bug`, `mf-state-sync`, `mf-setup`, `mf-remember`. Skills find
  the pages two folders above their own (`$WF`).
- The `mf-*` skills win over plugin skills; superpowers, ponytail and mattpocock-skills (grill-me) are companions
  ([[2026-12-09-companion-skills]]). `mf-setup` installs them at user scope.
- Every game project has `art/`, `docs/`, `game/`, `builds/` and `tools/`; `docs/` is the one Obsidian vault and holds
  agent memory too ([[2026-12-09-project-layout]], [[2026-12-09-memory-in-docs]]).
- `check.sh` checks only files added or changed since the base, so old history never needs migrating. The layout, LFS
  and engine gates are off until a project sets `layout`, `lfs` and `engine` in `.agents/workflow.md`.
- Scripts are Bash 3.2 safe; CI runs `tests/run.sh` on Ubuntu and on macOS's `/bin/bash`.
- Only Claude Code is tested. The pages are agent-neutral.
- A release is a `version` bump in `.claude-plugin/plugin.json` in a PR; the `tag` workflow tags `v<version>` when it
  lands on `main`.
