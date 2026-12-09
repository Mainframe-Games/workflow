---
type: reference
summary: How skills in skills/ are written, after mgechev/skills-best-practices; tests/run.sh enforces the frontmatter rules.
---

# Skill authoring

Skills here follow [skills-best-practices](https://github.com/mgechev/skills-best-practices). `tests/run.sh` fails a
skill that breaks the frontmatter rules.

## Frontmatter (tested)

- `name` matches the folder: lower case, single hyphens, at most 64 characters. Prefix `mf-`.
- `description`, at most 1024 characters, in three parts: what the skill does, in the third person; `Use when …`;
  `Don't use for …`, naming the skill to use instead where there is one.
- The description is a plain YAML scalar, so it never holds `: `.
- `SKILL.md` stays under 500 lines.

## Body

- One line: the workflow root (`$WF`) is two folders above the skill's folder; read `.agents/workflow.md`, then the
  page in `$WF/workflow/`, and follow it.
- The guide puts details in the skill's own `references/`. Here they live in `workflow/` instead, on purpose: the
  pages are read by people on GitHub, and every skill shares them. The pages follow the guide's
  body rules: numbered steps, one term per concept, explicit branches, nothing the agent does without being told.
- Deterministic or fragile work goes in a script under `scripts/` that prints errors a reader can act on
  (`companions.sh`, `check.sh`).

## Before releasing a new or changed skill

Not automated yet. Give a fresh agent only the frontmatter and ask for three prompts that should trigger it and three
that should not; have one walk the page and flag every step where it would have to guess; ask it for three to five
ways the step could fail. Fix the wording where it goes wrong.

Related: [[2026-12-09-companion-skills]].
