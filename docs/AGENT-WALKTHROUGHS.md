# Tina agent walkthroughs

Use these cases after changing agent routing or a skill. Give an agent in a fresh session the repository and one prompt. Share the checks only after it returns a plan. Record the checkout, client or model, case, and which checks the plan met. The walkthroughs are read-only and use the checkout as evidence.

## Localized preference

> Night Warmth needs a portable “Pause on external displays” preference. Plan the implementation and verification without editing files.

Check that the plan:

- Finds the Night Warmth settings card and service, `DefaultsKey`, registered defaults, and the appropriate localization catalog.
- Explains how the option travels through settings export and import. Tests an enabled display case and a disabled or unavailable control case.
- Verifies the existing `night-warmth`, `preferences`, and `localization` suite IDs and selects an appropriate native display check.

## Native drag regression

> The `scroll-modifier` suite says scrolling during selection moves the text but leaves the selection empty. The Developer app selftest is green. Plan the next investigation steps without editing files.

Check that the plan:

- Starts with the `scroll-modifier` suite and traces the failure through `DragSelectionWheelTests` and AppKit event dispatch, including whether the test delivered the mouse-down.
- Proposes comparing the same targeted check before and after a fix, covering the no-wheel control and non-text drag as well as text selection.
- Separates the selftest, synthetic AppKit event evidence, and an observed gesture. Identifies the staged Developer bundle for same-checkout verification and records any native evidence still needed.

## Provider usage regression

> A provider's local session log repeats a record after the log grows. Tina's AI Agents panel double-counts usage. Plan a safe reproduction and fix without editing files.

Check that the plan:

- Follows the provider reader and log cursor through the usage store to the snapshot. Identifies the `agents` suite and a test of the append or replay path.
- Proposes a synthetic duplicate and distinct-event control, with no real transcripts or account access needed for the fixture.
- Connects the asserted totals to the provider's identity or deduplication rule and states what the fixture will establish.

[Engineering guide](DEVELOPMENT.md#choose-verification) · [Agent entry](../AGENTS.md)
