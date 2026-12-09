# One layout for every game project, enforced by opt-in gates

**Date:** 2026-12-09
**Status:** accepted
**Docs:** [Layout](../../workflow/README.md#layout), [New project](../../workflow/new-project.md), [Engine bug](../../workflow/engine-bug.md)

## Context

Game repos had drifted: art in `blender/`, `spine/`, `Afinity/` or `art/`; builds sometimes tracked; six of ten repos
with binaries outside LFS; one game on an engine submodule. Nothing in the workflow said what a project looks like.

## Decision

- Every game project has `art/`, `docs/`, `game/`, `builds/` (gitignored) and `tools/`.
- Hard rules: every binary goes through Git LFS; a Mainframe Engine game uses the `MainframeEngine` NuGet package; an
  engine bug or feature is an issue in both repos, each linking to the other.
- `check.sh` enforces them behind keys in `.agents/workflow.md`: `layout: standard`, `lfs: required`,
  `engine: mainframe`. Blank means off. New projects get all three; existing ones turn them on once moved over.
- The LFS gate checks only files added or changed, like the rest of the check.
- Games on Godot or Unity are fine: they leave `engine` blank.

## Ruled out

- Gates on by default: syncing a new release would fail every existing project at once.
- Failing on every binary already in history: forces a history rewrite before any other work.

## Consequences

- Rollout is per project: sync, move art and binaries, then set the keys.
- The engine and editor repos keep their own layouts; they never set `layout`.

## Revisit when

A second kind of project (a tool, an app) wants a standard layout of its own.
