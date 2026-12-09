# Mainframe Workflow

The development workflow for Mainframe Games projects: how work is sized, proposed, planned, decided and shipped. It is plain Markdown that a person or an agent can follow, thin skills that point at that Markdown, one check script for CI, and one script that has GitHub enforce the Git rules.

Why it is the way it is, and what comes next, is in [docs/](docs/index.md).

**Agent support:** only Claude Code is tested. The Markdown is agent-neutral and `AGENTS.md` is the common entry point, but other agents are untested.

## The steps

Read [workflow/README.md](workflow/README.md) first. It holds the size table and the ground rules.

| Step | Page | Skill | When |
|---|---|---|---|
| New project | [new-project.md](workflow/new-project.md) | `mf-new-project` | A new project, or a repo with no `.agents/workflow.md` |
| Start | [start.md](workflow/start.md) | `mf-start` | Every piece of work begins here |
| Propose | [propose.md](workflow/propose.md) | `mf-propose` | Large work |
| Plan | [plan.md](workflow/plan.md) | `mf-plan` | Medium and large work |
| Decide | [decide.md](workflow/decide.md) | `mf-decide` | A reader in six months would ask why |
| Ship | [ship.md](workflow/ship.md) | `mf-ship` | Every piece of work ends here |
| Engine bug | [engine-bug.md](workflow/engine-bug.md) | `mf-engine-bug` | A game hits a bug in the engine, or needs an engine feature |
| Memory | [memory.md](workflow/memory.md) | `mf-remember` | An agent learns something a later session needs |
| Update | [update.md](workflow/update.md) | `mf-update` | The check warns that the workflow is behind |
| State sync | [state-sync.md](workflow/state-sync.md) | `mf-state-sync` | The owner asks, and before a release |
| Setup | [setup.md](workflow/setup.md) | `mf-setup` | Once per machine: the companion skills installed |

## Add it to a project

