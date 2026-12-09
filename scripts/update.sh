#!/usr/bin/env bash
# Update a project to this checkout's workflow release, as a branch and PR of
# its own (workflow/update.md). The sync runs in a temporary worktree off the
# project's default branch, so its checkout, branch and uncommitted files are
# never touched. A project without the workflow, already on this version, or
# with the update branch already pushed is skipped. Needs git, and gh signed in.
# Bash 3.2 safe: macOS still ships it.
set -uo pipefail

usage() {
  echo "usage: update.sh [project]" >&2
  exit 2
}

die() {
  echo "update: $*" >&2
  exit 1
}

[ $# -le 1 ] || usage
project=${1:-.}
case "$project" in -*) usage ;; esac

command -v gh >/dev/null 2>&1 || die "need gh"
source_dir=$(cd "$(dirname "$0")/.." && pwd -P)
version=$(tr -d '[:space:]' < "$source_dir/VERSION")
branch=workflow-v$version

# The frontmatter keys of a workflow.md, one per line.
keys() { # <file>
  tr -d '\r' < "$1" | awk '
    NR == 1 { if ($0 !~ /^---[ \t]*$/) exit; next }
    /^---[ \t]*$/ { exit }
    /^[a-z_]+:/ { sub(/:.*/, ""); print }
  ' | sort
}

update_one() { # <project>
  local project=$1 vendored current default tmp wt missing body
  vendored=$project/.agents/mainframe-workflow/VERSION
  if [ ! -f "$vendored" ]; then
    echo "skip $project: no workflow"
    return 0
  fi
  current=$(tr -d '[:space:]' < "$vendored")
  if [ "$current" = "$version" ]; then
    echo "skip $project: already $version"
    return 0
  fi

  git -C "$project" fetch -q origin || { echo "update: $project: fetch failed" >&2; return 1; }
  if git -C "$project" ls-remote --exit-code --heads origin "$branch" >/dev/null 2>&1; then
    echo "skip $project: $branch already pushed"
    return 0
  fi
  default=$(git -C "$project" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null)
  default=${default#origin/}
  [ -n "$default" ] || { echo "update: $project: no origin/HEAD; run git remote set-head origin -a" >&2; return 1; }

  tmp=$(mktemp -d "${TMPDIR:-/tmp}/mainframe-update.XXXXXX")
  wt=$tmp/project
  git -C "$project" worktree add -q -b "$branch" "$wt" "origin/$default" ||
    { echo "update: $project: worktree failed; delete branch $branch if a run broke off" >&2; rm -rf "$tmp"; return 1; }

  if ! "$BASH" "$source_dir/scripts/sync.sh" "$wt" >/dev/null ||
    ! git -C "$wt" add -A ||
    ! git -C "$wt" commit -qm "Update the Mainframe workflow to v$version"; then
    echo "update: $project: sync or commit failed; worktree left at $wt" >&2
    return 1
  fi

  missing=$(comm -23 <(keys "$source_dir/templates/workflow.md") <(keys "$wt/.agents/workflow.md"))
  body="Updates the vendored [Mainframe workflow](https://github.com/Mainframe-Games/workflow/tree/v$version) from v$current to v$version with \`scripts/sync.sh\`. Opened by \`update.sh\`."
  if [ -n "$missing" ]; then
    body="$body

New keys for \`.agents/workflow.md\`, which sync never edits (blank means off): $(printf '`%s` ' $missing)"
  fi

  if ! git -C "$wt" push -q -u origin "$branch" ||
    ! (cd "$wt" && gh pr create --base "$default" --head "$branch" \
      --title "Update the Mainframe workflow to v$version" --body "$body"); then
    echo "update: $project: push or PR failed; worktree left at $wt" >&2
    return 1
  fi
  git -C "$project" worktree remove "$wt" && rm -rf "$tmp"
}

update_one "$project" || exit 1
