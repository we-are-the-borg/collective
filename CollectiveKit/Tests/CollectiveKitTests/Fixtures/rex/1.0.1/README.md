# Rex 1.0.1 API answers

What Rex's server answered to `rex api call`, recorded by hand on macOS on 2026-12-07
with the `rex` CLI 1.0.1 (server `api_revision` 31) and Rex.app 1.0.0 attached, its
Remote Control setting on. Each file is the CLI's standard output, unchanged except
that the Rex.app client's `label` (the Mac's name) reads `MacBook Pro`.

| File | Call |
|---|---|
| `resolve-resolved.json` | `target.resolve` with `scope.session` and the query set to an open block's ID, `kinds: ["block"]` |
| `resolve-not-found.json` | the same for a block ID no session has |
| `client-list.json` | `client.list`: Rex.app's two connections (the `app` client and one without `info`, same process) and the `rex` CLI's |
| `focus.json` | `session.focus_block` for an open block |
| `perform.json` | `client.perform` of `session.select` to the Rex.app client |

Behavior seen in the same session (not files): `session.focus_block` and `rex block
focus` moved only the server's focus, and Rex.app showed no change; `session.select`
made Rex.app show the session and tab. With Remote Control off, `client.perform` to
Rex.app failed with exit 1 (`Rex.app is not accepting actions. Turn on Remote
Control in its Settings under General.`). `session.focus_block` for a closed block
exited 3 (`not_found`), and a server that wasn't running exited 4 with
`--autostart=false`.
