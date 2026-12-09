# Setup

Get a machine ready for the workflow, once per machine: the workflow plugin and the
[companion skills](README.md#companion-skills) installed and enabled for the person running the agent. Run it again
after a workflow release adds a companion, and whenever one is missing.

The first install is by hand, since this page comes with the plugin:

```bash
claude plugin marketplace add Mainframe-Games/workflow
claude plugin install mainframe-workflow@mainframe
```

A project set up by [New project](new-project.md) also offers it: its `.claude/settings.json` names the marketplace
and enables the plugin, so Claude Code asks to install it when the folder is trusted.

## Steps

1. Run `bash $WF/scripts/companions.sh`. It lists the workflow plugin and each companion as ok, missing or disabled,
   and changes nothing.
2. If all are ok, go to step 5.
3. Show the owner what is missing and ask before installing. Plugins install for the user, so they load in every
   project.
4. On a yes, run it again with `--install`. It adds missing marketplaces, installs missing plugins and enables
   disabled ones.
5. Remove copies the 1.x workflow left in the home directory: `rm -rf ~/.claude/skills/mf-*`, after showing the owner
   what it lists. The plugin brings every `mf-*` skill.
6. Tell the owner to restart their agent sessions: new plugins and skills load at session start.
7. Run the check again. It must print `all companions installed`.

The script needs Claude Code. With another agent it stops: clone the [workflow repo](https://github.com/Mainframe-Games/workflow)
once and point that agent's skills at its `skills/` folder, keeping the clone whole so `$WF` resolves. Install that
agent's equivalents of the companions by hand, or skip them. The workflow works without them.

## Updates

A release is a new plugin version. `claude plugin marketplace update mainframe`, then
`claude plugin update mainframe-workflow@mainframe`, and restart. Turning on auto-update for the `mainframe`
marketplace in `/plugin` does this at startup. Projects need no change, unless the release notes add a key to
`.agents/workflow.md` or change `check.sh` in CI.

## Done when

- The check prints `all companions installed`, or the owner chose to skip what is missing.
- No `mf-*` folder is left in `~/.claude/skills/`.
