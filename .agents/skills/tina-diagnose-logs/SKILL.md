---
name: tina-diagnose-logs
description: Inspect Tina's local rolling logs, macOS Unified Logging, crash reports, and performance watchdog signals to locate unknown bugs or performance issues and file structured bug reports.
---

Follow the [agent diagnostics guide](../../../docs/AGENT-DIAGNOSTICS.md). Check the installed Tina version first, correlate `~/Library/Logs/com.tina.utils/tina-current.log` (and `.log.gz` archives), `/usr/bin/log show` (never bare `log` in zsh), and `DiagnosticReports`. Prioritize `[ERROR]`/`[FAULT]`, `main_thread_hitch`/`main_thread_hang`, `slow_op=`, `memory_pressure`, `tap_disabled`, and unexpected `organizer_mode_changed` entries. Redact private data, deduplicate existing issues with `gh issue list`, separate observed reproduction from code/log inference per [AI-CONTRIBUTIONS.md](../../../docs/AI-CONTRIBUTIONS.md), and structure reports after [bug_report.yml](../../../.github/ISSUE_TEMPLATE/bug_report.yml).
