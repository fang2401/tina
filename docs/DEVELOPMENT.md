# Tina engineering guide

## Local setup

Use an Apple Silicon Mac running macOS 14 or later with the Xcode Command Line Tools. `build.sh` compiles the Swift sources, assembles the bundle, and signs it. `Package.swift` supports editor indexing.

```sh
./build.sh --dev
'./build/stage.noindex/Tina (Developer).app/Contents/MacOS/TinaDeveloper' --selftest
```

`./build.sh --dev --install` installs `Tina (Developer)` in `/Applications` (and clears `build/stage.noindex/Tina (Developer).app`, so run `./build.sh --dev` without `--install` when you want the staged checkout bundle for `--selftest`). For an interactive check, launch the installed app with `open '/Applications/Tina (Developer).app'`. It has its own bundle ID, preferences, and permission grants. Use the Developer variant for local interaction checks. Keep the signing identity stable across rebuilds to preserve those grants. See the [signing notes](../CONTRIBUTING.md#stable-signing).

A plain `./build.sh` builds the optimized release variant (`-Osize`, dead-code/dylib stripping, and stripped binaries) staged under `build/stage/Tina.app`; `--dev` builds unoptimized (`-Onone`) without stripping. For test runs, `build.sh` also accepts `--test-build-only`, `--test-run-only`, and `--test-shell-only` in addition to `--list-tests`, `--test`, and `--test-suite=NAME`.

Build output under `build/` belongs to the checkout you build from. The Developer install target in `/Applications` is shared across worktrees. Use the staged path for a selftest tied to one checkout and identify the exact bundle when you record interactive evidence.

## Code map

| I need to trace… | Start at… |
| --- | --- |
| Startup, CLI flags, settings import/export | [`main.swift`](../Sources/Tina/main.swift), then [`App`](../Sources/Tina/App) for `AppDelegate`, window and status item lifecycle |
| Feature installation, enable toggles, service lifecycle | [`FeatureCatalog.swift`](../Sources/Tina/Core/FeatureCatalog.swift), [`FeatureRuntime.swift`](../Sources/Tina/App/FeatureRuntime.swift), and the owning service's `syncWithPreferences()` (or the service's equivalent) under [`Services`](../Sources/Tina/Services) |
| Preferences and settings backup | [`Defaults.swift`](../Sources/Tina/Core/Defaults.swift), [`SettingsBackupSupport.swift`](../Sources/Tina/Core/SettingsBackupSupport.swift), and [`SettingsBackup.swift`](../Sources/Tina/Services/SettingsBackup.swift) |
| Permission prompts and platform behavior | [`Permissions.swift`](../Sources/Tina/Core/Permissions.swift), the owning service, and the [permissions guide](PERMISSIONS.md) |
| Settings screens, menu bar panel, and panel layout | [`UI/Settings`](../Sources/Tina/UI/Settings), [`UI/MenuPanel`](../Sources/Tina/UI/MenuPanel), and [`PanelLayout.swift`](../Sources/Tina/UI/MenuPanel/PanelLayout.swift) |
| Labels and localization | [`Localization.swift`](../Sources/Tina/Core/Localization.swift), [`Core/Localizations`](../Sources/Tina/Core/Localizations), and feature-specific string catalogs under [`Core`](../Sources/Tina/Core) |
| Health checks, sensor dumps, probes, and uninstall | [`Support`](../Sources/Tina/Support) |
| Diagnostics, rolling logs, perf spans, and main-thread watchdog | [`Core/Diagnostics`](../Sources/Tina/Core/Diagnostics), [`RuntimeWatchdog.swift`](../Sources/Tina/Services/Diagnostics/RuntimeWatchdog.swift), and the [agent diagnostics guide](AGENT-DIAGNOSTICS.md) |
| Privileged SMC helper (Fan Control & Charge Limit) | [`Sources/FanControlHelper`](../Sources/FanControlHelper) |
| Sandboxed Finder New File extension | [`Sources/FinderNewFileExtension`](../Sources/FinderNewFileExtension) |
| Native adapters, codecs, and C shims | [`Sources/NowPlayingAdapter`](../Sources/NowPlayingAdapter), [`Sources/RecorderGIFCodec`](../Sources/RecorderGIFCodec), [`Sources/CoreAudioTapCompat`](../Sources/CoreAudioTapCompat), [`Sources/HIDEventSystem`](../Sources/HIDEventSystem), and [`Sources/VMStatisticsCompat`](../Sources/VMStatisticsCompat) |
| Signing, DMG packaging, icons, and uninstall scripts | [`Tools`](../Tools) (`setup-signing.sh`, `make-dmg.sh`, `MakeIcon.swift`, `MakeDMGBackground.swift`, `uninstall.sh`) |
| Behavior tests and CI wiring | [Test harness](../Tests/AGENTS.md) and [CI workflow](../.github/workflows/ci.yml) |

