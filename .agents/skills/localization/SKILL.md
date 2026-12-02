---
name: localization
description: Use when editing FlClash's Simplified Chinese UI copy or finding hardcoded user-facing strings.
---

# Chinese-Only Copy (`lib/l10n/l10n.dart`)

This repository is **Chinese-only** (no English, no ARB files, no `flutter gen-l10n`).

## Workflow

1. Edit or add Chinese getters/methods directly in `lib/l10n/l10n.dart` (on `class AppLocalizations`).
2. Access strings via `context.appLocalizations.key` in widgets, or `currentAppLocalizations.key` outside widgets.
3. Follow the [verification rules in AGENTS.md](../../../AGENTS.md#fast-development-rules) for Dart copy changes.
