---
name: tina-verify-change
description: Reproduce a reported Tina bug or verify a Tina patch. Use to choose a test suite, check whether the app bundle builds, or prepare a review handoff with macOS evidence.
---

# Verify a Tina change

1. Identify the failing behavior and a valid case that should still work. Trace other callers of the same logic. For a regression, capture a failing assertion on the baseline when reproducible and rerun the same check after the fix. Use the [verification table](../../../docs/DEVELOPMENT.md#choose-verification) to choose checks for the diff.
2. Find the registered suite with `./build.sh --list-tests` and run `./build.sh --test-suite=NAME`. Check the output for the expected suite name and a nonzero assertion count. Wire missing regressions through the [test harness](../../../Tests/AGENTS.md). For agent docs or skills, run the docs check and the walkthroughs relevant to routing changes.
3. For runtime, UI, or bundled-resource changes, verify the app build and run its bundled selftest using the [Developer commands](../../../docs/DEVELOPMENT.md#local-setup). For native interaction evidence, record the exact bundle path you exercised. Use the [screenshot rules](../../../docs/AGENT-GUIDE.md#screenshots) and the [permissions guide](../../../docs/PERMISSIONS.md) when relevant.
4. Use the [verification record](../../../docs/AI-CONTRIBUTIONS.md#record-verification) to report the source, exact commands, results, and verification gaps.
