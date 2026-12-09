# Live captions

Live captions turn the sound your Mac is playing into text on screen. It is
meant for meetings, classes, streams and local videos: anything you can hear,
without opening a second app or sending audio to a server.

The feature is part of the **Sound** group in the Features hub. Install it
there, then start listening from the menu panel, the Settings page or the
global shortcut.

## Start and stop

- **Menu panel → Live captions → Start listening.** The same switch stops a
  running session; the panel names the state and shows the line being spoken.
- **Global shortcut (⌃⌥S by default),** configurable in the caption settings
  and on the central Keyboard shortcuts page.
- The menu bar icon shows a small captions badge while the Mac is being
  listened to, even when the panel is closed.

Starting turns the feature's master switch on if it was off. The master switch
in Settings stops listening and releases the audio tap when you turn it off.

## What appears on screen

A floating caption bar appears near the bottom of the display under the
pointer. It:

- does not take focus from the app you are using;
- passes clicks through everywhere except the 22-point grab strip at its top,
  which you can drag to move it (the normalized position is remembered and
  reused across displays);
- fades after about six seconds without sound and returns with the next line;
- follows the size and line-count settings live;
- stays on every Space and over full-screen apps.

The bar shows the newest partial line while speech is recognized, then the
final line. Lines are also appended to the session transcript.

## Languages and macOS

Captions require **macOS 14.4 or later** on Apple Silicon, because the system
audio tap arrived in 14.4. The feature is hidden on 14.0–14.3.

Recognition uses Apple's **on-device** Speech recognition. The language picker
lists only locales that have an on-device model on this Mac, defaulting to the
system language. A language without an on-device model can be added in System
Settings; Tina does not fall back to a server.

On macOS 14 and 15 the system **Dictation** setting must be on. If recognition
is unavailable, Tina names the reason in the panel and Settings instead of
listening silently.

## Permissions

Two permissions are involved:

- **System Audio Recording** — the same grant the recorder and mixer use, so
  Tina can hear the mix of every app. Tina does not capture the screen.
- **Speech Recognition** — the per-app grant that lets Tina turn audio into
  text.

Both appear in the Features hub's permissions portal and in the caption
settings when missing. Declining either leaves the feature installed but
stopped, with the reason shown.

## Privacy

Recognition runs on this Mac. Audio is not recorded to disk, is not sent to a
server, and no account, API key or network request is involved. The session
transcript is written only to the local captions folder. Deleting a session
removes its managed files in the currently selected folder; Tina does not
search other folders or remove exported copies.

## Sessions and export

While listening, Tina builds a local session containing each finalized line
with its start and end time, the recognition language and the session start.

- Sessions are saved automatically in
  `~/Library/Application Support/Tina/Captions/` unless you turn auto-save off.
- **Settings → Live captions → Save folder** can point at another folder. The
  access is remembered with a security-scoped bookmark; the folder location is
  not included in settings backups because the bookmark belongs to one Mac.
- The menu panel lists recent sessions. Each row can export:
  - **SRT subtitles** (`.srt`), with `HH:MM:SS,mmm` cue timing;
  - **Markdown** (`.md`), with a timestamped bullet per line;
  - **plain text** (`.txt`), one line per caption.
- Exported files are named from the session start time and full session ID,
  written beside the session, and revealed in Finder after export. If the
  filename is in use, Tina adds a number to the new export and preserves the
  existing file, including your edits.
  Exports need a folder that supports private staging and exclusive renames.
  If a custom folder rejects an export, choose **Retry in the default folder**
  in the warning. This retries the selected session and format and keeps your
  current history folder. The same action is available when preparing meeting
  notes. For future exports, use a writable local APFS folder on a volume with
  ownership enabled.
- **Copy all text** puts the whole transcript on the clipboard.
- **Prepare meeting notes…** exports the saved session as local Markdown and
  opens a selectable, structured meeting-notes prompt containing that file's
  exact path. Tina automatically copies the prompt and confirms only when the
  copy succeeds; **Copy prompt** retries, or you can select and copy it manually.
  An export failure leaves the clipboard unchanged. Tina does not call an AI
  service or send the transcript anywhere. You choose whether to use your own
  tool and share the file; a path alone does not let a remote tool read it.
- **Delete session** removes its managed JSON files in the current folder after
  confirmation. **Clear history** removes only verified Tina session files in
  that folder, leaving unrelated JSON, invalid files, links, and exports alone.
  New session files use the full session ID; genuine older files remain usable
  after a time-zone change without an automatic migration.