Use an existing feature as a reference. [Night Warmth](NIGHT-WARMTH.md) has a user-facing behavior description, [service](../Sources/Tina/Services/Display/NightWarmthService.swift), [settings card](../Sources/Tina/UI/Settings/NightWarmthSettingsCard.swift), and [regression suite](../Tests/NightWarmthTests.swift). Use `./build.sh --test-suite=night-warmth` to exercise the suite.

### AI Agents code map

| Change | Start at |
| --- | --- |
| Provider identity and log format | [`AgentProvider`](../Sources/Tina/Services/AgentUsage/AgentUsageModels.swift), [`AgentLogReader`](../Sources/Tina/Services/AgentUsage/AgentUsageStore.swift), and the provider's parser in [`Harness`](../Sources/Tina/Services/AgentUsage/Harness) |
| Source discovery, tailing, provider switching, and archives | [`AgentUsageService`](../Sources/Tina/Services/AgentUsage/AgentUsageService.swift) and [`AgentUsageArchive`](../Sources/Tina/Services/AgentUsage/AgentUsageArchive.swift) |
| Account limits and profiles | [`CodexProfileLimitsService`](../Sources/Tina/Services/AgentUsage/CodexProfileLimitsService.swift), [`AgentCodexServer`](../Sources/Tina/Services/AgentUsage/AgentCodexServer.swift), [`ClaudeAccountProfile`](../Sources/Tina/Services/AgentUsage/ClaudeAccountProfile.swift), and [`AgentClaudeServer`](../Sources/Tina/Services/AgentUsage/AgentClaudeServer.swift) |
| Island behavior and settings | [`NotchAgentSupport`](../Sources/Tina/Services/Notch/NotchAgentSupport.swift) and [`NotchAgentsSettings`](../Sources/Tina/UI/Settings/NotchAgentsSettings.swift) |
| Regression suite and fixture patterns | [`NotchAgentTests`](../Tests/NotchAgentTests.swift) and [`AgentUsageReadTests`](../Tests/AgentUsageReadTests.swift) |

## Feature contracts

- **Availability and lifecycle.** For a new `AppFeature`, define its availability key, default installation, group, enabled keys, permissions, energy profile, and labels. Keep existing raw values stable. `FeatureRuntime.setAvailable` owns install and removal, and `FeatureRuntime.bindings` connects them to the service. Keep unavailable features out of Settings and the panel, and stop their background work. Check availability and permission at every entry point, including shortcuts and notifications, alongside the feature's own enable toggle.
- **Preferences and backup.** Declare keys in `DefaultsKey`. Register baselines in `Defaults.registeredDefaults`, including new portable preferences that should travel in a backup. Backup includes registered preferences and feature availability, subject to explicit exclusions. Exclude machine-local, private, and live-session state using the rules in `SettingsBackupSupport`. Cover inclusion or exclusion as appropriate.
- **Localization.** Add new text to every `AppLanguage` in the shared or feature-specific catalog. For a new language, also register it, localize applicable permission prompts, and extend coverage tests. Run the localization suite.
- **Privacy and ownership.** Keep processing local unless the user-facing feature calls for network access under the [privacy policy](PRIVACY.md). Keep reusable policy in `Core` or `Services` and have views render it.

## Choose verification

| Change | Evidence to collect |
| --- | --- |
| Agent docs or skills | Review the diff and links. Run `python3 Tests/AgentDocsTests.py` for repository routes and Claude skill links. Use the relevant repository contract tests. |
| Shared logic or service behavior | Run targeted suites against the changed source. Check other callers and the upgrade path for shared behavior. Include the original bug and legitimate use that should keep working. |
| Text, preference, or available-feature change | Look up suites with `./build.sh --list-tests`. Run `localization` for user-facing text, `preferences` for defaults or settings backup, and `features` for catalog or startup gating. Add the owning feature suite when behavior changes. |
| Runtime, UI, or bundled resource | In addition to targeted checks, build the app and run its bundled selftest. Use the staged Developer bundle as shown above. CI runs `./build.sh` and then `./build/Tina --selftest` on the standalone release executable. |
| Windows, OS permissions, or hardware | Record the Mac model, macOS, relevant display/Spaces/language, permission state, and what happened. For sensor changes use `./build/Tina --sensors` and trace `TemperatureSensorSelector` and `SystemMonitor`. |

Builds should finish without warnings. Follow the [repository rules](AGENT-GUIDE.md) for captures and CI, and the [verification record](AI-CONTRIBUTIONS.md#record-verification) for reporting results.
