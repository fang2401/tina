# Tina

Tina is a native macOS menu bar app. Work from the repository root.

- Discover and run behavior tests with `./build.sh --list-tests` and `./build.sh --test-suite=NAME`. The harness compiles a subset of the app. Build app and UI changes with `./build.sh --dev` and run the staged app's `--selftest`. See [engineering and verification](docs/DEVELOPMENT.md).
- Trace feature availability, permission and enable state through every entry point and service teardown. Decide whether each new preference belongs in settings backups. See [feature contracts](docs/DEVELOPMENT.md#feature-contracts).
- For contribution scope, PR target and releases, see [Contributing](CONTRIBUTING.md). For native evidence, see [verification and screenshots](docs/AGENT-GUIDE.md).
- To locate unknown bugs or performance regressions from local rolling logs, Unified Logging, crash reports, or watchdog hitches—and file structured bug reports—see [diagnostics and bug triage](docs/AGENT-DIAGNOSTICS.md).
