# Automatic input source

Automatic input source gives each app the keyboard input source you want when it
launches and whenever you return to it. It replaces remembering to press
⌃Space after every app switch, and the system-wide "automatically switch to an
input source for a document" setting that only remembers one source per app.

## What it does

- **Two moments per app.** The first activation after an app launches can
  differ from every activation after it. A rule is keyed by the app's bundle
  identifier.
- **Four answers.** A rule can follow the global default, use a fixed input
  source, remember the source that app last used, or not switch at all.
- **Global default.** Answers for apps with no rule, with its own launch and
  return behaviors.
- **Never switch.** Apps on this list keep whatever source is active. The list
  wins over a rule and over the global default.
- **Manual switching.** The menu panel shows the current source and lists the
  enabled ones; one click switches now.
- **Floating switch indicator HUD.** An optional, click-through overlay shows
  the active input source whenever the source changes or (optionally) when you
  switch apps. It works independently of automatic switching, supports live
  preview in Settings, and offers configurable duration (`1`, `2`, `3`, or `5`
  seconds), style (`Icon and text`, `Icon only`, or `Text only`), size
  (`Normal`, `Medium`, or `Large`), caret-anchored placement (`Above`, `Below`,
  or `Right` of the text caret, with an optional caret-only mode), and fallback
  placement (`Screen` bottom-center or `Mouse` pointer).
- **Rules file.** Export and import the global default, exclusions and rules as
  JSON, so the same file can live in a dotfiles repository.

## How it works

Tina watches which app becomes active and then asks the Text Input Sources
services to select a source. It never installs a keyboard event tap, so it
cannot delay or swallow a keystroke. Because of that, automatic switching and
screen/pointer HUD placement need no permission: watching app activation and
selecting an input source are both allowed without Accessibility.

When the **Switch indicator** is configured to follow the text caret
(`preferCaret` or `caretOnly`), Tina reads the focused text caret bounds via
**Accessibility** (`AXFocusedUIElement`, off the main thread with a short
timeout, skipped during secure input). Without Accessibility, Settings offers a
permission prompt row and the HUD falls back to screen or mouse placement (or
stays hidden when caret-only mode is enabled).

The order for every activation is:

1. The app is on the Never switch list.
2. The app has a rule; its launch or return behavior applies.
3. The rule follows the global default; the same timing of the global default
   applies.
4. Otherwise the global default for this timing applies.
5. If the chosen source is already active or no longer enabled, nothing
   happens.

"First activation" means the first time Tina sees the app come to the front
since that app process launched. Apps that were already running when Tina
started count as returning apps, so their return behavior applies. The memory
of what has been activated lasts for one Tina session and is never written to
disk.

Switching is skipped while a password field holds secure input. It resumes on
the next activation after secure input ends.

Super Key, Command Bar and the panel's manual buttons switch sources on a
gesture. Automatic switching only acts after an app becomes active, so a manual
choice made afterwards is the last word.

## Rules file

Export writes a file like this:

```json
{
  "format": "tina.auto-input-source",
  "version": 1,
  "global": {
    "firstActivation": { "kind": "noSwitch" },
    "reactivation": { "kind": "fixed", "sourceID": "com.apple.keylayout.US" }
  },
  "excludedBundleIDs": ["com.apple.Terminal"],
  "rules": [
    {
      "bundleID": "com.example.Editor",
      "appName": "Editor",
      "timings": {
        "firstActivation": { "kind": "fixed", "sourceID": "com.apple.keylayout.US" },
        "reactivation": { "kind": "rememberLast" }
      }
    }
  ]
}
```

A hand-written file may leave out `format`; a different value is refused. A
`version` newer than the app refuses rather than half-reads. Bundle identifiers
are limited to letters, digits, dots, hyphens and underscores, duplicate apps
and exclusions are dropped, and the global default cannot follow itself.

Importing replaces the global default, exclusions and rules. The source each
app last used stays on the Mac, because it is habit rather than configuration.

## Limitations

- Only app-level rules. Browser domain rules and terminal program rules are not
  part of this version.
- "Remember last source" records the source that was in effect while the app
  was in front, whether the user or a rule chose it.
- Switching happens on every activation, with no debounce. Very fast ⌘Tab
  cycling can make the source change several times in a row.
- Nothing switches while secure input is on, so a password prompt delays the
  rule until the next activation.
- No usage statistics or per-input-source global shortcuts. Caret-anchored HUD
  placement requires Accessibility and falls back to screen/pointer placement
  in apps that do not expose caret bounds (or while secure input is active).
- A rule for an app that is no longer installed stays in the list and is
  marked, so reinstalling the app restores its behavior.

## Testing notes

The pure half lives in
`Sources/Tina/Services/AutoInputSource/AutoInputSourceSupport.swift`: the rules
model, precedence, stored formats, sanitizing, indicator decision/placement
logic and the rules file. `AutoInputSourceService.swift` adds the activation
and input-source observers, source selection and last-used recording, and
`AutoInputSourceIndicatorHUD.swift` manages caret lookup and the floating
overlay panel.

`Tests/AutoInputSourceTests.swift` pins the decision order, exclusions, fixed
and remembered sources, missing or disabled sources, import failures, storage
round-trips, indicator placement/decision logic, the defaults and backup
boundaries, and the complete set of localized strings.

Run `./build.sh --dev` and `./build.sh --test-suite=keyboard` (or
`./build.sh --test-suite=utilities`) before changing either half.
The build and the test suite were run for this version; the activation timing
with real apps, the visual result in Settings and the menu panel, and the
interaction with hardware input sources still need a manual check on a Mac.
