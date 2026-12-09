# Clipboard history

Clipboard history keeps a searchable local record of copied text, links,
colors, images and files, with PastePal-style custom collections, a bottom card
bar or list view, item descriptions, paste stacks, text-case transforms and
privacy-first pasteboard hygiene.

The feature is installed by default under **Settings → Features → Clipboard &
Files → Clipboard History** and configured in **Settings → Clipboard**.

## What it does

- **PastePal-style collections.** Organize saved items into up to 50 custom
  collections, each with a custom name, color and SF Symbol icon. Items placed
  in any collection are **preserved across history limits, retention cleanup
  and duplicate copies**, and can be filtered in the bottom card bar, list mode
  and menu bar panel.
- **Bottom card bar & list mode.** Open the quick history window with its
  global shortcut:
  - Switch between `All` and your collections with the top collection strip or
    keyboard shortcuts (`⌘[` / `⌘]` and `⌃Tab` / `⇧⌃Tab`).
  - Drag history cards directly onto a collection tab to archive them, or drag
    items straight into other apps.
  - Filter by content type (`All`, `Text`, `Link`, `Image`, `Files`, `Color`).
  - Pin the bottom bar so it stays open while you copy and paste repeatedly.
- **Item descriptions.** Add or edit a searchable description on any history
  entry from its context menu; descriptions are searchable in both Clipboard
  History and the Command Bar and survive re-copying the same content.
- **Edit copied Finder images.** When Screenshot is installed, image files
  copied in Finder can be opened directly in the Screenshot Editor from
  clipboard history.
- **Paste stack & text transforms.** Queue multiple items for sequential
  pasting (paste stack), paste as plain text, pin favorites, preview files and
  transform text case from entry menus.
- **Streamlined settings.** **Settings → Clipboard** groups options into core
  behavior, collection management and storage/retention, keeping advanced and
  privacy options collapsed by default.

## Permissions

- **Browsing, searching and copying back to the clipboard:** Requires **no
  permissions**.
- **Direct pasting into the frontmost app & Paste Stack:** Uses
  **Accessibility** to synthesize `⌘V` (and to monitor `⌘V` while a paste stack
  is active). Without Accessibility, selecting an item still copies it to the
  clipboard so you can paste manually.

## Storage, backups and privacy

- **Local owner-only storage.** Entries (`ClipboardHistory.json`), collections
  (`ClipboardCollections.json`), image payloads (`ClipboardImages/`) and copied
  file previews (`ClipboardFiles/`) are stored under
  `~/Library/Application Support/<bundle id>/` with owner-only permissions
  (`0700` / `0600`).
- **Excluded from Settings backups.** Clipboard history entries and collections
  stay on this Mac and are never exported in Settings backups; only preferences
  (limits, retention, layout and ignored-app settings) are backed up.
- **Concealed and transient copies.** Items marked with standard pasteboard
  conventions (`org.nspasteboard.ConcealedType`, `org.nspasteboard.TransientType`,
  including password managers and Tina's own verification codes) are skipped.
- **Ignored apps & Auto clear.** Exclude specific apps from recording, and
  optionally enable **Auto clear clipboard** to wipe the system clipboard after
  a delay, sleep or lock while keeping your saved history intact.

## Verification

Run the clipboard suite and staged app self-test:

```sh
./build.sh --test-suite=clipboard
./build.sh --dev
'./build/stage.noindex/Tina (Developer).app/Contents/MacOS/TinaDeveloper' --selftest
```