For a new project, follow [New project](workflow/new-project.md): it does the steps below and adds the [project layout](workflow/README.md#layout): `art/`, `docs/` with the `just docs` site, `game/`, `builds/`, `tools/`, Git LFS and the Obsidian vault. For an existing project, do the steps below, then steps 3 to 8 of that page.

Agents only see `mf-new-project` once a project has the workflow. So they offer it in a repo without one, install it once per machine as a user skill:

```bash
cp -R workflow/skills/mf-new-project ~/.claude/skills/
```

Clone this repo at a tag, somewhere outside the project:

```bash
git clone --depth 1 --branch v1.7.0 https://github.com/Mainframe-Games/workflow.git
```

Run sync against the project:

```bash
bash workflow/scripts/sync.sh path/to/project
```

`--agents agents`, `--agents claude` or `--agents agents,claude` (the default) chooses where skills go.

Then, in the project:

1. Commit what sync wrote.
2. Fill in `.agents/workflow.md`: paths, gates and shipping rules.
3. Keep project instructions in `AGENTS.md`, not `CLAUDE.md`. If `AGENTS.md` already existed, add the line sync printed. Claude Code reads `CLAUDE.md` instead, so that file holds only `@AGENTS.md`, which imports it.
4. Protect the repo: run `bash workflow/scripts/protect.sh owner/repo`. See [what protect does](#what-protect-does).
5. Add the check to CI. It needs history to find the merge base:

```yaml
on: pull_request
jobs:
  workflow:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
        with:
          fetch-depth: 0
      - run: bash .agents/mainframe-workflow/scripts/check.sh --base origin/${{ github.base_ref }}
```

## What sync writes

| Path | Owner | On a later sync |
|---|---|---|
| `.agents/mainframe-workflow/` | This repo | Replaced, and locked |
| `.agents/skills/mf-*/` | This repo | Replaced, and locked |
| `.claude/skills/mf-*/` | This repo | Replaced, and locked |
| `.agents/workflow.md` | The project | Created if missing, never overwritten |
| `AGENTS.md` | The project | Created if missing, otherwise the pointer line is printed |
| `CLAUDE.md` | The project | Never touched. With `claude` skills, a reminder is printed if it does not mention `AGENTS.md` |

`.agents/mainframe-workflow/.lock` records the version and a hash of every file this repo owns. Sync removes everything in the old lock before copying, so files dropped upstream go away. Sync warns if the source is not at the tag for its `VERSION`, or if any file it wrote is gitignored in the project.

## What protect does

`scripts/protect.sh <owner/repo>` needs `gh`, signed in as a repo admin. It is safe to run again, and it is not copied into projects. It reads the result back from GitHub and fails if the rules are not active.

- Adds a `mainframe-workflow` ruleset on the default branch: PRs required, linear history, squash merge only, no approvals needed, and nobody can bypass it.
- Turns off merge commits and rebase merging, and turns on deletion of merged branches.

Other rulesets stay in place, but this one applies on top of them, so any bypass they grant stops working for these rules. Anything that pushes straight to the default branch, such as a release job, has to go through a PR instead, or stop writing there: a release job can derive the version from tags and push only a tag. Merge commits already in history stay there: the rule holds from the day it is applied.

## Why a copy, not a submodule

Fresh worktrees and cloud agents do not see submodule contents, and they are the ones that most need to read the workflow. A pinned copy is in every checkout. The lock keeps the copy honest.

## What the check covers

`scripts/check.sh [--base <ref>]` runs from anywhere in the project. The base defaults to `origin/HEAD`, then `origin/main`, then `main`. Untracked files count, so it works before commit.

Only files added or changed since the merge base count, so history never needs migrating. Moving a file counts as changing it. `README.md`, `index.md` and `TEMPLATE.md` are skipped, and a blank key in the config skips its check.

| Target | Fails when |
|---|---|
| Install | `.agents/workflow.md` or the lock is missing |
| Vendored files | A locked file is missing or changed, or an unlocked file sits in `.agents/mainframe-workflow/` |
| Added decision | Bad name for `decision_naming`, a number already used here or on the base, or no `**Status:**` or `## Decision` / `## The decision` |
| Added proposal | No `## Problem`, or no `## Scenarios` with at least one bullet |
| Added plan | Not named `YYYY-MM-DD-slug.md`, or no `**Status:**` or `## Steps` |
| Added log | Not dated, no frontmatter `summary:`, or no `## State changes` when `state` or `milestones` is set |
| State file or milestones | Changed on a branch whose name lacks `state-sync`, beyond repointing links, except on the branch that installs the workflow. CI's `GITHUB_HEAD_REF` names the branch |
| Added or changed file in those folders | A relative link does not resolve. URLs, anchors and code are skipped |

The state file going over `state_max_lines` is a warning only. So is a newer `v*` tag on this repo than the project's `VERSION`: check reads the tags with `git ls-remote`, and skips quietly with no network. `MAINFRAME_WORKFLOW_REMOTE` points it elsewhere, and an empty value turns it off.

`check.sh --pending` prints the `## State changes` of every log added since the last commit whose subject starts `State: sync`, or since the install before the first sync. See [State sync](workflow/state-sync.md).

## Update a project

An agent keeps a project current by itself. A SessionStart hook in the project's `.claude/settings.json` runs `scripts/behind.sh` when a session starts; if a newer release exists, it tells the agent to follow [Update](workflow/update.md) (`mf-update`), which opens the update as its own PR from a temporary worktree, leaving the checkout untouched. Projects set up by [New project](workflow/new-project.md) have the hook; add it to an older one by hand:

```json
{
  "hooks": {
    "SessionStart": [
      { "matcher": "startup", "hooks": [{ "type": "command", "command": "bash \"$CLAUDE_PROJECT_DIR/.agents/mainframe-workflow/scripts/behind.sh\"" }] }
    ]
  }
}
```

By hand: pull a newer tag here, run sync again, review the diff and commit. Sync never touches `.agents/workflow.md`, so add any new key from [the template](templates/workflow.md) by hand. A missing key counts as blank. 1.2.0 added `milestones`. If the check says a file was edited by hand, make the change in this repo and release it. A sync puts the vendored copy back.

## Develop this repo

`tests/run.sh` builds throwaway git repos and runs `sync.sh` and `check.sh` end to end. It runs `protect.sh` against a stand-in for `gh`, so the ruleset payload is only proven by applying it to a real repo. CI runs it on Ubuntu and on macOS, whose `/bin/bash` 3.2 is the portability test, so the scripts avoid `mapfile`, associative arrays and `readlink -f`.

To release, bump `VERSION` in the PR. When it lands on `main`, the `tag` workflow tags that commit `v<VERSION>` if the tag does not exist yet.

## License

[MIT](LICENSE)
