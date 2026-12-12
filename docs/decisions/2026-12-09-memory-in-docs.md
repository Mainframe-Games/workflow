# Agent memory lives in docs/, an Obsidian vault

**Date:** 2026-12-09
**Status:** accepted; the log parts superseded by [No per-work logs](2026-12-12-no-logs.md)
**Docs:** [Memory](../../workflow/memory.md), [Layout](../../workflow/README.md#layout)

## Context

Agent memory sat in the home directory (Claude Code's auto memory), so it stayed on one machine and out of review. A
gbrain-style `memory/` folder beside `docs/` was the first idea, but a design decision belongs in the docs, and what
was left for `memory/` (plans, logs, gotchas, feedback) is documentation too.

## Decision

- Everything worth keeping goes in `docs/`: design, decisions, plans, logs, milestones, state, `notes/` and `inbox/`.
  No `memory/` folder.
- Notes take gbrain's page model: one topic per page, `type` and `summary` frontmatter, `[[wikilinks]]`.
- `docs/` is the one Obsidian vault. The docs site and `check.sh` resolve wikilinks the way Obsidian does.
- Projects turn Claude Code's auto memory off (`"autoMemoryEnabled": false`) and use `mf-remember` instead.

## Ruled out

- A separate `memory/` folder: two places for one kind of thing, and links between them break on the docs site.
- The repo root as the vault: it has to ignore `game/`, `art/` and `builds/`, and links leave what the site renders.
- `autoMemoryDirectory` pointed into the repo: the docs do not say a repo path works.
- gbrain itself: its database lives in `~/.gbrain`.

## Consequences

- The docs site shows plans, logs and notes; hide folders from the sidebar if it gets noisy.
- An agent that ignores `mf-remember` writes nothing durable, rather than writing to the home directory.

## Revisit when

Claude Code can store auto memory in the repo, or the docs site gets too noisy to read.
