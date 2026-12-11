# Agent Diagnostics, Log Analysis, and Bug Triage Guide

Operational runbook for coding agents investigating unknown bugs, unexpected behavior, or performance regressions in Tina, and turning findings into actionable GitHub issues.

## 1. Where to read logs and runtime signals

Tina uses a dual-tier local diagnostics architecture (`Sources/Tina/Core/Diagnostics/` and `Sources/Tina/Services/Diagnostics/RuntimeWatchdog.swift`):

| Source | Path / Command | Notes |
| --- | --- | --- |
| **Active rolling file log (Release)** | `~/Library/Logs/com.tina.utils/tina-current.log` | Owner-only (`0600`), default file threshold `notice`. Flushes every 3s / 16 KB, immediately on `error`/`fault`. |
| **Active rolling file log (Developer)** | `~/Library/Logs/com.tina.utils.dev/tina-current.log` | Used by `Tina (Developer).app`. |
| **Rotated gzip archives** | `~/Library/Logs/com.tina.utils/tina-*.log.gz` | Rotated at 2 MB or UTC day rollover; pruned at 10 archives, 10 MB total, or 7 days. Inspect with `gzcat` / `zgrep`. |
| **macOS Unified Logging (`os.Logger`)** | `/usr/bin/log show --last 1h --info --predicate 'subsystem == "com.tina.utils" OR subsystem == "com.tina.utils.fan-control"'` | Captures `info` entries not written to disk by default (e.g. ignored screen-param notifications, transient retries). **Always invoke `/usr/bin/log`**, not bare `log` (which is a zsh builtin). |
| **Live stream (during reproduction)** | `/usr/bin/log stream --info --predicate 'subsystem == "com.tina.utils" OR subsystem == "com.tina.utils.dev"'` | Watch events in real time while reproducing an issue. |
| **macOS Crash / Hang Reports** | `~/Library/Logs/DiagnosticReports/Tina*` and `/Library/Logs/DiagnosticReports/Tina*` | `.ips` crash logs and `.diag` spin/hang reports. |
| **Installed version & preferences** | `defaults read /Applications/Tina.app/Contents/Info CFBundleShortVersionString` and `defaults read com.tina.utils` | Confirm exact version/build and feature flags before interpreting logs. |
| **CLI health & sensor probes** | `'/Applications/Tina.app/Contents/MacOS/Tina' --selftest` (or staged checkout binary) and `--sensors` | Quick non-interactive health check and hardware sensor dump. |

### Temporarily increasing log verbosity

Default file logging captures `notice`, `warning`, `error`, and `fault`. To capture `info` or `debug` lines on disk during a targeted reproduction:

```sh
# Option A: single launch via environment variable
TINA_LOG_LEVEL=debug /Applications/Tina.app/Contents/MacOS/Tina

# Option B: persist temporarily in UserDefaults (remember to clean up afterwards)
defaults write com.tina.utils diagnosticsLogLevel debug
# ... reproduce, inspect logs, then ALWAYS remove the override:
defaults delete com.tina.utils diagnosticsLogLevel
```

`diagnosticsLogLevel` is intentionally excluded from portable settings backups (`SettingsBackupSupport`).

## 2. Log format and key categories

Every rolling file entry has the structured format:

```text
2026-12-11T02:51:43.130Z [WARN] [menubar] organizer_mode_changed from=normal_hidden to=all reason=screen_params_changed screens=1
```

- Repeated identical keys inside a cooldown window are deduplicated by `LogRateLimiter` and report `(suppressed=N)` on the next emission. A high `suppressed=` count indicates a hot retry/failure loop.
- Major categories (`AppLogCategory` in [AppLog.swift](../Sources/Tina/Core/Diagnostics/AppLog.swift)):
  - **Core & runtime**: `lifecycle`, `features`, `permissions`, `perf`, `watchdog`, `process`, `storage`, `backup`, `update`.
  - **Input & event taps**: `event-tap`, `shortcuts`, `mouse`, `keyboard`, `radial-menu`, `snippets`, `auto-input-source`, `totp-hotkeys`, `quit-protection`.
  - **Menu bar & windows**: `menubar`, `MenuBarOrganizerLayout`, `MenuBarFloatingBar`, `window-capture`, `switcher`, `notch`, `window-layout`, `window-pinning`, `dock-preview`, `spaces-order`.
  - **Display, audio & hardware**: `display`, `display-presets`, `keep-awake`, `FanControl`, `ChargeLimit`, `audio`, `system-monitor`, `bluetooth`.
  - **Utilities & integrations**: `clipboard`, `shelf`, `recorder`, `agent-usage`, `cleaner`, `uninstaller`, `finder`, `homebrew`, `hosts`, `command-bar`, `media`.

## 3. Anomaly and performance signatures

Scan active and archived logs for these high-signal patterns first:

```sh
# Quick anomaly sweep across active log
grep -E '\[(WARN|ERROR|FAULT)\]|main_thread_|slow_op=|tap_disabled|memory_pressure|organizer_mode_changed' \
  ~/Library/Logs/com.tina.utils/tina-current.log | tail -n 120

# Sweep compressed archives for the past 7 days
zgrep -E '\[(ERROR|FAULT)\]|main_thread_hang|memory_pressure|tap_disabled' \
  ~/Library/Logs/com.tina.utils/tina-*.log.gz 2>/dev/null | tail -n 120
```

