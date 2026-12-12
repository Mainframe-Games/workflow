# State sync

The state file and the milestones are shared. When feature branches edit them, every merge leaves the other open branches in conflict on the same lines. So feature work never edits them. Its status changes go in its PR description, and a state sync applies them.

## On a feature branch

- Do not edit the state file or the milestones. `check.sh` fails a branch that does, unless the branch name contains `state-sync`.
- Write each status change under a `## State changes` heading in the PR description, said exactly: `milestones G8a: 🚧 → ✅ (foliage done)`, `state: add gotcha …`, `milestones: add row G21 …`. Write `None.` when there are none.
- One exception: a branch that moves or renames a doc repoints the links to it in those files, and changes nothing else on those lines. The check allows a change to link targets only.

## Reading state

Read the state file and the milestones, then run `bash $WF/scripts/check.sh --pending`. It needs `gh`, signed in. It prints the State changes of every PR merged since the last sync, read from each squash-merged commit's PR description. Those are true, though the two files do not show them yet. PRs merged before workflow 2.1.0 kept theirs in a log in the project's old `docs/logs/`: where `--pending` shows such a PR with no State changes section, read its log.

## Running a sync

Run one when the owner asks, and before a release.

1. Start from an up-to-date default branch, on a branch whose name contains `state-sync`, such as `feature/state-sync-YYYY-MM-DD`.
2. Run `check.sh --pending`.
3. Apply every pending change to the two files, and nothing else. Where two PRs touch the same row, use judgement and say so in the PR.
4. Title the PR, and so the merged commit, `State: sync`. A leading `_` is fine, for a project that marks changes players never see that way. The next `--pending` counts from that commit.

Only one sync is open at a time, so a sync never conflicts.

## The state file

It holds only what is true and changes slowly: one fact per line. No dates, PR numbers, "in review" notes, test counts or feature lists. Per-feature status lives in the milestones.
