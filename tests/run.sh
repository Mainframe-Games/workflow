#!/usr/bin/env bash
# End-to-end tests for check.sh, protect.sh and companions.sh, run in throwaway
# git repos, and checks on the plugin and its skills.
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

# What a project holds of the workflow: its config.
install() {
  mkdir -p .agents
  cp "$source_dir/templates/workflow.md" .agents/workflow.md
}

check() {
  output=$("$BASH" "$source_dir/scripts/check.sh" "$@" 2>&1)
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
printf 'old [gone](missing.md)\n' > docs/proposals/old-links.md
printf 'old\n' > docs/logs/old-log.md
printf 'Fact. See [the doc](a.md).\n' > docs/state.md
printf '| M1 | todo |\n' > docs/milestones.md
install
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
git rm -q docs/plans/old-plan.md
git commit -qm "drop old plan"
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
output=$(cd sub && "$BASH" "$source_dir/scripts/check.sh" 2>&1)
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
to_crlf .agents/workflow.md
expect_pass "a CRLF config passes"
good_decision docs/decisions/0002-next.md
good_plan docs/plans/2026-01-02-thing.md
to_crlf docs/decisions/0002-next.md docs/plans/2026-01-02-thing.md
expect_pass "CRLF added files pass"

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

# check.sh: logs are gone. An older project's logs/ and logs key are ignored.

new_case
awk 'NR == 2 { print "logs: docs/logs" } { print }' .agents/workflow.md > .agents/workflow.md.new
mv .agents/workflow.md.new .agents/workflow.md
printf 'x\n' > docs/logs/thing.md
expect_pass "an old logs key and an undated log pass"

new_case
git rm -rq docs/logs
git commit -qm "no logs"
expect_pass "a project with no logs folder passes"

# check.sh: links

new_case
good_plan docs/plans/2026-01-02-thing.md
good_plan docs/plans/2026-01-03-links.md
printf '[plan](2026-01-02-thing.md) [anchored](2026-01-02-thing.md#steps) ![i](old-plan.md "title")\n' >> docs/plans/2026-01-03-links.md
printf '[url](https://example.com/x) [mail](mailto:a@example.com) [here](#top) [abs](/docs/gone.md)\n' >> docs/plans/2026-01-03-links.md
printf '`[code](gone.md)`\n\n```\n[fence](gone.md)\n```\n' >> docs/plans/2026-01-03-links.md
expect_pass "good links, URLs, anchors and code are fine"

new_case
good_plan docs/plans/2026-01-02-thing.md
printf '[gone](gone.md)\n' >> docs/plans/2026-01-02-thing.md
expect_fail "broken link in an added file fails" "broken link: gone.md"

new_case
printf '[gone](../plans/gone.md#steps)\n' >> docs/decisions/0001-first.md
expect_fail "broken link in a changed file fails" "broken link: ../plans/gone.md"

new_case
git mv docs/proposals/old-links.md docs/proposals/moved.md
expect_fail "broken link in a moved file fails" "broken link: missing.md"

new_case
good_plan docs/plans/2026-01-02-thing.md
printf 'x\n' > "docs/plans/my file.md"
printf '[spaced](my%%20file.md) [angled](<my file.md>)\n' >> docs/plans/2026-01-02-thing.md
expect_fail "spaced names resolve, the odd one out fails" "bad plan name"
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
output=$(GITHUB_HEAD_REF=state-sync-x "$BASH" "$source_dir/scripts/check.sh" 2>&1)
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
install
cp -Rn "$source_dir/templates/new-project/." . 2>/dev/null
set_config state docs/state.md
set_config milestones docs/milestones.md
expect_pass "the install branch may create the state file and the milestones"
expect "the scaffold brings the docs site" [ -f docs-site/astro.config.mjs ]
expect "the scaffold brings the state file" [ -f docs/state.md ]
expect "the scaffold keeps the project's own files" grep -qx '# Mine' docs/index.md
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
  install
  cp -Rn "$source_dir/templates/new-project/." . 2>/dev/null
  cat "$source_dir/templates/gitignore" >> .gitignore
  cat "$source_dir/templates/gitattributes" >> .gitattributes
  set_config decisions docs/decisions
  set_config plans docs/plans
  set_config state docs/state.md
  set_config milestones docs/milestones.md
  set_config layout standard
  set_config lfs required
}

