# Mainframe Workflow

The development workflow for Mainframe Games projects: how work is sized, proposed, planned, decided and shipped. It is plain Markdown that a person or an agent can follow, thin skills that point at that Markdown, one check script for CI, and one script that has GitHub enforce the Git rules. It installs once per machine as a Claude Code plugin; projects hold only their own config.

Why it is the way it is, and what comes next, is in [docs/](docs/index.md).

**Agent support:** only Claude Code is tested. The pages are plain Markdown and the skills are plain `SKILL.md` folders, so another agent can read them from a clone of this repo ([Setup](workflow/setup.md)), but that is untested.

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
| State sync | [state-sync.md](workflow/state-sync.md) | `mf-state-sync` | The owner asks, and before a release |
| Setup | [setup.md](workflow/setup.md) | `mf-setup` | Once per machine: the workflow plugin and the companion skills installed |

## Install it on a machine

Once per machine, not per project:

```bash
claude plugin marketplace add Mainframe-Games/workflow
claude plugin install mainframe-workflow@mainframe
```

Restart Claude Code, then run `mf-setup` in any session: it installs the [companion skills](workflow/README.md#companion-skills). Every `mf-*` skill then works in every project. A project's `.claude/settings.json` also names the marketplace and enables the plugin, so Claude Code offers the install to anyone who opens the project without it, cloud sessions included.

A release is a new plugin version: `claude plugin marketplace update mainframe`, then `claude plugin update mainframe-workflow@mainframe`, or turn on auto-update for the `mainframe` marketplace in `/plugin`. Projects need no change for it.

Scripts outside an agent session, such as a `justfile` recipe, find the workflow at a path that does not change between releases: the marketplace's clone. `MAINFRAME_WORKFLOW` overrides it, for another agent's clone or a checkout:

```just
state-pending:
    bash "${MAINFRAME_WORKFLOW:-$HOME/.claude/plugins/marketplaces/mainframe}/scripts/check.sh" --pending
```

## Add it to a project

Run `mf-new-project` in the project, or follow [New project](workflow/new-project.md) by hand. It writes only files the project owns:

| Path | What it holds |
|---|---|
| `.agents/workflow.md` | The project's paths, gates and shipping rules |
| `AGENTS.md` | Project instructions, with one line pointing at the workflow. `CLAUDE.md` holds only `@AGENTS.md` |
| `.claude/settings.json` | Auto memory off, the workflow plugin enabled, and its pages readable without a prompt |
| The scaffold | `art/`, `docs/` and its site, `game/`, `builds/`, `tools/`, LFS types |

Then:

1. Protect the repo: run `bash scripts/protect.sh owner/repo` from a clone of this repo. See [what protect does](#what-protect-does).
2. Add the check to CI, pinned to a release. It needs history to find the merge base:

```yaml
on: pull_request
jobs:
  workflow:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
        with:
          fetch-depth: 0
      - run: git clone -q --depth 1 --branch v2.1.1 https://github.com/Mainframe-Games/workflow.git "$RUNNER_TEMP/workflow"
      - run: bash "$RUNNER_TEMP/workflow/scripts/check.sh" --base origin/${{ github.base_ref }}
```

Bump the tag there only to take a change to `check.sh`; skills and pages reach the project through the plugin.

## Move a project from 1.x

1.x copied the workflow into each project. In one PR:

1. Delete `.agents/mainframe-workflow/`, and the `mf-*` folders in `.agents/skills/` and `.claude/skills/`.
2. In `.claude/settings.json`, remove the SessionStart hook that ran `behind.sh`, and add `extraKnownMarketplaces`, `enabledPlugins` and the `Read` rule in `permissions.allow` from [the template](templates/new-project/.claude/settings.json).
3. In `AGENTS.md`, replace the line that points at `.agents/mainframe-workflow/workflow/README.md` with the one in [the template](templates/AGENTS.md). Do the same for any other mention of `.agents/mainframe-workflow/`: `$WF` in `.agents/workflow.md`, the path [above](#install-it-on-a-machine) in a `justfile`.
4. In CI, run `check.sh` from a clone at a tag, as above.

## Move a project from logs (2.0 to 2.1)

2.1 stops writing a log per piece of work ([decision](docs/decisions/2026-12-12-no-logs.md)). Nothing breaks: `check.sh` ignores the `logs` key, so delete it from `.agents/workflow.md` when convenient. Keep `docs/logs/` as a read-only archive, and drop it from any memory index. Run a [state sync](workflow/state-sync.md) soon after: `--pending` no longer reads logs, so it shows a PR merged before 2.1 with no State changes section. Read that PR's log instead.

## What protect does

`scripts/protect.sh <owner/repo>` needs `gh`, signed in as a repo admin. It is safe to run again, and it is not copied into projects. It reads the result back from GitHub and fails if the rules are not active.

- Adds a `mainframe-workflow` ruleset on the default branch: PRs required, linear history, squash merge only, no approvals needed, and nobody can bypass it.
- Turns off merge commits and rebase merging, and turns on deletion of merged branches.

Other rulesets stay in place, but this one applies on top of them, so any bypass they grant stops working for these rules. Anything that pushes straight to the default branch, such as a release job, has to go through a PR instead, or stop writing there: a release job can derive the version from tags and push only a tag. Merge commits already in history stay there: the rule holds from the day it is applied.

## What the check covers

`scripts/check.sh [--base <ref>]` runs from anywhere in the project. The base defaults to `origin/HEAD`, then `origin/main`, then `main`. Untracked files count, so it works before commit.

Only files added or changed since the merge base count, so history never needs migrating. Moving a file counts as changing it. `README.md`, `index.md` and `TEMPLATE.md` are skipped, and a blank key in the config skips its check. An older config's `logs` key is ignored.

| Target | Fails when |
|---|---|
| Config | `.agents/workflow.md` is missing, has no frontmatter, or a key has a bad value |
| Added decision | Bad name for `decision_naming`, a number already used here or on the base, or no `**Status:**` or `## Decision` / `## The decision` |
| Added proposal | No `## Problem`, or no `## Scenarios` with at least one bullet |
| Added plan | Not named `YYYY-MM-DD-slug.md`, or no `**Status:**` or `## Steps` |
| State file or milestones | Changed on a branch whose name lacks `state-sync`, beyond repointing links, except on the branch that installs the workflow. CI's `GITHUB_HEAD_REF` names the branch |
| Added or changed file in those folders | A relative link does not resolve. URLs, anchors and code are skipped |

The state file going over `state_max_lines` is a warning only.

`check.sh --pending` prints the `## State changes` section of the PR description of every commit since the last one whose subject starts `State: sync` (or `_State: sync`), or, before the first sync, since the commit that added `.agents/workflow.md`. PRs squash-merge, so it takes the PR number from the `(#N)` that ends each subject, and reads the description with `gh`, which must be signed in. See [State sync](workflow/state-sync.md).

## Develop this repo

`tests/run.sh` builds throwaway git repos and runs `check.sh` end to end. It runs `protect.sh` against a stand-in for `gh`, so the ruleset payload is only proven by applying it to a real repo. CI runs it on Ubuntu and on macOS, whose `/bin/bash` 3.2 is the portability test, so the scripts avoid `mapfile`, associative arrays and `readlink -f`.

To release, bump `version` in `.claude-plugin/plugin.json` in the PR. When it lands on `main`, the `tag` workflow tags that commit `v<version>` if the tag does not exist yet, and installed plugins see the new version on their next marketplace update.

## License

[MIT](LICENSE)