- If auto-save fails, Tina keeps the completed transcript in memory and shows
  a warning. Its row still supports **Copy all text**, export, and **Retry saving**.
  Restore access or choose a writable folder before retrying or exporting, and
  recover it before quitting Tina. Changing folders does not move or remove
  earlier checkpoints in the previous folder; history operations affect only
  the currently selected folder. Explicit delete/clear also discards the
  retained recovery text, even if an inaccessible disk file cannot be removed.
- Session updates use a hidden, owner-only `.tina-caption-transactions` folder
  beside the JSON files. Tina publishes complete files without overwriting a
  concurrently created entry. A changed entry is restored rather than deleted;
  if its original name is occupied, both items are preserved and the warning
  shows the preserved item's current path (or explicitly says it is unavailable).
  Keep those temporary files until you have recovered them.
- An interrupted update can temporarily lack its usual JSON filename. On the
  next launch, Tina recognizes only verified previous update checkpoints;
  a completed public file takes precedence. Before capturing that file for a
  later update, Tina retires verified older checkpoints for the same session and
  filename; uncertain reads or failed retirement stop the update before capture.
  Delete/clear retires eligible checkpoints so they cannot reappear. This covers application-process
  interruption, not uninterrupted filename availability or power-loss durability.
  Unsupported exclusive-renaming or private-folder permissions fail closed.
  A second cooperating writer must wait until the first operation ends and retry.
  Incomplete or unverified temporary artifacts are not automatically removed.
  This does not protect against another process deliberately altering Tina's
  private transaction folder or writing through an already-open file handle,
  nor reconstruct a checkpoint another program independently deleted.
- A session that never produced a finalized line writes no file, and a failed
  recognition run never leaves an empty or half-written session.

The transcript is plain local data. There is no sharing link, cloud backup or
account.

## On-device translation (macOS 15+)

On macOS 15 and later, Live Captions can optionally translate recognized speech
using Apple's on-device `Translation` framework:

- Choose **Original**, **Translation only** or **Bilingual** (which uses at
  least two bar lines) in Settings → Live captions, along with the target
  language (defaulting to the system language).
- Language models are prepared explicitly in Settings before listening; Tina
  never prompts for downloads during live captioning and never falls back to a
  server.
- While a translation is pending or unavailable, the caption bar shows the
  original text. Saved sessions and exports always store the original
  transcript.

## Limits

- **Recorder conflicts.** Live captions and the screen/audio recorder both read
  the system audio tap. They are mutually exclusive (including audio-only
  recordings): stop captions and wait for them to finish stopping before
  starting a recording. Recording entry points refuse while captions are
  starting, listening or releasing audio; captions refuse while the recorder is
  preparing, recording or finishing. This avoids two taps fighting over one
  output.
- **Protected audio.** Audio that macOS itself withholds from taps (some DRM
  playback) cannot be captioned.
- **Network and mic audio** are not sources in this version; only the Mac's own
  output mix is heard.
- **Recognition quality** is the system model's. Punctuation and proper nouns
  vary by language and audio quality.
- **Battery.** Continuous recognition and an audio tap use power. Stop
  listening when the meeting or video ends.

## Troubleshooting

| Symptom | What to check |
|---|---|
| "Speech Recognition is turned off" | System Settings → Privacy & Security → Speech Recognition → enable Tina. |
| "On-device recognition is not available" | Pick another language, or add the language's Dictation/voice model in System Settings → Keyboard → Dictation. |
| "Could not read your Mac's sound" | System Settings → Privacy & Security → Screen & System Audio Recording → enable Tina, then try again. |
| No text but the bar says listening | Check that the app is actually playing audio, that the output is not muted, and that Dictation is on (macOS 14–15). |
| A recording refuses to start captions | Stop the screen recording first; the two cannot share the tap. |
| Export fails | Choose **Retry in the default folder** in the warning to export the selected session while keeping its history folder. |

## Related

- [#38 — live captions](https://github.com/zbl-jerry/tina/issues/38)
- [#40 — session save and export](https://github.com/zbl-jerry/tina/issues/40)
- [#20 — on-device caption translation](https://github.com/zbl-jerry/tina/issues/20)
- [#22 — local meeting-notes prompt handoff](https://github.com/zbl-jerry/tina/issues/22)
