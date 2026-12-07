# Claude Code 2.1.337 fixtures

The envelope's terminal identifiers of runs 21 and 22 in a Rex 1.0.1 pane:
`21-terminal-env/terminal.json` is the `terminal` field subspace writes for an
interactive session, `22-background-terminal-env/terminal.json` the one of a
`claude --bg` session whose daemon was started from that pane (only `REX_BLOCK` and
`REX_SERVER`).

Copied from subspace's fixture of the same name, `fixtures/claude-code/2.1.337/`
(subspace commit `c958aa4`). Its README describes the runs. The runs have no payloads
in this folder; the tests pair the objects with the payloads and status files of
`2.1.289/17-model-clear` (interactive) and `2.1.318/22-background-terminal-env`
(background).

Do not edit these files. To update them, copy the files again from subspace and
note the commit here.
