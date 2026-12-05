# Tina test harness

Run commands from the repository root. See the [verification table](../docs/DEVELOPMENT.md#choose-verification) for which checks a change needs.

| Task | Command |
| --- | --- |
| Discover exact suite IDs | `./build.sh --list-tests` |
| Compile and run targeted suites | `./build.sh --test-suite=NAME --test-suite=OTHER` |
| Run default suites and shell contracts | `./build.sh --test` |
| Compile the test executable for repeated runs | `./build.sh --test-build-only` |
| Run a freshly built executable through the wrapper | `./build.sh --test-run-only` |
| Run only shell and repository contracts | `./build.sh --test-shell-only` |

For repeated runs, `./build/metrics-tests --suite=NAME` uses the existing binary. Rebuild it after editing Swift tests or their production sources.

## Wire a regression test

1. Find the suite that owns the behavior in [MetricsTests.swift](MetricsTests.swift). Reproduce the bug when possible and cover a valid case that the fix must preserve.
2. A new `*Tests.swift` file is compiled automatically. Expose `enum …Tests` with `static func run(_ suite:)` and call it from the appropriate registered group in `MetricsTests.swift`. Use `suite.expect` and `suite.expectClose`. A suite with zero assertions fails.
3. Add any newly referenced production file to `TEST_SOURCES` in [build.sh](../build.sh). Extract reusable logic into `Core` or `Services` when that keeps the test independent of SwiftUI.
4. If moving or changing a declaration selected by [generate_sources.py](generate_sources.py), update that extractor and regenerate by running the test build. The generated sources under `build/generated-tests` come from the declarations it selects.

For a native UI or permission issue, preserve the testable behavior in the harness and record the separate native check. [Native evidence and screenshots](../docs/AGENT-GUIDE.md#screenshots)
