# Current state

What is true and changes slowly, one fact per line. Per-release status lives in [[milestones]].

- A project installs the workflow with `scripts/sync.sh`: the pages, templates, `check.sh` and `companions.sh` go to
  `.agents/mainframe-workflow/`, the skills to `.agents/skills/` and `.claude/skills/`. Vendored copies are never
  edited in a project; changes land here and are released.
- Skills follow [[skill-authoring]] and are one-line shims that point at a page in `workflow/`: `mf-new-project`, `mf-start`, `mf-propose`,
  `mf-plan`, `mf-decide`, `mf-ship`, `mf-engine-bug`, `mf-state-sync`, `mf-setup`, `mf-remember`, `mf-update`.
- The `mf-*` skills win over plugin skills; superpowers, ponytail and mattpocock-skills (grill-me) are companions
  ([[2026-12-09-companion-skills]]). `mf-setup` installs them at user scope.
- Every game project has `art/`, `docs/`, `game/`, `builds/` and `tools/`; `docs/` is the one Obsidian vault and holds
  agent memory too ([[2026-12-09-project-layout]], [[2026-12-09-memory-in-docs]]).
- `check.sh` checks only files added or changed since the base, so old history never needs migrating. The layout, LFS
  and engine gates are off until a project sets `layout`, `lfs` and `engine` in `.agents/workflow.md`.
- Projects keep themselves current: a SessionStart hook runs `behind.sh`, and when a newer release exists the agent
  follows Update, which opens the update as its own PR from a temporary worktree (`update.sh`).
- Scripts are Bash 3.2 safe; CI runs `tests/run.sh` on Ubuntu and on macOS's `/bin/bash`.
- Only Claude Code is tested. The pages are agent-neutral.
- A release is a `VERSION` bump in a PR; the `tag` workflow tags `v<VERSION>` when it lands on `main`.
