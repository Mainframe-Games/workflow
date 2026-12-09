#!/usr/bin/env bash
# End-to-end tests for sync.sh and check.sh, run in throwaway git repos.
# Bash 3.2 safe: CI runs this under macOS /bin/bash on purpose. The scripts
# under test run with the same interpreter as this file.
set -u

source_dir=$(cd "$(dirname "$0")/.." && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/mainframe-workflow.XXXXXX")
trap 'rm -rf "$work"' EXIT

export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
# CI sets this on pull requests; check.sh reads it as the branch name.
unset GITHUB_HEAD_REF
# No network in tests: the version check reads a local stand-in when a test sets one.
export MAINFRAME_WORKFLOW_REMOTE=

passed=0
failed=0

pass() {
  passed=$((passed + 1))
}

fail() { # <name> <detail>
  failed=$((failed + 1))
  echo "FAIL: $1"
  echo "$2" | sed 's/^/    /'
}

sync() {
  "$BASH" "$source_dir/scripts/sync.sh" "$@"
}

check() {
  output=$("$BASH" .agents/mainframe-workflow/scripts/check.sh "$@" 2>&1)
  status=$?
}

expect_pass() { # <name> [check args]
  local name=$1
  shift
  check "$@"
  if [ "$status" -eq 0 ]; then pass; else fail "$name" "exit $status: $output"; fi
}

expect_fail() { # <name> <message> [check args]
  local name=$1 message=$2
  shift 2
  check "$@"
  if [ "$status" -eq 1 ] && grep -qF -- "$message" <<< "$output"; then
    pass
  else
    fail "$name" "exit $status, wanted '$message': $output"
  fi
}

expect() { # <name> <command...>
  local name=$1
  shift
  if "$@"; then pass; else fail "$name" "failed: $*"; fi
}

expect_not() { # <name> <command...>
  local name=$1
  shift
  if "$@"; then fail "$name" "should fail: $*"; else pass; fi
}

contains() { # <text> <message>
  grep -qF -- "$2" <<< "$1"
}

set_config() { # <key> <value>
  awk -v key="$1" -v value="$2" '
    index($0, key ":") == 1 { print key ": " value; next }
    { print }
  ' .agents/workflow.md > .agents/workflow.md.new
  mv .agents/workflow.md.new .agents/workflow.md
}

to_crlf() { # <file...>
  local file
  for file in "$@"; do
    awk '{ printf "%s\r\n", $0 }' "$file" > "$file.new"
    mv "$file.new" "$file"
  done
}

good_decision() { # <file>
  printf '# Title\n\n**Status:** accepted\n\n## Decision\n\nDo it.\n' > "$1"
}

good_proposal() { # <file>
  printf '# Title\n\n## Problem\n\nWhy.\n\n## Scenarios\n\n- Given a, when b, then c. Test: `T`.\n\n## Testing\n' > "$1"
}

good_plan() { # <file>
  printf '# Title\n\n**Status:** in progress\n\n## Steps\n\n- [ ] Step.\n' > "$1"
}

good_log() { # <file>
  printf -- '---\nsummary: >-\n  Short.\n---\n\n# 2026-01-02: Title\n\n## State changes\n\n- milestones M1: done.\n' > "$1"
}

# A repo with old files that break every rule, on main, with a branch off it.
fixture=$work/fixture
mkdir -p "$fixture"
cd "$fixture" || exit 1
git init -q
git symbolic-ref HEAD refs/heads/main
mkdir -p docs/decisions docs/proposals docs/plans docs/logs
printf 'old\n' > docs/decisions/Old_Decision.md
printf 'old\n' > docs/decisions/0001-first.md
printf 'old\n' > docs/proposals/old.md
printf 'old\n' > docs/plans/old-plan.md
printf 'old [gone](missing.md)\n' > docs/logs/old-log.md
printf 'Fact. See [the doc](a.md).\n' > docs/state.md
printf '| M1 | todo |\n' > docs/milestones.md
sync . >/dev/null 2>&1 || { echo "sync failed in the fixture"; exit 1; }
git add -A
git commit -qm base
git checkout -qb feature

new_case() {
  cd "$work" || exit 1
  rm -rf case
  cp -R "$fixture" case
  cd case || exit 1
}

new_project() {
  cd "$work" || exit 1
  rm -rf project
  mkdir project
  cd project || exit 1
  git init -q
}

# check.sh: a clean repo and history

new_case
expect_pass "clean repo passes"

new_case
good_decision docs/decisions/0002-next.md
good_proposal docs/proposals/thing.md
good_plan docs/plans/2026-01-02-thing.md
good_log docs/logs/2026-01-02-thing.md
good_log docs/logs/2026-01-03.md
expect_pass "good untracked files pass"
git add -A
git commit -qm next
expect_pass "good committed files pass"

new_case
printf 'edited, still no headers\n' >> docs/decisions/Old_Decision.md
printf 'edited\n' >> docs/plans/old-plan.md
expect_pass "changing an old file does not apply the added-file rules"

new_case
git mv docs/plans/old-plan.md docs/plans/old-plan-moved.md
expect_pass "renaming an old file passes"

new_case
git checkout -q main
git rm -q docs/logs/old-log.md
git commit -qm "drop old log"
git checkout -q feature
expect_pass "base is compared at the merge base"

new_case
printf 'x\n' > docs/plans/notes.txt
printf 'x\n' > docs/decisions/README.md
printf 'x\n' > docs/proposals/index.md
printf 'x\n' > docs/plans/TEMPLATE.md
expect_pass "non-Markdown, README, index and TEMPLATE are skipped"

new_case
mkdir sub
output=$(cd sub && "$BASH" ../.agents/mainframe-workflow/scripts/check.sh 2>&1)
status=$?
expect "runs from a subfolder" [ "$status" -eq 0 ]

# check.sh: the install

new_case
rm .agents/workflow.md
expect_fail "missing config fails" ".agents/workflow.md missing"

new_case
printf 'no frontmatter\n' > .agents/workflow.md
expect_fail "config without frontmatter fails" "no frontmatter"

new_case
rm .agents/mainframe-workflow/.lock
expect_fail "missing lock fails" ".lock missing"

new_case
rm .agents/mainframe-workflow/workflow/ship.md
expect_fail "missing locked file fails" "ship.md: locked file missing; edited by hand, fix upstream"

new_case
rm .claude/skills/mf-ship/SKILL.md
expect_fail "missing locked skill fails" "mf-ship/SKILL.md: locked file missing"

new_case
printf 'tweak\n' >> .agents/mainframe-workflow/workflow/ship.md
expect_fail "hand-edited vendored file fails" "ship.md: hash differs from the lock; edited by hand, fix upstream"

new_case
printf 'tweak\n' >> .agents/skills/mf-plan/SKILL.md
expect_fail "hand-edited vendored skill fails" "mf-plan/SKILL.md: hash differs"

new_case
printf 'extra\n' > .agents/mainframe-workflow/workflow/extra.md
expect_fail "unlocked vendored file fails" "extra.md: not in the lock"

new_case
mkdir -p .agents/skills/own
printf 'own\n' > .agents/skills/own/SKILL.md
expect_pass "project-owned skill beside the vendored ones passes"

new_case
to_crlf .agents/mainframe-workflow/workflow/*.md .agents/mainframe-workflow/VERSION \
  .agents/skills/mf-plan/SKILL.md .agents/mainframe-workflow/.lock .agents/workflow.md
expect_pass "CRLF does not fail the lock"
good_decision docs/decisions/0002-next.md
good_log docs/logs/2026-01-02.md
to_crlf docs/decisions/0002-next.md docs/logs/2026-01-02.md
expect_pass "CRLF added files pass"
printf 'tweak\r\n' >> .agents/mainframe-workflow/workflow/ship.md
expect_fail "CRLF does not hide an edit" "ship.md: hash differs"

# check.sh: decisions

new_case
good_decision docs/decisions/Bad_Name.md
expect_fail "numbered: bad name fails" "bad decision name, want NNNN-slug.md"

new_case
good_decision docs/decisions/2026-01-02-thing.md
expect_fail "numbered: a date is not a number" "bad decision name, want NNNN-slug.md"

new_case
good_decision docs/decisions/0001-again.md
expect_fail "duplicate number fails" "duplicate number, also used by 0001-first.md"

new_case
good_decision docs/decisions/0002-a.md
good_decision docs/decisions/0002-b.md
expect_fail "two added with one number fail" "duplicate number"

new_case
git checkout -q main
good_decision docs/decisions/0002-landed.md
git add -A
git commit -qm landed
git checkout -q feature
good_decision docs/decisions/0002-mine.md
expect_fail "number taken on the base fails" "duplicate number, also used by 0002-landed.md"

new_case
printf '# T\n\n## Decision\n\nx\n' > docs/decisions/0002-next.md
expect_fail "decision without status fails" "decision missing **Status:**"

new_case
printf '# T\n\n**Status:** accepted\n\n## Context\n' > docs/decisions/0002-next.md
expect_fail "decision without heading fails" "decision missing ## Decision"

new_case
printf '# T\n\n```\n**Status:** accepted\n\n## Decision\n```\n' > docs/decisions/0002-next.md
expect_fail "fenced headings do not count" "decision missing ## Decision"

new_case
printf '# T\n\n**Status:** accepted\n\n## The decision\n\nx\n' > docs/decisions/0002-next.md
expect_pass "## The decision is accepted"

new_case
set_config decision_naming dated
good_decision docs/decisions/2026-01-02-thing.md
expect_pass "dated: good name passes"
good_decision docs/decisions/0002-next.md
expect_fail "dated: bad name fails" "bad decision name, want YYYY-MM-DD-slug.md"

new_case
set_config decision_naming slug
good_decision docs/decisions/some-thing.md
expect_pass "slug: good name passes"
good_decision docs/decisions/Some_Thing.md
expect_fail "slug: bad name fails" "bad decision name, want slug.md"

new_case
set_config decision_naming numberd
expect_fail "bad decision_naming fails" "bad decision_naming: numberd"

new_case
set_config decision_naming ""
good_decision docs/decisions/Any_Name.md
expect_pass "blank decision_naming skips the name check"
printf 'x\n' > docs/decisions/Other.md
expect_fail "blank decision_naming keeps the content checks" "decision missing **Status:**"

new_case
set_config decisions ""
printf 'x\n' > docs/decisions/Bad_Name.md
expect_pass "blank decisions skips decisions"

# check.sh: proposals

new_case
printf '# T\n\n## Scenarios\n\n- Given a.\n' > docs/proposals/thing.md
expect_fail "proposal without Problem fails" "proposal missing ## Problem"

new_case
printf '# T\n\n## Problem\n\nx\n' > docs/proposals/thing.md
expect_fail "proposal without Scenarios fails" "needs ## Scenarios"

new_case
printf '# T\n\n## Problem\n\nx\n\n## Scenarios\n\nNone yet.\n\n## Testing\n\n- Not a scenario.\n' > docs/proposals/thing.md
expect_fail "proposal without a scenario bullet fails" "needs ## Scenarios"

new_case
printf '# T\n\n## Problem\n\nx\n\n## Scenarios\n\n### Phase one\n\n- Given a.\n' > docs/proposals/thing.md
expect_pass "scenario bullets under a subheading count"

new_case
set_config proposals ""
printf 'x\n' > docs/proposals/thing.md
expect_pass "blank proposals skips proposals"

# check.sh: plans

new_case
good_plan docs/plans/thing.md
expect_fail "plan without a date fails" "bad plan name, want YYYY-MM-DD-slug.md"

new_case
printf '# T\n\n## Steps\n\n- [ ] x\n' > docs/plans/2026-01-02-thing.md
expect_fail "plan without status fails" "plan missing **Status:**"

new_case
printf '# T\n\n**Status:** in progress\n' > docs/plans/2026-01-02-thing.md
expect_fail "plan without steps fails" "plan missing ## Steps"

new_case
set_config plans ""
printf 'x\n' > docs/plans/thing.md
expect_pass "blank plans skips plans"

# check.sh: logs

new_case
good_log docs/logs/thing.md
expect_fail "log without a date fails" "bad log name"

new_case
printf '# 2026-01-02: Title\n' > docs/logs/2026-01-02.md
expect_fail "log without frontmatter fails" "log missing frontmatter summary:"

new_case
printf -- '---\ntitle: x\n---\n\nsummary: not frontmatter\n' > docs/logs/2026-01-02.md
expect_fail "summary outside frontmatter fails" "log missing frontmatter summary:"

new_case
printf -- '---\nsummary: x\n' > docs/logs/2026-01-02.md
expect_fail "unclosed frontmatter fails" "log missing frontmatter summary:"

new_case
set_config logs ""
printf 'x\n' > docs/logs/thing.md
expect_pass "blank logs skips logs"

# check.sh: links

new_case
good_plan docs/plans/2026-01-02-thing.md
good_log docs/logs/2026-01-02.md
printf '[plan](../plans/2026-01-02-thing.md) [anchored](../plans/2026-01-02-thing.md#steps) ![i](../plans/old-plan.md "title")\n' >> docs/logs/2026-01-02.md
printf '[url](https://example.com/x) [mail](mailto:a@example.com) [here](#top) [abs](/docs/gone.md)\n' >> docs/logs/2026-01-02.md
printf '`[code](gone.md)`\n\n```\n[fence](gone.md)\n```\n' >> docs/logs/2026-01-02.md
expect_pass "good links, URLs, anchors and code are fine"

new_case
good_log docs/logs/2026-01-02.md
printf '[gone](gone.md)\n' >> docs/logs/2026-01-02.md
expect_fail "broken link in an added file fails" "broken link: gone.md"

new_case
printf '[gone](../plans/gone.md#steps)\n' >> docs/decisions/0001-first.md
expect_fail "broken link in a changed file fails" "broken link: ../plans/gone.md"

new_case
git mv docs/logs/old-log.md docs/logs/moved.md
expect_fail "broken link in a moved file fails" "broken link: missing.md"

new_case
good_log docs/logs/2026-01-02.md
printf 'x\n' > "docs/logs/my file.md"
printf '[spaced](my%%20file.md) [angled](<my file.md>)\n' >> docs/logs/2026-01-02.md
expect_fail "spaced names resolve, the odd one out fails" "bad log name"
expect_not "spaced links are not broken" contains "$output" "broken link"

new_case
good_decision docs/decisions/README.md
printf '[gone](gone.md)\n' >> docs/decisions/README.md
expect_pass "skipped files are not link checked"

# check.sh: state

new_case
git checkout -qb state-sync
printf 'one\ntwo\nthree\n' > docs/state.md
set_config state_max_lines 2
expect_pass "state over the limit only warns"
expect "state over the limit prints a warning" contains "$output" "warning: docs/state.md: 3 lines"

new_case
git checkout -qb state-sync
printf 'one\ntwo\nthree\n' > docs/state.md
set_config state_max_lines ""
expect_pass "blank state_max_lines skips the warning"
expect_not "blank state_max_lines prints nothing" contains "$output" "warning"

# check.sh: state sync

new_case
printf 'More.\n' >> docs/state.md
expect_fail "editing the state file outside a sync fails" "docs/state.md: edited outside a state sync"

new_case
printf '| M1 | done |\n' > docs/milestones.md
git add -A
git commit -qm tick
expect_fail "a committed milestones edit fails" "docs/milestones.md: edited outside a state sync"

new_case
git checkout -qb fix/state-sync-2026-01-02
printf 'More.\n' >> docs/state.md
printf '| M1 | done |\n' > docs/milestones.md
expect_pass "a state-sync branch may edit both"

new_case
printf 'More.\n' >> docs/state.md
output=$(GITHUB_HEAD_REF=state-sync-x "$BASH" .agents/mainframe-workflow/scripts/check.sh 2>&1)
status=$?
expect "CI's GITHUB_HEAD_REF names the branch" [ "$status" -eq 0 ]

# new-project.md: the install branch

new_project
git symbolic-ref HEAD refs/heads/main
mkdir docs
printf '# Mine\n' > docs/index.md
git add -A
git commit -qm init
git checkout -qb feature/new-project
sync . >/dev/null 2>&1
cp -Rn .agents/mainframe-workflow/templates/new-project/. . 2>/dev/null
set_config state docs/state.md
set_config milestones docs/milestones.md
expect_pass "the install branch may create the state file and the milestones"
expect "the scaffold brings the docs site" [ -f docs-site/astro.config.mjs ]
expect "the scaffold brings the state file" [ -f docs/state.md ]
expect "the scaffold keeps the project's own files" grep -qx '# Mine' docs/index.md
expect "the docs recipes are vendored" [ -f .agents/mainframe-workflow/templates/docs.just ]
git add -A
git commit -qm install
git checkout -q main
git merge -q --ff-only feature/new-project
git checkout -qb feature/next
printf -- '- More.\n' >> docs/state.md
expect_fail "after the install, a feature branch may not edit the state file" "edited outside a state sync"

# The project layout, LFS and engine gates: a project set up by new-project.md
layout_project() {
  new_project
  git symbolic-ref HEAD refs/heads/main
  git commit -q --allow-empty -m init
  git checkout -qb feature/new-project
  sync . >/dev/null 2>&1
  cp -Rn .agents/mainframe-workflow/templates/new-project/. . 2>/dev/null
  cat .agents/mainframe-workflow/templates/gitignore >> .gitignore
  cat .agents/mainframe-workflow/templates/gitattributes >> .gitattributes
  set_config decisions docs/decisions
  set_config plans docs/plans
  set_config logs docs/logs
  set_config state docs/state.md
  set_config milestones docs/milestones.md
  set_config layout standard
  set_config lfs required
}

layout_project
expect_pass "the scaffold passes its own layout and LFS gates"
expect "the scaffold turns off auto memory" grep -q '"autoMemoryEnabled": false' .claude/settings.json
expect "the scaffold brings the vault" [ -f docs/.obsidian/app.json ]

layout_project
rmdir tools 2>/dev/null || rm -rf tools
expect_fail "layout needs tools/" "tools/ missing"

layout_project
mkdir -p builds
printf 'x\n' > builds/game.txt
git add -f builds/game.txt
expect_fail "builds/ stays out of git" "builds/: tracked files"

layout_project
printf '{}\n' > .claude/settings.json
expect_fail "layout needs auto memory off" "autoMemoryEnabled"
expect_fail "layout needs the update hook" "no SessionStart hook running behind.sh"

layout_project
set_config layout odd
expect_fail "a bad layout value fails" "bad layout: odd"

layout_project
printf -- '---\ntype: gotcha\nsummary: Short.\n---\n\n# Ok\n\nSee [[milestones]].\n' > docs/notes/good-note.md
expect_pass "a good note passes"
printf -- '---\ntype: idea\nsummary: Short.\n---\n\n# Bad\n' > docs/notes/bad-type.md
expect_fail "a note needs a known type" "note needs frontmatter type"
rm docs/notes/bad-type.md
printf -- '---\ntype: gotcha\n---\n\n# Bad\n' > docs/notes/no-summary.md
expect_fail "a note needs a summary" "note missing frontmatter summary"
rm docs/notes/no-summary.md
printf 'raw\n' > docs/inbox/thought.md
expect_fail "an inbox page is dated" "bad inbox name"

layout_project
mkdir -p docs/design docs/images
printf '# Physics\n' > docs/design/physics.md
printf 'x' > docs/images/shot.png
printf '# Note\n\n[[Physics|the physics]], [[design/physics#Bodies]], [[#Here]], ![[shot.png]], `[[not-a-link]]`.\n' > docs/design/links.md
expect_pass "wikilinks resolve like Obsidian"
printf '# Bad\n\n[[nowhere]]\n' > docs/design/broken.md
expect_fail "a broken wikilink fails" "broken link: [[nowhere]]"
rm docs/design/broken.md
printf '# Other physics\n' > docs/notes/physics.md
expect_fail "an ambiguous wikilink fails" "ambiguous link: [[Physics]]"

layout_project
printf 'a\0b' > tools/blob.bin
expect_fail "a binary outside LFS fails" "tools/blob.bin: binary outside Git LFS"
rm tools/blob.bin
printf 'a\0b' > tools/icon.png
expect_pass "a binary under an LFS pattern passes"
set_config lfs ''
printf 'a\0b' > tools/blob.bin
expect_pass "without lfs: required, binaries pass"

layout_project
set_config engine mainframe
mkdir -p game/Game
printf '<Project>\n</Project>\n' > game/Game/Game.csproj
expect_fail "a Mainframe game needs the package" "no PackageReference to MainframeEngine"
printf '<Project>\n  <ItemGroup>\n    <PackageReference Include="MainframeEngine" Version="1.0.0" />\n  </ItemGroup>\n</Project>\n' > game/Game/Game.csproj
expect_pass "the engine package passes"
printf '<Project>\n  <ItemGroup>\n    <ProjectReference Include="../../engine/MainframeEngine/MainframeEngine.csproj" />\n  </ItemGroup>\n</Project>\n' > game/Game/Tools.csproj
expect_fail "a reference to an engine checkout fails" "ProjectReference to an engine checkout"
rm game/Game/Tools.csproj
printf '[submodule "engine"]\n\tpath = engine\n\turl = https://github.com/Mainframe-Games/mainframe-engine.git\n' > .gitmodules
expect_fail "an engine submodule fails" "an engine submodule"
printf '[submodule "x"]\n\tpath = x\n\turl = https://github.com/Mainframe-Games/mainframe-engine-showcase.git\n' > .gitmodules
expect_pass "another Mainframe submodule passes"

new_case
printf 'Fact. See [the doc](moved/a.md).\n' > docs/state.md
expect_pass "repointing a link passes"

new_case
set_config milestones ""
printf '| M1 | done |\n' > docs/milestones.md
expect_pass "blank milestones is not guarded"

new_case
printf -- '---\nsummary: x\n---\n\n# Log\n' > docs/logs/2026-01-02.md
expect_fail "log without State changes fails" "log missing ## State changes"

new_case
set_config state ""
set_config milestones ""
printf -- '---\nsummary: x\n---\n\n# Log\n' > docs/logs/2026-01-02.md
expect_pass "no state or milestones: State changes not needed"

# check.sh --pending

new_case
expect_pass "pending with nothing passes" --pending
expect "pending says nothing is pending" contains "$output" "nothing pending"
good_log docs/logs/2026-01-02-a.md
git add -A
git commit -qm a
printf -- '---\nsummary: x\n---\n\n# Log\n' > docs/logs/2026-01-03-b.md
expect_pass "pending passes" --pending
expect "pending counts from the install" contains "$output" "base"
expect "pending prints a log's State changes" contains "$output" "- milestones M1: done."
expect "pending lists untracked logs" contains "$output" "== docs/logs/2026-01-03-b.md"
expect "pending flags a log with none" contains "$output" "(no State changes section)"
expect_not "pending skips logs from before" contains "$output" "old-log.md"
git add -A
git commit -qm "State: sync (#9)"
good_log docs/logs/2026-01-04-c.md
expect_pass "pending after a sync passes" --pending
expect "pending counts from the last sync" contains "$output" "State: sync (#9)"
expect "pending lists logs after the sync" contains "$output" "2026-01-04-c.md"
expect_not "pending drops synced logs" contains "$output" "2026-01-02-a.md"

new_case
set_config logs ""
check --pending
expect "pending without logs fails" [ "$status" -eq 1 ]

# check.sh: newer release

upstream=$work/upstream
git init -q --bare "$upstream"
tag_upstream() { # <tag...>
  local tag
  for tag in "$@"; do
    git -C "$fixture" push -q "$upstream" "HEAD:refs/tags/$tag" 2>/dev/null
  done
}
version=$(tr -d '\r\n' < "$fixture/.agents/mainframe-workflow/VERSION")
major=${version%%.*}

new_case
tag_upstream "v$version" v0.9.0 vnot-a-version
MAINFRAME_WORKFLOW_REMOTE=$upstream expect_pass "current release passes"
expect_not "current release does not warn" contains "$output" "is behind"

new_case
tag_upstream "v$major.99.0" "v$major.100.0"
MAINFRAME_WORKFLOW_REMOTE=$upstream expect_pass "a newer release only warns"
expect "a newer release names the newest" contains "$output" "warning: workflow $version is behind v$major.100.0"
MAINFRAME_WORKFLOW_REMOTE=$upstream expect_pass "pending also warns" --pending
expect "pending names the newest release" contains "$output" "is behind v$major.100.0"

new_case
MAINFRAME_WORKFLOW_REMOTE=$work/nowhere expect_pass "an unreachable remote passes"
expect_not "an unreachable remote does not warn" contains "$output" "warning"

# check.sh: base

new_case
good_decision docs/decisions/Bad_Name.md
git add -A
git commit -qm bad
expect_fail "base defaults to main" "bad decision name"
git update-ref refs/remotes/origin/main HEAD
expect_pass "origin/main wins over main"
git update-ref -d refs/remotes/origin/main
git update-ref refs/remotes/origin/trunk HEAD
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/trunk
expect_pass "origin/HEAD wins"
git symbolic-ref -d refs/remotes/origin/HEAD

new_case
good_decision docs/decisions/Bad_Name.md
git add -A
git commit -qm bad
expect_pass "--base is honoured" --base HEAD
expect_pass "--base=ref is honoured" --base=HEAD
expect_fail "--base with a bad ref fails" "base not found: nope" --base nope

new_case
git branch -qD main
expect_fail "no base fails" "no base found"

# sync.sh

new_project
sync . >/dev/null 2>&1
expect "agents skills written" [ -f .agents/skills/mf-start/SKILL.md ]
expect "claude skills written" [ -f .claude/skills/mf-engine-bug/SKILL.md ]
expect "workflow written" [ -f .agents/mainframe-workflow/workflow/README.md ]
expect "templates written" [ -f .agents/mainframe-workflow/templates/AGENTS.md ]
expect "check written" [ -f .agents/mainframe-workflow/scripts/check.sh ]
expect "VERSION written" [ -f .agents/mainframe-workflow/VERSION ]
expect "config created" [ -f .agents/workflow.md ]
expect "AGENTS.md created" [ -f AGENTS.md ]
expect_not "CLAUDE.md not created" [ -e CLAUDE.md ]
expect_not "sync.sh not vendored" [ -e .agents/mainframe-workflow/scripts/sync.sh ]
expect "lock header" [ "$(head -n 1 .agents/mainframe-workflow/.lock)" = "# mainframe-workflow $(cat "$source_dir/VERSION")" ]
paths=$(tail -n +2 .agents/mainframe-workflow/.lock | sed 's/^[0-9a-f]\{64\}  //')
expect "lock lines are sha, two spaces, path" [ "$(tail -n +2 .agents/mainframe-workflow/.lock | grep -cvE '^[0-9a-f]{64}  [^ ]+$')" -eq 0 ]
expect "lock sorted with LC_ALL=C" [ "$paths" = "$(printf '%s\n' "$paths" | LC_ALL=C sort)" ]
expect_not "lock has no project-owned files" contains "$paths" ".agents/workflow.md"
expect "lock paths are relative" [ -z "$(printf '%s\n' "$paths" | grep '^/')" ]

new_project
sync . --agents claude >/dev/null 2>&1
expect "--agents claude writes claude" [ -f .claude/skills/mf-plan/SKILL.md ]
expect_not "--agents claude skips agents" [ -e .agents/skills ]
sync . --agents agents >/dev/null 2>&1
expect "--agents agents writes agents" [ -f .agents/skills/mf-plan/SKILL.md ]
expect_not "switching targets removes the old one" [ -e .claude ]

new_project
output=$(sync . --agents agents,cursor 2>&1)
status=$?
expect "unknown agent target exits 1" [ "$status" -eq 1 ]
expect "unknown agent target says so" contains "$output" "unknown agent target: 'cursor'"
expect_not "unknown agent target writes nothing" [ -e .agents ]
output=$(sync . --agents "" 2>&1)
expect "empty agent target fails" contains "$output" "no agent target given"
output=$(sync "$work/nowhere" 2>&1)
expect "missing project fails" contains "$output" "project not found"
output=$(sync 2>&1)
expect "no project prints usage" contains "$output" "usage: sync.sh"
output=$(sync . --nope 2>&1)
expect "unknown option prints usage" contains "$output" "usage: sync.sh"
output=$(sync "$source_dir" 2>&1)
expect "syncing onto this repo fails" contains "$output" "project is this repo"

new_project
sync . >/dev/null 2>&1
printf 'mine\n' > .agents/workflow.md
sync . >/dev/null 2>&1
expect "second sync keeps the config" [ "$(cat .agents/workflow.md)" = mine ]

new_project
printf '# Mine\n' > AGENTS.md
output=$(sync . 2>&1)
expect "existing AGENTS.md left alone" [ "$(cat AGENTS.md)" = "# Mine" ]
expect "missing pointer is printed" contains "$output" 'Read `.agents/workflow.md`'
sync . >/dev/null 2>&1
printf 'See `.agents/workflow.md`.\n' > AGENTS.md
output=$(sync . 2>&1)
expect_not "existing pointer prints nothing" contains "$output" "Add this line"

new_project
printf 'mine\n' > CLAUDE.md
output=$(sync . 2>&1)
expect "CLAUDE.md untouched" [ "$(cat CLAUDE.md)" = mine ]
expect "CLAUDE.md without AGENTS.md gets a reminder" contains "$output" "does not point to AGENTS.md"

new_project
output=$(sync . 2>&1)
expect "no CLAUDE.md gets a reminder" contains "$output" "@AGENTS.md"
expect_not "the reminder creates nothing" [ -e CLAUDE.md ]

new_project
printf '@AGENTS.md\n' > CLAUDE.md
output=$(sync . 2>&1)
expect_not "CLAUDE.md with the pointer gets no reminder" contains "$output" "does not point to AGENTS.md"

new_project
output=$(sync . --agents agents 2>&1)
expect_not "no reminder without claude skills" contains "$output" "does not point to AGENTS.md"

new_project
mkdir -p .agents/skills/own
printf 'own\n' > .agents/skills/own/SKILL.md
sync . >/dev/null 2>&1
sync . >/dev/null 2>&1
expect "project-owned skill survives sync" [ -f .agents/skills/own/SKILL.md ]

new_project
sync . >/dev/null 2>&1
printf 'tweak\n' >> .agents/mainframe-workflow/workflow/ship.md
sync . >/dev/null 2>&1
git add -A
git commit -qm base
expect_pass "sync repairs a hand edit" --base HEAD

new_project
sync . >/dev/null 2>&1
printf 'keep\n' > outside.md
printf 'keep\n' > ../outside.md
printf '%s  %s\n%s  %s\n%s  %s\n' x outside.md x ../outside.md x .agents/../outside.md \
  >> .agents/mainframe-workflow/.lock
output=$(sync . 2>&1)
expect "lock cannot delete project files" [ -f outside.md ]
expect "lock cannot delete outside the project" [ -f ../outside.md ]
expect "ignored lock paths warn" contains "$output" "ignoring lock path: ../outside.md"
rm ../outside.md

new_project
printf '.claude/\n' > .gitignore
output=$(sync . 2>&1)
expect "gitignored install warns" contains "$output" "gitignored in the project"
expect "gitignored install names the file" contains "$output" ".claude/skills/mf-plan/SKILL.md"

new_project
output=$(sync . 2>&1)
expect_not "no gitignore warning without need" contains "$output" "gitignored"

# Upstream changes need a source of their own.
cp -R "$source_dir" "$work/source"
rm -rf "$work/source/.git"
source_copy=$work/source
version=$(cat "$source_dir/VERSION")
(cd "$source_copy" && git init -q && git add -A && git commit -qm source && git tag "v$version")

new_project
git commit -q --allow-empty -m base
"$BASH" "$source_copy/scripts/sync.sh" . >/dev/null 2>&1
git add -A
git commit -qm install
rm "$source_copy/workflow/decide.md"
rm -r "$source_copy/skills/mf-decide"
output=$("$BASH" "$source_copy/scripts/sync.sh" . 2>&1)
expect_not "dropped page removed" [ -e .agents/mainframe-workflow/workflow/decide.md ]
expect_not "dropped skill removed" [ -e .agents/skills/mf-decide ]
expect_not "dropped claude skill removed" [ -e .claude/skills/mf-decide ]
expect "resync warns about the dirty source" contains "$output" "source is not at tag v$version"
git add -A
git commit -qm update
expect_pass "project passes after an upstream drop" --base HEAD~1

(cd "$source_copy" && git add -A && git commit -qm drop)
output=$("$BASH" "$source_copy/scripts/sync.sh" . 2>&1)
expect "warns when the source is past the tag" contains "$output" "source is not at tag v$version"
(cd "$source_copy" && git tag -f "v$version" >/dev/null)
output=$("$BASH" "$source_copy/scripts/sync.sh" . 2>&1)
expect_not "no warning at the tag" contains "$output" "source is not at tag"

# protect.sh, against a stand-in for gh

mkdir -p "$work/bin"
cat > "$work/bin/gh" <<'EOF'
#!/usr/bin/env bash
# Logs each call, then answers as gh would. State comes from the environment.
echo "$*" >> "$GH_LOG"
case "$*" in
  "repo edit "*) exit "$GH_EDIT_EXIT" ;;
  "api --method "*) cat > "$GH_BODY" ;;
  *"/rulesets --jq "*) echo "$GH_RULESET_ID" ;;
  *"/rules/branches/"*) printf '%s\n' $GH_RULES ;;
  *) echo main ;;
esac
EOF
chmod +x "$work/bin/gh"

export GH_LOG=$work/gh.log GH_BODY=$work/gh.body

protect() { # [args]
  : > "$GH_LOG"
  output=$(PATH="$work/bin:$PATH" "$BASH" "$source_dir/scripts/protect.sh" "$@" 2>&1)
  status=$?
  calls=$(cat "$GH_LOG")
}

export GH_EDIT_EXIT=0 GH_RULESET_ID= GH_RULES="pull_request deletion required_linear_history"
protect owner/repo
expect "protect passes" [ "$status" -eq 0 ]
expect "protect creates the ruleset" contains "$calls" "api --method POST repos/owner/repo/rulesets"
expect "protect turns off merge commits" contains "$calls" "--enable-merge-commit=false"
expect "protect deletes merged branches" contains "$calls" "--delete-branch-on-merge"
expect "protect turns off rebase merging" contains "$calls" "--enable-rebase-merge=false"
body=$(cat "$GH_BODY")
expect "ruleset covers the default branch" contains "$body" '"~DEFAULT_BRANCH"'
expect "ruleset requires linear history" contains "$body" '"required_linear_history"'
expect "ruleset requires PRs" contains "$body" '"pull_request"'
expect "ruleset has no bypass" contains "$body" '"bypass_actors": []'
expect_not "ruleset refuses merge commits" contains "$body" '"merge"'
expect "ruleset allows only squash" contains "$body" '"allowed_merge_methods": ["squash"]'

export GH_RULESET_ID=42
protect owner/repo
expect "protect updates an existing ruleset" contains "$calls" "api --method PUT repos/owner/repo/rulesets/42"
expect_not "protect does not add a second ruleset" contains "$calls" "--method POST"

export GH_RULES="pull_request"
protect owner/repo
expect "protect fails if a rule is not active" [ "$status" -eq 1 ]
expect "protect names the missing rule" contains "$output" "required_linear_history is not active on main"
export GH_RULES="pull_request required_linear_history"

export GH_EDIT_EXIT=1
protect owner/repo
expect_not "protect stops when gh fails" [ "$status" -eq 0 ]
expect_not "protect writes nothing after a failure" contains "$calls" "--method"
export GH_EDIT_EXIT=0

protect repo
expect "protect needs owner/repo" [ "$status" -eq 2 ]
expect "protect prints usage" contains "$output" "usage: protect.sh"

expect_not "protect is not vendored" [ -e "$fixture/.agents/mainframe-workflow/scripts/protect.sh" ]
expect "companions is vendored" [ -x "$fixture/.agents/mainframe-workflow/scripts/companions.sh" ]

# companions.sh against a stand-in claude: CLAUDE_PLUGINS is "<id> <enabled>" lines,
# CLAUDE_MARKETS the configured marketplace names.
cat > "$work/bin/claude" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$CLAUDE_LOG"
case "$*" in
  "plugin list --json")
    echo "["
    printf '%s\n' "$CLAUDE_PLUGINS" | while read -r id on; do
      [ -n "$id" ] && printf '  {\n    "id": "%s",\n    "scope": "user",\n    "enabled": %s,\n  },\n' "$id" "$on"
    done
    echo "]"
    ;;
  "plugin marketplace list --json")
    echo "["
    for n in $CLAUDE_MARKETS; do printf '  {\n    "name": "%s",\n  },\n' "$n"; done
    echo "]"
    ;;
esac
EOF
chmod +x "$work/bin/claude"
export CLAUDE_LOG=$work/claude.log

companions() { # [args]
  : > "$CLAUDE_LOG"
  output=$(PATH="$work/bin:$PATH" "$BASH" "$source_dir/scripts/companions.sh" "$@" 2>&1)
  status=$?
  calls=$(cat "$CLAUDE_LOG")
}

all_on="superpowers@claude-plugins-official true
mattpocock-skills@claude-plugins-official true
ponytail@ponytail true"

export CLAUDE_PLUGINS=$all_on CLAUDE_MARKETS="claude-plugins-official ponytail"
companions
expect "companions pass when all are on" [ "$status" -eq 0 ]
expect "companions say all are installed" contains "$output" "all companions installed"

export CLAUDE_PLUGINS="superpowers@claude-plugins-official false
other@elsewhere true" CLAUDE_MARKETS="claude-plugins-official"
companions
expect "companions fail when one is missing" [ "$status" -eq 1 ]
expect "companions name a disabled one" contains "$output" "disabled  superpowers@claude-plugins-official"
expect "companions name a missing one" contains "$output" "missing   ponytail@ponytail"
expect_not "the check installs nothing" contains "$calls" "install"

companions --install
expect "companions install passes" [ "$status" -eq 0 ]
expect "install enables a disabled one" contains "$calls" "plugin enable superpowers@claude-plugins-official"
expect "install adds a missing marketplace" contains "$calls" "plugin marketplace add DietrichGebert/ponytail"
expect_not "install keeps a known marketplace" contains "$calls" "marketplace add anthropics/claude-plugins-official"
expect "install installs a missing one" contains "$calls" "plugin install mattpocock-skills@claude-plugins-official"
expect_not "install skips the disabled one's install" contains "$calls" "plugin install superpowers"

companions --bogus
expect "companions reject an unknown flag" [ "$status" -eq 2 ]

output=$(PATH=/usr/bin:/bin "$BASH" "$source_dir/scripts/companions.sh" 2>&1)
status=$?
expect "companions need claude" [ "$status" -eq 1 ]
expect "companions say claude is needed" contains "$output" "need claude"

# update.sh: an old install, pushed to a bare remote, updated through a worktree.
version=$(tr -d '[:space:]' < "$source_dir/VERSION")
update() { # [project]
  : > "$GH_LOG"
  output=$(PATH="$work/bin:$PATH" "$BASH" "$source_dir/scripts/update.sh" "$@" 2>&1)
  status=$?
  calls=$(cat "$GH_LOG")
}

remote_has() { # <ref>
  git -C "$work/origin.git" rev-parse -q --verify "$1" >/dev/null
}

rm -rf "$work/origin.git" "$work/seed" "$work/updated" "$work/plain"
git init -q --bare "$work/origin.git"
git -C "$work/origin.git" symbolic-ref HEAD refs/heads/main
mkdir "$work/seed"
cd "$work/seed" || exit 1
git init -q
git symbolic-ref HEAD refs/heads/main
sync . >/dev/null 2>&1
printf '0.0.1\n' > .agents/mainframe-workflow/VERSION
grep -v '^layout:' .agents/workflow.md > .agents/workflow.md.new && mv .agents/workflow.md.new .agents/workflow.md
git add -A
git commit -qm old
git push -q "$work/origin.git" main
git clone -q "$work/origin.git" "$work/updated"
cd "$work/updated" || exit 1
git checkout -qb feature/mine
printf 'wip\n' > wip.txt

update
expect "update passes" [ "$status" -eq 0 ]
expect "update pushes the update branch" remote_has "refs/heads/workflow-v$version"
expect "the branch carries the new version" [ "$(git -C "$work/origin.git" show "workflow-v$version:.agents/mainframe-workflow/VERSION" | tr -d '[:space:]')" = "$version" ]
expect "update opens a PR against the default branch" contains "$calls" "pr create --base main --head workflow-v$version"
expect "the PR names new workflow.md keys" contains "$calls" '`layout`'
expect "the checkout stays on its branch" [ "$(git symbolic-ref --short HEAD)" = feature/mine ]
expect "uncommitted files survive" [ -f wip.txt ]
expect "the worktree is removed" [ "$(git worktree list | wc -l | tr -d ' ')" = 1 ]

update
expect "a second run passes" [ "$status" -eq 0 ]
expect "a second run skips the pushed branch" contains "$output" "already pushed"
expect_not "a second run opens no PR" contains "$calls" "pr create"

mkdir "$work/plain"
update "$work/plain"
expect "a project without the workflow is skipped" contains "$output" "no workflow"
printf '%s\n' "$version" > "$work/seed/.agents/mainframe-workflow/VERSION"
update "$work/seed"
expect "a current project is skipped" contains "$output" "already $version"

update a b
expect "update takes one project" [ "$status" -eq 2 ]

# behind.sh, as the SessionStart hook runs it
tag_upstream v0.5.0
expect "behind.sh is vendored" [ -x "$work/updated/.agents/mainframe-workflow/scripts/behind.sh" ]
output=$(MAINFRAME_WORKFLOW_REMOTE=$upstream "$BASH" "$work/updated/.agents/mainframe-workflow/scripts/behind.sh")
expect "behind.sh names the newer release and the Update page" contains "$output" "workflow 0.0.1 is behind v"
expect "behind.sh points at mf-update" contains "$output" "update.md (mf-update)"
output=$(MAINFRAME_WORKFLOW_REMOTE=$work/nowhere "$BASH" "$work/updated/.agents/mainframe-workflow/scripts/behind.sh"; echo "exit $?")
expect "behind.sh is silent and exits 0 offline" [ "$output" = "exit 0" ]
cd "$work" || exit 1

# Skills follow https://github.com/mgechev/skills-best-practices: docs/notes/skill-authoring.md
for skill in "$source_dir"/skills/*/SKILL.md; do
  dir=$(basename "$(dirname "$skill")")
  front=$(awk 'NR == 1 { if ($0 != "---") exit; next } /^---$/ { exit } { print }' "$skill")
  name=$(sed -n 's/^name: //p' <<< "$front")
  description=$(sed -n 's/^description: //p' <<< "$front")
  expect "$dir: name matches its folder" [ "$name" = "$dir" ]
  expect "$dir: name is lower case with single hyphens" grep -qE '^[a-z0-9]+(-[a-z0-9]+)*$' <<< "$name"
  expect "$dir: name is at most 64 characters" [ "${#name}" -le 64 ]
  expect "$dir: has a description" [ -n "$description" ]
  expect "$dir: description is at most 1024 characters" [ "${#description}" -le 1024 ]
  expect "$dir: description says when to use it" contains "$description" "Use "
  expect "$dir: description says when not to" contains "$description" "Don't use"
  expect_not "$dir: description is plain YAML (no ': ')" contains "$description" ": "
  expect "$dir: SKILL.md is under 500 lines" [ "$(wc -l < "$skill")" -lt 500 ]
done

echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
