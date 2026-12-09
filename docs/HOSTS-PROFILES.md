# Hosts profiles

Hosts profiles keep several named sets of hosts entries and switch between
them without editing `/etc/hosts` by hand. It replaces the usual
`sudo vim /etc/hosts` loop and the dedicated app that used to be installed for
it.

## What it does

- **System Hosts (read-only).** A permanent top item shows the live `/etc/hosts`
  file in read-only mode with syntax highlighting, line numbers, search (`⌘F`),
  and highlighted managed-block boundaries. It refreshes automatically after
  every write.
- **Profiles.** Each profile has a name, a hosts fragment and a prominent
  enable switch. The list order is the write order, so a host name repeated
  across two profiles resolves to the first enabled one.
- **Friendly editor.** The profile editor provides a monospaced font, synced
  line numbers with error markers, live hosts syntax highlighting, find bar
  (`⌘F`), comment toggling (`⌘/`), line moving (`⌥↑`/`⌥↓`), viewport-aligned
  word wrap enabled by default (toggleable from the toolbar), clickable
  validation errors, and a live status bar (lines, entries, bytes).
- **Instant toggle & Save.** Toggling a profile switch ON or OFF updates
  `/etc/hosts` immediately without a separate Apply step. Saving (`⌘S`) an
  enabled profile writes `/etc/hosts` right away; saving a disabled profile
  only updates Tina's local storage.
- **One-time authorization.** The first write asks macOS for an administrator
  password once and attaches a per-user ACL (`user:<name>:allow:read,write,append`)
  on `/etc/hosts` while keeping `0644 root:wheel`. Every subsequent toggle or
  save writes directly in-place with no password prompt.
- **Backups.** Before every write, the whole current file is saved silently
  under `<Application Support>/<variant>/HostsBackups` (keeping the last ten
  timestamped `.bak` backups as on-disk safety copies).
- **Validation.** Lines are checked as they are typed. Only an IP address
  followed by host names, a comment, or a blank line is accepted. Invalid
  entries block toggling a profile ON or saving (`⌘S`) an already-enabled
  profile, and report which line failed and why; disabled profiles can still be
  saved locally with a warning indicator.
- **Status.** The page and the panel report whether the enabled set matches the
  live file and how many mapping lines are active.

## How it works

Tina owns one delimited block in the file:

```text
# >>> Tina hosts profiles >>>
# === Local development ===
127.0.0.1 api.example.com
# <<< Tina hosts profiles <<<
```

Applying removes any previous Tina block, appends the new one, and keeps every
other line exactly as it was. Clearing every profile removes the block and
leaves the rest of the file untouched. `localhost` and any entries maintained
by the system or other tools are therefore never rewritten by a profile.

The write first attempts a direct in-place write to `/etc/hosts`. When the
file is not yet writable by the current account, Tina elevates once through
`AdminShell` to install the updated content and attach a per-user macOS ACL
(`chmod +a "user:<name>:allow:read,write,append" /etc/hosts`). There is no
resident helper, no launch agent and no sudoers rule; subsequent switches and
saves write in-place without prompting again. The temp file is removed
whichever way the prompt ends.

Validation runs before the prompt. Addresses are read with `inet_pton`, so only
real IPv4 or IPv6 values (with an optional `%zone`) pass; host names are
restricted to ASCII letters, digits, dots, hyphens and underscores and may not
begin or end with a hyphen or dot. This is what keeps shell metacharacters,
redirection, paths and newline injection out of the generated file. The comment
lines that delimit the block are reserved and refused inside a profile.

State is read back from `/etc/hosts` rather than remembered, so the page cannot
claim a write that did not land. A previous block with an unmatched marker is
treated as damage: Tina refuses to overwrite it so you can repair `/etc/hosts`
or recover from the automatic backups under `HostsBackups`.

## Limitations

- **One-time administrator prompt.** The first write (or after a macOS update
  resets `/etc/hosts` permissions) requests an administrator password once to
  grant the current user ACL write access. Subsequent toggles and saves need
  no prompt.
- **No DNS flush.** New name lookups see the change. Connections that are
  already open keep using their address until the app reconnects.
- **No remote subscriptions.** Profiles are local. Fetching and refreshing
  hosts lists from a URL is not part of this version.
- **No grouping.** Profiles are kept in a flat ordered list.
- **Only Tina's block is managed.** Lines outside it are preserved, not
  switched, and manually removing the markers makes writes refuse.
- **Backups are on-disk safety copies.** Tina automatically keeps the last ten
  full copies of `/etc/hosts` under `<Application Support>/<variant>/HostsBackups`
  before each write, without a separate Restore button in the Settings UI. If
  you restore one manually, it replaces the full file.

## Testing notes

The pure half lives in `Sources/Tina/Services/HostsProfiles/HostsProfilesSupport.swift`:
line validation, the managed block, its removal, the change signature and
backup retention. `Tests/HostsProfilesTests.swift` pins valid and invalid
entries, injection attempts, replacement and clearing, unbalanced markers,
CRLF normalization, retention and the stored format.

The privileged half is verified on a real Mac: enable a profile, confirm name
resolution, add a line by hand, toggle or save again and confirm the
hand-written line survives, turn off every profile and confirm only Tina's
block disappears, and verify a timestamped backup was created under
`HostsBackups`. Cancelling the initial password prompt must leave the file
unchanged.
