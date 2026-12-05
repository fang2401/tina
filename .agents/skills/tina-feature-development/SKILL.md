---
name: tina-feature-development
description: Implement or change a Tina feature, preference, shortcut, menu entry, or settings surface. Use for feature implementation that needs Tina-specific availability, lifecycle, preference, or localization guidance.
---

# Develop a Tina feature

1. Locate the owning service, UI entry points, and existing suite with the [engineering map](../../../docs/DEVELOPMENT.md#code-map). For a substantial feature, first follow the issue and scope requirements in [Contributing](../../../CONTRIBUTING.md#scope-and-implementation).
2. Trace availability, permission, and the feature toggle from each entry point to the service. For new features, trace both installation and teardown through `FeatureRuntime`. Use an existing feature with similar permission and lifetime needs as the reference. For AI Agents providers or account checks, use [tina-agent-provider](../tina-agent-provider/SKILL.md).
3. Apply the [feature contracts](../../../docs/DEVELOPMENT.md#feature-contracts) to any persisted state and new text. Cover the enabled path and the applicable guard. If the feature registers a shortcut, observer, timer, or process, check that disabling or uninstalling it removes that work and re-enabling restores it. Check the affected launcher or view for unavailable features and the protected action when permission is denied. For new portable or excluded preferences, cover backup behavior.
4. Wire regressions into the [test harness](../../../Tests/AGENTS.md). Run the checks for the touched surfaces and hand off observed results using the [verification skill](../tina-verify-change/SKILL.md).

For an external feature proposal, start with [tina-feature-research](../tina-feature-research/SKILL.md).