| Signature | Meaning & Thresholds | How to diagnose |
| --- | --- | --- |
| `main_thread_hitch` / `main_thread_hang` | `RuntimeWatchdog` (`CFRunLoopObserver` on `.defaultMode`). Warning `>= 250ms`, Error `>= 1000ms`. | Inspect `op=`, `elapsed=`, and nearby `slow_op=` or `system_did_wake`. Verify whether `op=` is a real synchronous block on main thread or an async span that forgot `tracksMainOperation: false` in `AppPerf.begin(...)`. Check `hitches=` and `maxHitch=` in `health stage=...` lines. |
| `slow_op=<name> elapsed=... threshold=...` | `AppPerf` span exceeded `thresholdMs` (`WARN` at 1×, `ERROR` at 4×). | Locate the `AppPerf.measure` / `AppPerf.begin` callsite for `<category>` and `<name>`, check if main-thread I/O, synchronous AppleScript/Process call, or repeated `FeatureRuntime.sync` caused the spike. |
| `memory_pressure level=warning\|critical` | Kernel memory-pressure event (`DispatchSource`). | Compare `phys=` across consecutive `health stage=...` checkpoints (`startup`, `memory_pressure`, `shutdown`) to distinguish a Tina memory leak from system-wide pressure. Inspect `slowOps=[...]`. |
| `tap_disabled tap=<name> reason=... rearmed=...` | macOS disabled a `CGEventTap` (`tapDisabledByTimeout` or `tapDisabledByUserInput`). | Occasional single re-arms during heavy system load are benign. Repeated `tapDisabledByTimeout` means the tap callback or main thread is stalling event delivery; check `tapTimeouts=` in `health` summaries and inspect the named tap's callback. |
| `organizer_mode_changed ... to=all reason=...` | Menu Bar Organizer transitioned to expanded mode. | Non-`user_*` reasons log at `WARN`. Check `reason=`, `check=`, and geometry (`area=`, `control=`, `hidden=`, `always=`, `protected=`) alongside `/usr/bin/log` `info` entries (`organizer_screen_params_ignored`, `organizer_validate_deferred`, `organizer_validate_transient_failure`). |
| `[ERROR]` / `[FAULT]` or high `suppressed=` | Operational failure or repeating fault loop. | Trace the `[category]` and message key back to its owning service in [DEVELOPMENT.md](DEVELOPMENT.md#code-map). Check preceding `permissions` and `lifecycle` lines for TCC revocation, sleep/wake, or display detach. |

## 4. Standard investigation workflow

Follow these steps when asked to hunt for unknown bugs or explain a user-reported anomaly:

1. **Verify target environment first**: check the running Tina version/build, macOS version (`sw_vers`), hardware/displays, and relevant `defaults read com.tina.utils` flags. Confirm whether logs come from Release (`com.tina.utils`) or Developer (`com.tina.utils.dev`).
2. **Collect all three log tiers**:
   - Rolling file logs (`tina-current.log` + recent `tina-*.log.gz`).
   - macOS Unified Logging via `/usr/bin/log show --info` covering the exact incident window (captures `info` breadcrumbs absent from disk).
   - Recent crash/hang reports under `~/Library/Logs/DiagnosticReports/Tina*`.
3. **Correlate a single timeline**: align timestamps (note rolling file logs use UTC `Z`, while `/usr/bin/log show` prints local timezone) around the anomaly, including `startup`, `system_will_sleep`/`system_did_wake`, `permissions`, `features`, and display events.
4. **Filter noise from real bugs**:
   - Confirm the bug still exists on `HEAD` (check `git log` / installed version vs repository commit).
   - Separate expected fallbacks (e.g. missing Accessibility/Screen Recording permission, single transient retry) from genuine defects (repeated errors, leaked resources, false positive triggers, crashes).
5. **Trace to source code**: map every confirmed anomaly to exact file paths and symbols, identify root cause vs symptoms, and check sibling callers for the same pattern.
6. **Clean up**: if you enabled `diagnosticsLogLevel` or launched a temporary Developer build, delete the temporary preference and stop stray processes.

## 5. Privacy and redaction before sharing logs

Tina's logger avoids recording user content and redacts home paths with `AppLog.redactedPath(_:)`, but before pasting logs or diagnostic output into a GitHub issue, always verify and strip:

- Local usernames or absolute paths outside `~`
- Any clipboard contents, TOTP secrets/accounts, private hosts entries/IPs, or personal window/document titles
- Unrelated system logs from other applications captured by `/usr/bin/log show`

## 6. Filing a GitHub bug report

Before opening an issue, follow [CONTRIBUTING.md](../CONTRIBUTING.md) and [AI-CONTRIBUTIONS.md](AI-CONTRIBUTIONS.md):

1. **Deduplicate first**: search open and recently closed issues (`gh issue list --state all --search "<keyword>"`) so you do not file a duplicate.
2. **One issue per root cause**: keep unrelated bugs in separate issues.
3. **Follow the repository bug report structure** ([bug_report.yml](../.github/ISSUE_TEMPLATE/bug_report.yml)):
   - Title: concise `fix(<scope>): ...` or clear bug summary.
   - **Problem description**: expected vs actual behavior, plus issue category (functional bug / performance hitch or resource usage / crash / UI layout).
   - **Environment**: Tina version + build, macOS version, language, Mac model & display setup, installation method, relevant permissions.
   - **Reproduction steps & evidence**: exact steps (or clearly state "observed in production logs; not yet locally reproduced"), sanitized log excerpts with timestamps, crash report summary if any, and `--selftest` output when relevant.
   - **Code analysis (when known)**: suspected root cause with file paths and symbols, explicitly distinguishing **reproduced behavior** from **log/code inference** per [AI-CONTRIBUTIONS.md](AI-CONTRIBUTIONS.md#record-verification).
4. **Permissions boundary**: only create/publish a GitHub issue when the user has asked you to do so.
