# Troubleshooting

A quick guide to the snags people hit most. If none of it helps, jump to [reporting a useful bug](#reporting-a-useful-bug) at the end.

The permission and uninstall commands below all point at Tina's bundle identifier, `com.tina.utils`.

## The app will not open

Tina's GitHub releases and local builds are signed with a stable local identity when possible, but they are not notarized. macOS Gatekeeper may stop one on the first launch. To open it anyway, do one of these.

1. Right click, or Control click, Tina in Applications, choose Open, and confirm.
2. Or open System Settings, Privacy and Security, find the note about Tina being blocked, and click Open Anyway.

Tina lives in the menu bar, so once it starts, look for its icon up there rather than in the Dock.

## The built-in update fails

Releases up to and including 3.7.1 expected the disk image to carry an
Apple-anchored Developer ID signature, but releases are self-signed, so the
installer stopped at its DMG check and kept the old version. The saved failure
reason is `fail-dmg-verify`.

Install that one release from GitHub by hand: open `Tina-<version>.dmg`, drag
`Tina.app` to Applications, and confirm the Gatekeeper prompt as above. From
the next release on, the installer pins the certificate that signed the
installed app, so in-place updates work again.

`fail-dmg-verify` or `fail-verify` also occurs when updating across different
signing certificates (for example, moving from a locally built self-signed app
to an official GitHub release, or after regenerating `tina-signing.keychain-db`).
In-place updates also cannot run while Tina is launched from a read-only disk
image or under Gatekeeper App Translocation — copy `Tina.app` to
`/Applications` first and relaunch from there.

## A feature does nothing, or a permission will not stick

Most features lean on a macOS permission, which the [permissions guide](PERMISSIONS.md) lays out. When something does nothing, walk through this.

1. Open System Settings, Privacy and Security.
2. Find the permission the feature needs and make sure Tina is listed and switched on.
3. If it is listed and still quiet, toggle it off and back on.

Tina keeps an eye on Accessibility and Screen Recording, so features tend to wake up within a second or two of a grant, with no relaunch needed.

### Accessibility

This one powers mouse and scroll enhancements, Input Remapping, Typing Sounds, Text Snippets, Window Layout, the switcher and Window Groups, Window Pinning hand-off, Dock Preview, Menu Bar Organizer layout editing and floating bar, TOTP global paste shortcuts, caret-anchored Auto Input Source HUD, Finder cut and paste, automatic Finder New File toolbar restore, and quit on close. If they do nothing, open System Settings, Privacy and Security, Accessibility and confirm Tina is switched on. If you rebuilt the app yourself, its signature can shift and macOS may treat it as a different app, so remove the old Tina entry with the minus button and grant it again. For steady local signing while you develop, see the [contributing guide](../CONTRIBUTING.md).

### Screen Recording

This one feeds window titles and thumbnails in the switcher and Dock Preview, live mirrors in Window Pinning, Menu Bar Organizer live icon previews and floating bar, Dynamic Island Screen Watch, screenshots, copy text/QR from screen, magnified color picking and screen recordings. If previews fall back to app icons or Dock Preview stays unavailable, switch Tina on in System Settings, Privacy and Security, Screen Recording. macOS may ask you to quit and reopen the app after you grant it.

### Input Monitoring

This is needed only by the recorder's optional key overlay. Turn the switch on in the recorder settings and Tina asks for the grant; if the keys still do not appear while recording, check System Settings, Privacy and Security, Input Monitoring. A local build whose signature changed can leave an old, switched-on Tina entry that no longer trusts the app: remove the entry with the minus button, grant it again, then quit and reopen Tina.

### System Audio Recording

This permission is used by the mixer, the optional live equalizer, Live Captions and system audio capture for screen and audio-only recordings. If a feature asks for it, open System Settings, Privacy and Security, Screen and System Audio Recording, and switch Tina on. See the [permissions guide](PERMISSIONS.md#system-audio-recording) for what each feature does with the audio.

### Automation

Finder cut and paste, the uninstaller, Cleaner, Quick Toggles (Empty the Trash / Restart Finder), Command Bar system/Finder actions, Music app blocker and supported music playback controls in Dynamic Island may ask for Automation. If a Finder or playback action does nothing after a denial, open System Settings, Privacy and Security, Automation, and allow Tina for the target app.

## Menu Bar Organizer: missing icons or floating bar fallback

- **Missing hidden icons or Tina's own icon:** Open **Settings → General → Menu Bar** and click **Show All** (or **Option-click** the organizer's toggle icon in the menu bar to show both Hidden and Always Hidden sections). If Tina's own menu bar icon is missing, reopen Tina or click **Show Tina's icon** in Settings to expand collapsed sections and restore visibility. On macOS versions with per-app menu bar visibility, also check **System Settings → Menu Bar → Allow in the Menu Bar**.
- **Dividers out of order:** In the native menu bar, dividers should sit in order from left to right: `always-hidden || hidden | toggle | Tina`. Use the Ice-style visual layout bars in **Settings → General → Menu Bar** (or **Reset** / **Show All**) to re-establish a clean layout.
- **Floating bar opens natively instead:** The floating bar requires both **Accessibility** and **Screen Recording**, plus a confirmed safe display position (including room around a pinned Dynamic Island). When either permission is missing or placement cannot be confirmed, Tina intentionally falls back to native menu bar expansion.

## Hosts Profiles: `/etc/hosts` ACL or marker errors

- **One-time ACL after first approval:** After one administrator approval, Tina adds a per-user macOS ACL (`user:<username>:allow:read,write,append`) to `/etc/hosts` while preserving `0644 root:wheel`, so subsequent toggles and saves need no password. If a macOS update resets `/etc/hosts`, Tina will simply prompt once again on the next write.
- **Inspect or revoke the ACL:** Run `ls -le /etc/hosts` to view it, or `sudo chmod -N /etc/hosts` to remove the ACL.
- **Unmatched markers / recovery:** If `/etc/hosts` was edited by hand and one of Tina's managed-block markers was removed, Tina refuses to overwrite the file. Restore the missing marker or recover a full pre-write backup from `~/Library/Application Support/com.tina.utils/HostsBackups/` (`com.tina.utils.dev` for Developer builds).

## Finder New File: missing menu or toolbar button

- **Context menu does not appear:** Enable **New File** under **System Settings → Login Items & Extensions → Finder Extensions** (each app variant has its own extension toggle). On Desktop or Documents folders synced with iCloud Drive, Finder can omit right-click extensions — add the **New File** button to the Finder toolbar via **View → Customize Toolbar** instead.
- **Toolbar button disappeared or hidden:** In narrow Finder windows, check under **`»`** at the right edge of the toolbar. To put a removed button back, open **Settings → Finder → New File** and click **Restore toolbar button** (uses existing Accessibility if granted, or shows manual **View → Customize Toolbar** steps).

## Clipboard history does not copy or paste

First check whether a fresh copy appears in history. History must be enabled,
and copies from excluded apps or marked as concealed are not saved. Compare
copy-only followed by Command-V with automatic paste. If only automatic paste
fails, check Accessibility and the app that should receive the paste.

A failed history copy sounds the system alert and does not trigger automatic
paste. A request also fails after five seconds, or if another history copy is
still pending. Expired requests that have not started are skipped. A write
already in progress can still change the clipboard; it cannot be rolled back.

If another app stops answering a clipboard read, history waits for that read
to end instead of adding more reads behind it. The deadline does not unblock
macOS. If copying fresh text does not restore history, quit and reopen the
source app and Tina. Include the source app and macOS version in a report;
do not include private clipboard content.

## Homebrew and your shell startup files

Homebrew inside Tina uses the proxy and `HOMEBREW_*` settings your shell
exports, so it reaches the same servers as Terminal. To find them, Tina
starts your login shell once per launch, the way Terminal does, which reads
`~/.zprofile` and `~/.zshrc`. Because Tina starts it, a startup file that
reads a protected folder asks for access in Tina's name.

During that run `TINA_RESOLVING_ENVIRONMENT` is set to `1`. A startup file
can check it to skip work that only makes sense in a terminal window, such as
starting a multiplexer or a slow prompt:

```sh
[[ -n $TINA_RESOLVING_ENVIRONMENT ]] && return
```

## Keeping settings in your dotfiles

At each normal launch, Tina reads `~/.config/tina/settings.plist`.
An absolute `XDG_CONFIG_HOME` selects the parent of `tina/`. The Developer
build uses `tina-dev/`. Git, Stow or Home Manager can own the file,
including a symlink to a read-only target. Edits made during a session take
effect the next time you launch the app.

Create a starting file with **Save to settings file…** under Settings >
Advanced > Backup, which shows the path and asks before writing, or export
from the command line. Backups include portable configurations such as your
text snippets, hosts profiles (`hostsProfilesData`), automation and input
remapping rules, radial menu items and custom Finder New File definitions (not
template file bytes; TOTP accounts and Keychain secrets are excluded), so
review the contents before sharing one.

```sh
/Applications/Tina.app/Contents/MacOS/Tina --export-settings ~/.config/tina/settings.plist
```

Keep the backup version and the `settings` dictionary. You can trim the
dictionary to just the settings you want to manage. Omitted preferences and
snippets stay local, and the app only reads this file during normal use.
An explicit export or save replaces its destination with a complete snapshot,
and the app never writes the file on its own. The file applies at every launch,
so save again after changing settings in the app, or the next launch brings
the saved values back. A read-only target, such as a
Nix store link, is left unchanged and the save reports that it failed.
Export to a separate path to review changes to a hand-maintained file.
The Import button and `--import-settings FILE` restore the backup. On the next
launch, values declared in the XDG file take precedence over the imported ones.
Quit the app before importing from a script.

Apps opened from Finder inherit the login environment. To choose a custom
folder, set it with `launchctl setenv XDG_CONFIG_HOME "$HOME/my-config"` and
reopen Tina.

## Resetting permissions

To wipe Tina's granted permissions and let macOS ask again from scratch, pick one of these.

- **From the app.** **Settings → Advanced → Clear all permissions** clears every TCC permission you granted, disables the Finder New File extension, restores normal charging (Charge Limit) and fan control, unregisters the privileged fan/charge-limit helper daemon, restores normal sleep if closed-lid mode disabled it, and removes the login item and closed-lid `sudoers` rule — while leaving the app installed.
- **From Terminal.** Reset all of Tina's privacy permissions at once.

  ```sh
  tccutil reset All com.tina.utils
  ```

  Or reset a single kind, for example.

  ```sh
  tccutil reset Accessibility com.tina.utils
  tccutil reset ScreenCapture com.tina.utils
  tccutil reset ListenEvent com.tina.utils
  ```

  A self-built Developer variant has its own grants under
  `com.tina.utils.dev`. Resetting is the way out when System Settings
  shows the permission as granted but the app disagrees — that happens when a
  grant was given to an earlier ad-hoc build whose signature no longer matches.

## Clean uninstall

Use **Settings → Advanced → Uninstall** inside Tina, or run the bundled uninstall script from the repository:

```sh
./Tools/uninstall.sh
```

Both paths stop the app, restore normal sleep, charging, fan control and Space rearranging (`mru-spaces`), unregister the privileged fan/charge-limit helper daemon, disable the Finder New File extension, remove the login item and optional closed-lid `sudoers` rule, reset privacy permissions, and delete the app bundle, preferences (`ByHost` included), Application Support data, caches and HTTP storages.

If you used **Hosts Profiles**, turn off all profiles first to remove Tina's managed block from `/etc/hosts` (and optionally run `sudo chmod -N /etc/hosts` to remove the per-user ACL). TOTP Keychain items (`<bundle id>.totp`) survive uninstalling, so delete accounts in Settings first if you want them purged.

If you prefer manual removal, avoid just dragging `Tina.app` to the Trash when Fan Control, Charge Limit, Keep Awake closed-lid mode, Fixed Space Order, Finder New File or Launch at Login was enabled — run **Clear all permissions** in **Settings → Advanced** first so macOS restores system settings and unregisters the helper daemon and Finder extension, then quit Tina, move it to the Trash and clear any remaining grants:

```sh
tccutil reset All com.tina.utils
```

## Reporting a useful bug

A clear report gets fixed faster. Try to include the following.

- **What you did**, what you expected, and what actually happened.
- **Your versions**, both the Tina version from Settings under About and your macOS version, plus your Mac model, display setup, app/macOS language and installation method.
- **Steps to reproduce**, as specific as you can make them.
- **A screenshot or short screen recording**, when the issue is something you can see.

If you have a build from source, the self test prints a quick health summary that is handy to paste in.

```sh
# Release build
'./build/stage/Tina.app/Contents/MacOS/Tina' --selftest
# Developer build
'./build/stage.noindex/Tina (Developer).app/Contents/MacOS/TinaDeveloper' --selftest
```

### Collecting local diagnostic logs

Tina records operational errors, lifecycle events, and slow-operation warnings locally in macOS Unified Logging and in an owner-only rolling compressed store at `~/Library/Logs/com.tina.utils/` (`com.tina.utils.dev` for Developer builds). Archives are gzip-compressed automatically and pruned after 7 days or 10 MB.

```sh
# Inspect the active rolling log
tail -n 100 ~/Library/Logs/com.tina.utils/tina-current.log

# Inspect recent macOS Unified Logging entries (last hour; use /usr/bin/log in zsh)
/usr/bin/log show --last 1h --info --predicate 'subsystem == "com.tina.utils" OR subsystem == "com.tina.utils.fan-control"'
```

To temporarily capture verbose `info` or `debug` entries when reproducing an issue, launch with `TINA_LOG_LEVEL=debug` (or `defaults write com.tina.utils diagnosticsLogLevel debug`, and delete the key afterwards).

Open a report from the [new issue](https://github.com/zbl-jerry/tina/issues/new/choose) page, and see [support](../SUPPORT.md) for every way to get help.
