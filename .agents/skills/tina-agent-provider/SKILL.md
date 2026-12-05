---
name: tina-agent-provider
description: Develop or debug Tina's AI Agents integrations, including provider discovery, local session parsing, token or cost totals, account limits, and provider lifecycle. Applies to Tina's product code for monitoring agents.
---

# Develop an AI Agents provider

1. Find the layer that owns the change. Start with the [AI Agents code map](../../../docs/DEVELOPMENT.md#ai-agents-code-map) for discovery, parsing, limits, or presentation. For an existing provider, follow its path from input to the snapshot the island renders.
2. Reproduce the change with a small synthetic log, temporary database, or controlled CLI fixture. Assert the expected counts, limits, or lifecycle state through the affected path. Pair it with the relevant control, such as a repeated event that must count once, a different account whose limits must stay separate, or a disabled provider whose reader must stay idle.
3. Follow the [privacy policy](../../../docs/PRIVACY.md#optional-notch-features) for retained data and the [network policy](../../../docs/PRIVACY.md#network-connections) for account checks. Use synthetic data in shared evidence. Run fixture-based checks first. Verify with a live account only when the task calls for it and the user has authorized access.
4. Run `./build.sh --test-suite=agents` and use the [verification skill](../tina-verify-change/SKILL.md) to choose additional checks for settings, localization, or native UI. Report fixture and live observations separately.
