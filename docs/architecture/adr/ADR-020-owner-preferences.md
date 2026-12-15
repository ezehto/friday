# ADR-020 Owner preferences storage

- Status: Proposed (new in the architecture set, 2026-12-02; not decided)
- Origin: Fills a gap: the owner's request asks where preferences belong; the design has process settings and per-module settings but no general preference store. Listed as P9.
- Design id: none (new, ADR-20)

## Decision

Owner preferences that change Friday's behaviour or presentation (for example reduced motion, which the preview keeps only in page state today) are stored as the settings model of the always-on `core` module in `module_settings`, served in `GET /api/state`, changed only through a CSRF-protected browser route with an audit row. Stable facts about the owner (goals, working style) stay in vault notes and are read through knowledge tools as data.

## Context

Section 5 of the owner's request lists preferences. The design stores module settings in `module_settings` (Pydantic `settings_model`), names a reduced-motion setting without a store, and keeps knowledge in the vault (principle PR4).

## Options

- Browser local storage only
- A new `preferences` table
- The `core` module's row in `module_settings`
- A vault note read into the prompt

## Recommended approach

The `core` module's row in `module_settings`, plus vault notes for facts.

## Reasoning

Reuses the existing settings mechanism and its audit; survives a browser change; no new table; preferences never enter the prompt as instructions, and no preference can loosen approval (D9).

## Trade-offs

Preferences are a backend round trip; a per-browser preference would need a separate rule.

## When to revisit

More than one person or device needs different preferences (a non-goal today).

## Note

This ADR can be deferred to L8 without harm: nothing before L8 stores a preference. Trigger for deciding it: the first preference that must survive a browser change. The owner decides.

Dated note (2026-12-16): the role picker accepted in P30 (layer L22) stores its mapping through this ADR's `core` settings row, so the picker needs P9. This ADR stays Proposed; the owner has not decided P9. The retry on local does not need it.
