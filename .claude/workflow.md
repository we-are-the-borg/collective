<!-- profile_version: 2 -->
# Workflow profile: The Collective

`AGENTS.md` is the source of the project rules; where the two disagree, `AGENTS.md` wins and this file is fixed.

## Repo

- `we-are-the-borg/collective`. Everything in the repository and on GitHub is English; conversation with the maintainer and the final report may be German.
- subspace (hooks, contract, mapping, fixtures) is the sibling checkout `$main_repo_path/../../we-are-the-borg/subspace` (`AGENTS.md` › Layout), or `$SUBSPACE_DEV_DIR` if set. Check its branch before planning: work against an unmerged subspace PR runs against that checkout, not against a release.

## Read first

- The issue's comments and any issues or subspace PRs it links (`gh pr view -R we-are-the-borg/subspace …`).
- When a source, payload, mapping or the spool is involved: subspace `docs/contract.md`, `docs/model.md`, `docs/events/<source>.md`, the mapping `model/<source>.json` and the fixtures `fixtures/<source>/`.
- For a new adapter: the existing adapters (`CollectiveKit/Sources/CollectiveKit/Sources/`) and their tests as the pattern.

## Open questions

On (plugin default). Also ask before planning when the issue's proposal conflicts with an architecture rule in `AGENTS.md` (e.g. reading raw payload fields in an adapter, special-casing the envelope, a system color): that is a decision, not something to reinterpret silently.

## Plan

Extra items in every plan:

- **Fixtures:** which captured payloads or golden files each test uses (subspace `fixtures/`, `tools/model/`, or `SubspaceKit/Tests/SubspaceKitTests/Fixtures/`). A missing capture is a blocker for the maintainer (subspace `tools/hook-capture/`).
- **Mapping:** every payload field the change needs and the target field it comes from; a missing target field is a subspace change. Name any allowed exception (`AGENTS.md` › Mapping rule) explicitly.
- **Extensibility check:** if the plan touches `Model/`, `Store/` or `CollectiveUI` for a tool-specific reason, say why and question the core first.
- **UI:** name the theme roles, Plex fonts and Lucide symbols each view uses (`AGENTS.md` › Roles only).
- **Bundled resources:** mapping documents in `SubspaceKit/Sources/SubspaceKit/Resources/Mappings/` must be byte-equal to subspace `model/`.
- **Xcode:** a task that needs a project setting (`AGENTS.md` › Layout › `App/`) is blocked on the user.
- **Decisions** live in the GitHub issues of this repo and in subspace's contract; cite the one a task relies on.
- **Manual check:** UI changes need a look in the running app by the user (which view, light and dark, which theme); agents only build.

## Branch and worktree

- Create the ticket branch with `--no-track` (`AGENTS.md` › Workflow).
- From `~/.worktrees/` the sibling lookup `../../we-are-the-borg/subspace` fails and the subspace-backed tests are skipped instead of failing. Every `swift test` in a worktree runs with `SUBSPACE_DEV_DIR` set to the absolute path of the subspace checkout (see `## Repo`).
- After merge: remove the worktree and the local branch (GitHub deletes the remote branch).

## Models

- **Opus `high` (core paths):** `SubspaceKit` (mapping interpreter and loader, `EventStore`, spool building blocks), `CollectiveKit/Store/CollectiveState.swift`, `CollectiveKit/Model/`, `Spool/SpoolReader`, adapter protocols and the correlation/state logic of an adapter, anything touching the subspace contract or mapping semantics, `App/` wiring of `CollectiveModel` and Sparkle.
- **Opus `medium`:** UI in `CollectiveUI`, presentation models in `Presentation/`, settings and setup panes, detection of installed hooks/plugins, notifications.
- **Sonnet:** copying a mapping document byte-equal, wiring fixtures into existing test patterns, tests for behavior already pinned down, docs/README, acknowledgements regeneration, scripts that follow an existing pattern.

## Review

- After `ship`: run the verification chain (`## Implementer`) once more myself and report the results.

## Commit and PR

- Commits and PR bodies carry no attribution lines: no `Claude-Session:` or `Co-Authored-By` trailer, no "Generated with Claude Code" line (`AGENTS.md` › Workflow).
- PR body follows `.github/pull_request_template.md` (What and why, Checks), plus `Closes #<n>` and what was not verified. The "screenshots, light and dark" box stays unticked for the user.

## Implementer

- Verification chain (all that apply), in a worktree with `SUBSPACE_DEV_DIR` set:
  - `(cd SubspaceKit && swift test)`: `MappingConformanceTests` at 0 mismatches and **not skipped**
  - `(cd CollectiveKit && swift test)`
  - `xcodebuild -project App/Collective.xcodeproj -scheme Collective -configuration Debug CODE_SIGNING_ALLOWED=NO build`
  - `scripts/public-check.sh` reports `total 0`
- Change nothing in subspace or in the Xcode project settings; stop and report if the task needs either.
- `MANUAL_CHECK`: any visible UI change (view, appearance, theme to look at).

## Reviewer

- Verification chain as in `## Implementer`; a skipped conformance suite is a failure, not a pass.
- Check the `AGENTS.md` architecture rules on the diff: mapping rule, extensibility, roles only, SubspaceKit rules.