layout_project
expect_pass "the scaffold passes its own layout and LFS gates"
expect "the scaffold turns off auto memory" grep -q '"autoMemoryEnabled": false' .claude/settings.json
expect "the scaffold enables the workflow plugin" grep -q '"mainframe-workflow@mainframe": true' .claude/settings.json
expect "the scaffold names the marketplace" grep -q '"repo": "Mainframe-Games/workflow"' .claude/settings.json
expect "the scaffold lets agents read the plugin" grep -qF 'Read(~/.claude/plugins/cache/mainframe/**)' .claude/settings.json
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
expect_fail "layout needs the workflow plugin" "mainframe-workflow@mainframe not in enabledPlugins"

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

# protect.sh, against a stand-in for gh

mkdir -p "$work/bin"
cat > "$work/bin/gh" <<'EOF'
#!/usr/bin/env bash
# Logs each call, then answers as gh would. State comes from the environment.
echo "$*" >> "$GH_LOG"
case "$*" in
  "repo edit "*) exit "$GH_EDIT_EXIT" ;;
  "api --method "*) cat > "$GH_BODY" ;;
  "pr view "*) cat "$GH_PRS/$3.md" 2>/dev/null ;;
  *"/rulesets --jq "*) echo "$GH_RULESET_ID" ;;
  *"/rules/branches/"*) printf '%s\n' $GH_RULES ;;
  *) echo main ;;
esac
EOF
chmod +x "$work/bin/gh"

export GH_LOG=$work/gh.log GH_BODY=$work/gh.body GH_PRS=$work/prs
mkdir -p "$GH_PRS"

# check.sh --pending reads ## State changes from the PR description of every
# squash-merged commit since the last sync.

pending() {
  output=$(PATH="$work/bin:$PATH" "$BASH" "$source_dir/scripts/check.sh" --pending 2>&1)
  status=$?
}

new_case
pending
expect "pending with nothing passes" [ "$status" -eq 0 ]
expect "pending says nothing is pending" contains "$output" "nothing pending"
git commit -q --allow-empty -m "Add a (#3)"
printf '## What changed\n\nA.\n\n## State changes\n\n- milestones M1: done.\n\n## Human checks\n\nNone.\n' > "$GH_PRS/3.md"
git commit -q --allow-empty -m "Add b (#4)"
printf 'No section.\n\n```\n## State changes\nin a fence\n```\n' > "$GH_PRS/4.md"
git commit -q --allow-empty -m "Pushed straight"
pending
expect "pending passes" [ "$status" -eq 0 ]
expect "pending counts from the install" contains "$output" "base"
expect "pending prints a PR's State changes" contains "$output" "- milestones M1: done."
expect_not "pending stops at the next section" contains "$output" "Human checks"
expect "pending names each PR" contains "$output" "Add b (#4)"
expect "pending flags a PR with none" contains "$output" "(no State changes section)"
expect_not "pending skips fenced code" contains "$output" "in a fence"
expect "pending flags a commit with no PR" contains "$output" "(no PR number in the subject)"
expect_not "pending skips the install" contains "$output" "== $(git log -1 --format=%h main) "
git commit -q --allow-empty -m "State: sync (#9)"
git commit -q --allow-empty -m "Add c (#5)"
printf '## State changes\n\n- state: add c.\n' > "$GH_PRS/5.md"
pending
expect "pending after a sync passes" [ "$status" -eq 0 ]
expect "pending counts from the last sync" contains "$output" "State: sync (#9)"
expect "pending lists PRs after the sync" contains "$output" "- state: add c."
expect_not "pending drops synced PRs" contains "$output" "Add a (#3)"
rm "$GH_PRS/5.md"
pending
expect "pending fails when gh fails" [ "$status" -eq 1 ]
expect "pending names the PR gh failed on" contains "$output" "gh pr view 5 failed"
git commit -q --allow-empty -m "_State: sync (#10)"
pending
expect "pending counts from a sync with a leading _" contains "$output" "_State: sync (#10)"
expect "pending after a _ sync has nothing" contains "$output" "nothing pending"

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

