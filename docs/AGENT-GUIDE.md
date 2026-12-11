# Repository guide for coding agents

Operational rules that apply to agent-assisted work in this repository. Product
and contribution rules live in [CONTRIBUTING.md](../CONTRIBUTING.md) and
[AI-CONTRIBUTIONS.md](AI-CONTRIBUTIONS.md).

## Branches and reviews

- `dev` is the default branch and the only branch for ongoing development. Open
  every PR against `dev`.
- `main` mirrors the upstream project and exists only to sync upstream changes.
  Do not open feature PRs against it.
- Keep each PR to one independently useful change. Put unrelated docs or process
  edits on their own branch.
- Before merging, confirm the final CI run on the pushed head is green. A job
  that was cancelled is not a pass: CI cancels in-progress PR runs when a new
  push arrives, so read the newest run, not an earlier one.
- Docs-only PRs may skip CI. Put `[skip ci]` in every commit subject and in the
  merge commit subject.

## Build and verification

Use the [engineering guide](DEVELOPMENT.md#choose-verification) to select the
appropriate checks. Do not treat local results as a replacement for a CI run
that has not finished. Builds are local and there is no automated release
pipeline.

## Diagnostics and bug triage

When investigating unknown runtime bugs, unexpected behavior, or performance
hitches, follow the [agent diagnostics guide](AGENT-DIAGNOSTICS.md) (or invoke
the `tina-diagnose-logs` skill) to inspect `~/Library/Logs/com.tina.utils/`,
`/usr/bin/log show`, and `DiagnosticReports`, redact private data, deduplicate
existing issues, and file reports matching
[bug_report.yml](../.github/ISSUE_TEMPLATE/bug_report.yml).

## Screenshots

- Do not delegate screenshots to subagents. An agent driving windows or
  `screencapture` can dead-lock the host Mac.
- Take UI captures from the main session only, scoped to a known window
  (`screencapture -l <windowid>`), and treat them as a manual review step.
- Use README, docs, release notes and issues as research evidence. The
  `tina-feature-research` skill no longer asks for screenshots.

## Releases (maintainer action)

- The version lives in `Resources/Info.plist` (`CFBundleShortVersionString` and
  `CFBundleVersion`). Bump it in its own commit.
- Every release needs a dated `## [version] - YYYY-MM-DD` section in
  `CHANGELOG.md`, with `### Added`, `### Changed` and `### Fixed` entries. The
  build bundles the file and the post-update What's New window reads it, so a
  bundle version without an entry fails `./build.sh --test` and a missing file
  fails `./build.sh`.
- Chinese readers see each entry in Chinese; every other language reads the
  English file. Add the Simplified and Traditional readings for each new entry
  to `Sources/Tina/Core/ReleaseNoteLocalizations.swift`; the tests fail when an
  entry has none.
- Build `./build.sh`, run `'./build/stage/Tina.app/Contents/MacOS/Tina' --selftest`
  (or `./build/Tina --selftest` for the unbundled binary), then
  `./Tools/make-dmg.sh` to create the LZMA-compressed (`ULMO`), signed
  `dist/Tina-<version>.dmg`.
- Keep the signing keychain (`tina-signing.keychain-db`) backed up and unchanged
  across releases: `make-dmg.sh` signs and verifies the DMG against the exact
  leaf certificate SHA-1 of `Tina.app`, and both the built-in updater and the
  privileged helper pin that leaf certificate.
- Tag `v<version>` and create the GitHub release from `dev`; include the
  SHA-256 in the release notes.
- Release builds are not notarized; state that, with the first-launch steps, in
  the notes.
