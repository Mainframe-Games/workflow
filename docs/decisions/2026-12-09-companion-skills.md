# Plugin skills are companions to the mf skills

**Date:** 2026-12-09
**Status:** accepted
**Docs:** [Companion skills](../../workflow/README.md#companion-skills), [Setup](../../workflow/setup.md)

## Context

The owner uses plugin skills alongside the workflow: superpowers, ponytail, grill-me. Several overlap the `mf-*`
skills (brainstorming and grill-me with Start, writing-plans with Plan, finishing-a-development-branch with Ship), and
superpowers tells the agent to brainstorm before any creative work. Without a rule, the agent gets two conflicting
instructions. A skill cannot load another skill, so "make sure they are used" needs installing plus a rule for when.

## Decision

- The workflow pages win. A companion shapes how a step is done; the page decides what gets made and where it goes.
- `workflow/README.md` maps each step to its companions and says to skip a missing one after saying so once.
- `mf-setup` runs `scripts/companions.sh`, which checks the companions and, after the owner agrees, installs them at
  user scope with `claude plugin`.
- Output-style plugins (caveman, i-have-adhd) stay personal: in the owner's settings, never in a project.

## Ruled out

- One orchestrator skill that invokes the others: it only runs when it triggers, and skill names differ between hosts.
- Plugins in each project's `.claude/settings.json`: forces the owner's plugins on anyone who clones a public repo.

## Consequences

- The companion list lives twice, in `companions.sh` and in the README table, kept in step by hand.
- Other agents get the rule but not the installer.

## Revisit when

A companion's skills change enough to overlap a page in a new way, or a second agent needs supporting.
