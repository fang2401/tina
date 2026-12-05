# Tina agent guide

Tina is a native macOS menu bar app. Start with this map, then read the guide or skill for your task. Run commands from the repository root.

## Start with the change you need to make

| Task | Start here |
| --- | --- |
| Find the code that owns a behavior | [Engineering map](docs/DEVELOPMENT.md#code-map) |
| Evaluate an idea from another app | [tina-feature-research](.agents/skills/tina-feature-research/SKILL.md) |
| Add or change a feature, setting, or entry point | [tina-feature-development](.agents/skills/tina-feature-development/SKILL.md) |
| Change a provider, session reader, or account limits in AI Agents | [tina-agent-provider](.agents/skills/tina-agent-provider/SKILL.md) |
| Reproduce a bug, choose checks, or verify a patch | [tina-verify-change](.agents/skills/tina-verify-change/SKILL.md) |
| Add or debug a test | [Test harness](Tests/AGENTS.md) |
| Prepare a PR or capture native UI evidence | [Repository rules](docs/AGENT-GUIDE.md) and [review evidence](docs/AI-CONTRIBUTIONS.md) |

Canonical skills live in `.agents/skills`. In Codex, type `$` followed by the skill name. In Claude Code, use `/` followed by the skill name. Any agent can read the linked `SKILL.md` directly. [Maintaining the entry points](docs/DEVELOPMENT.md#maintain-agent-guidance)

## Run the relevant checks

```sh
./build.sh --list-tests              # compile as needed and list exact suite IDs
./build.sh --test-suite=NAME         # select an affected suite
./build.sh --dev                    # build the isolated Developer variant
'./build/stage.noindex/Tina (Developer).app/Contents/MacOS/TinaDeveloper' --selftest
```

Use `build.sh` to build the app bundle. The custom harness compiles a subset of the app, so app and test results cover different things. [Prerequisites and verification by change type](docs/DEVELOPMENT.md#choose-verification)

## Repository contracts

- Feature availability gates Settings, the panel, and service lifetime. Every entry point also checks applicable permissions. Put reusable decisions in `Core` or `Services`.
- For preferences, strings, or permission changes, follow the [feature contracts](docs/DEVELOPMENT.md#feature-contracts) for backup, localization, and teardown. Follow the [privacy policy](docs/PRIVACY.md).
- Target `dev` for PRs. Version bumps, changelog entries, and release-note translations belong to the maintainer. Preserve the current contribution and native evidence requirements. [Repository rules](docs/AGENT-GUIDE.md) · [Contributing](CONTRIBUTING.md)
