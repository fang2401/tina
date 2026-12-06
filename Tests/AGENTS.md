# Tina test harness

Use `./build.sh --list-tests` for suite IDs and `./build.sh --test-suite=NAME` for targeted checks. To repeat a check without rebuilding, run `./build/metrics-tests --suite=NAME` after compiling.

Call new `*Tests.swift` code from a registered group in [MetricsTests.swift](MetricsTests.swift). Add referenced production sources to `TEST_SOURCES` in [build.sh](../build.sh). When a test uses an extracted declaration, update [generate_sources.py](generate_sources.py) with the source change. A passing harness result and native app evidence cover different surfaces.
