# Live captions

Use **Features hub → Sound → Live captions** to install the feature.
On Apple Silicon Macs running macOS 14.4 or later, Tina can transcribe
computer audio, a microphone or both. Translation requires macOS 15 or later.

## Start, pause and stop

1. In the menu panel, open **Live captions**. Computer audio is the default.
   Choose **All applications** or search for one running application.
   The selection covers the application, potentially including several tabs.
2. To include your voice, turn on **Microphone** and choose a specific
   input or **System default**. For microphone only, enable it first, then
   switch off **Computer audio**. Check the level indicators for each source.
3. Choose **Start listening** or press **⌃⌥S**. Configure the shortcut in
   caption settings or Keyboard shortcuts. Starting enables the master switch.
4. **Pause** releases the inputs and pauses any caption recording. **Resume**
   continues the session, including that recording unless you stopped it.
   **Stop recording** leaves transcription running.
5. Close the bar, choose **Stop listening**, or press **⌃⌥S** again to finish.
   Turning off the master switch in Settings also stops listening.

Changing inputs keeps the session. If recording, confirm saving the current
clip before switching, then start a new recording if needed. Changing the
recognition language ends the session. Changing the translation target or
display mode leaves the session running.

## Use the floating bar

Drag the top of the bar to move it, and resize it to fit your display.
The bar stays above full-screen apps and across Spaces. Its text normally
passes clicks through to the app beneath it. Move the pointer to the toolbar
for controls. In a narrow window, look under **More** for language choices.

- **Appearance & settings** lets you adjust the font, line count, colors,
  outline, background and highlighting of changing words.
- **Select text** freezes the displayed text for copying. Listening continues.
  Choose **Live** to catch up. You can also copy the last finalized sentence
  or current translation from **More**.
- Before sharing your screen, use the eye button to hide captions and
  previews. Use the menu panel to show them again. **Hiding leaves listening
  and recording active.** Pause for a private conversation. Check what the
  other participant can see, especially if you opened an exported file or
  pasted text into another app.

## Recognition, permissions and privacy

| Selection | Permission needed |
|---|---|
| All computer audio or one app | System Audio Recording |
| A microphone | Microphone |
| Both inputs | Both audio permissions |
| Apple Speech (default) | Speech Recognition, in addition to the selected inputs |

Apple Speech runs on this Mac. On macOS 14 and 15 enable **System Settings →
Keyboard → Dictation**. The language picker offers installed on-device
recognition languages. Add missing languages in System Settings.

In **Settings → Live captions → Enhanced phrases**, enable phrase hints
and enter names or technical terms, one per line, then save. Each language
can have up to 50 phrases of 60 characters each. Disable individual entries
to omit them from the next recognition request.

### Optional mixed Chinese and English recognition

In **Recognition and speakers**, Tina looks for the separately installed
Homebrew `whisper-cli` at `/opt/homebrew/bin/whisper-cli`. This local program
receives the audio for transcription when you select Whisper. Only use a
trusted installation. Reopen Settings after installing it.

With listening stopped, choose **Download** and confirm the 148 MB Whisper
base model from Hugging Face. Tina checks the file's size and SHA-256 digest
and tests loading it. Once ready, enable **Use Whisper instead of Apple
Speech**. This mode works offline without Speech Recognition permission.
With active phrases, Tina runs two local decodes and can choose the similar
alternative if it matches additional saved terms without changing numbers.
This adds latency. Private terms stay in Tina and never enter command-line
arguments. The recognizer must produce the term for it to be selected.
To remove the model,
stop the session and switch back to Apple Speech before choosing **Delete**.

**Distinguish speakers** assigns approximate labels within the session.
It can confuse voices and overlapping speech. Check these labels before
sharing a transcript.

## Record audio during a session

Listening alone keeps audio in memory. Choose **Record** to save the selected
inputs from that point onward. Dual-source clips mix both inputs into one
mono track. Stop recording or end the session to finish a clip. Each new
recording creates another clip.

Open **Caption recordings** in the menu panel to reveal, export or delete
finished clips. The list shows the source, offset into the session and
duration. A clip started partway through a meeting begins later than the
full transcript. Tina keeps the CAF audio and JSON metadata under
`~/Library/Application Support/Tina/Captions/Audio/` even if you choose a
custom transcript folder or disable transcript auto-save. Exporting a clip
leaves the original in place.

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
- **Delete session** and **Clear history** remove managed session files in
  the current folder. If associated recordings exist, Tina asks for confirmation
  before removing them too. Exported copies remain. Check **Caption recordings**
  separately for clips without a saved transcript.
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
- A session that never produced a finalized line writes no transcript, and a failed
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
  original text. Use the translation test in Settings to check a language pair
  without starting a session.

### Review and export

Choose **Review & export** in the menu panel or on the bar. While listening,
this shows a snapshot of finalized lines. After stopping, you can edit speaker
labels and undo the last change. For translated or bilingual exports, select
a target and choose **Translate missing / retry**. Review any missing lines
before exporting. Speaker labels and translations can be saved with completed
sessions. The original text stays available for direct export.

## Limits

- **Recorder conflicts.** Live captions and the separate screen/audio recorder can both read
  the system audio tap. They are mutually exclusive (including audio-only
  recordings): stop captions and wait for them to finish stopping before
  starting a standalone recording. Standalone recording entry points refuse while captions are
  starting, listening or releasing audio; captions refuse while the recorder is
  preparing, recording or finishing. Use **Record** inside the caption bar to record while listening.
- **Protected audio.** Audio that macOS itself withholds from taps (some DRM
  playback) cannot be captioned.
- **Echo.** When listening to both sources, the microphone may pick up the
  speakers. Headphones can help.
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