all_on="mainframe-workflow@mainframe true
superpowers@claude-plugins-official true
mattpocock-skills@claude-plugins-official true
ponytail@ponytail true"

export CLAUDE_PLUGINS=$all_on CLAUDE_MARKETS="mainframe claude-plugins-official ponytail"
companions
expect "companions pass when all are on" [ "$status" -eq 0 ]
expect "companions say all are installed" contains "$output" "all companions installed"

export CLAUDE_PLUGINS="superpowers@claude-plugins-official false
other@elsewhere true" CLAUDE_MARKETS="claude-plugins-official"
companions
expect "companions fail when one is missing" [ "$status" -eq 1 ]
expect "companions name a disabled one" contains "$output" "disabled  superpowers@claude-plugins-official"
expect "companions name a missing one" contains "$output" "missing   ponytail@ponytail"
expect "companions name a missing workflow plugin" contains "$output" "missing   mainframe-workflow@mainframe"
expect_not "the check installs nothing" contains "$calls" "install"

companions --install
expect "companions install passes" [ "$status" -eq 0 ]
expect "install enables a disabled one" contains "$calls" "plugin enable superpowers@claude-plugins-official"
expect "install adds a missing marketplace" contains "$calls" "plugin marketplace add DietrichGebert/ponytail"
expect_not "install keeps a known marketplace" contains "$calls" "marketplace add anthropics/claude-plugins-official"
expect "install installs a missing one" contains "$calls" "plugin install mattpocock-skills@claude-plugins-official"
expect "install adds the workflow marketplace" contains "$calls" "plugin marketplace add Mainframe-Games/workflow"
expect "install installs the workflow plugin" contains "$calls" "plugin install mainframe-workflow@mainframe"
expect_not "install skips the disabled one's install" contains "$calls" "plugin install superpowers"

companions --bogus
expect "companions reject an unknown flag" [ "$status" -eq 2 ]

output=$(PATH=/usr/bin:/bin "$BASH" "$source_dir/scripts/companions.sh" 2>&1)
status=$?
expect "companions need claude" [ "$status" -eq 1 ]
expect "companions say claude is needed" contains "$output" "need claude"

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
  page=$(grep -oE '\$WF/workflow/[a-z-]+\.md' "$skill" | head -n 1)
  expect "$dir: names a page under \$WF" [ -n "$page" ]
  expect "$dir: its page exists" [ -f "$source_dir/${page#\$WF/}" ]
done

# The plugin: this repo is the marketplace, and its root is the plugin.
plugin=$source_dir/.claude-plugin/plugin.json
market=$source_dir/.claude-plugin/marketplace.json
version=$(sed -n 's/^  "version": "\(.*\)",$/\1/p' "$plugin")
expect "plugin version is semver" grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$' <<< "$version"
expect "plugin is mainframe-workflow" grep -q '"name": "mainframe-workflow"' "$plugin"
expect "marketplace is mainframe" grep -q '^  "name": "mainframe",$' "$market"
expect "marketplace lists the plugin at the root" grep -q '"source": "./"' "$market"
expect "the CI example pins the current release" grep -qF -- "--branch v$version " "$source_dir/README.md"
expect_not "nothing points at a vendored copy" grep -rqF '.agents/mainframe-workflow' \
  "$source_dir/workflow" "$source_dir/skills" "$source_dir/templates" "$source_dir/scripts"

echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
