---
name: ui-work
description: Use when changing FlClash Flutter UI, widgets, screens, color and surface styling, icons or glyphs, shapes and corner radii, navigation surfaces, async feedback, or user-facing interactions.
---

# UI Work

## Core Conventions

- Use `package:flutter/widgets.dart` + `prism_ui` (never import Material/Cupertino in `lib/`). Reuse nearby patterns and `ConfigToggleItem` (`lib/widgets/config_item.dart`) for settings rows.
- **Surfaces & Colors** (`.agents/surfaces.md`): let `Card`/`SurfaceScope` resolve `SurfaceLevel`; no structural borders; mark selection with `SelectionCheck` / `SelectionBadge`, never container fills.
- **Typography**: `AppTextStyle.<role>.of(context)` (`prism_ui/lib/typography.dart`), `emphasized: true` for bold/semibold; no bare `fontSize`/`fontWeight`.
- **Icons**: Use `AppGlyphs` + `GlyphIcon` / `AnimatedGlyph` without icon fonts (outlined by default, `fill: 1` inside filled buttons). Add `tooltip` to icon-only `IconButton`s.
- **Corners**: Use superellipses from `prism_ui/lib/shape.dart` (`AppCorner`, `AppRadius`, `AppShape`, `RoundedSuperellipseBorder`, `ClipRSuperellipse`, `ShapeDecoration`) and choose named radii.
  - `none` (0), `xs` (4 inset), `sm` (8 chips/small tiles), `md` (16 inputs/menus/buttons), `lg` (20 mid-size/proxy/dashboard cards), `xl` (24 full-bleed rows/group cards), `xxl` (28 sheets), `alert` (34 alerts), `full` (1000 pills/circles).
  - Use `AppCorner.fit(shortestSide)` for dynamic sizes; leave text-field `border` unset (`AppShape.input`).
- **Sheets, Dialogs & Forms**:
  - Multi-value forms use `showFormSheet` + `FormRow` (`FormRowTextField`); single prompts use `AlertDialog`.
  - Never constrain sheet width/height inside content — route controls size (`SheetProps.detents`, `ModalSideSheetRoute`, `FormSheetRoute`).
  - Read `MediaQuery.viewInsetsOf` / `paddingOf`, never `MediaQuery.of`.
- **Lists & Transitions**:
  - Unbounded lists use `PrismListView` / `SliverPrismList` (`prism_ui/lib/prism_list.dart`), never `ListView(children:)`.
  - Async page arrival uses `NullStatusSwitcher` / `ArrivalHold`; live feeds use `RouteMotionHoldMixin`.
  - Keep async UI holds local (never mutate domain state for animation); clean up timers/animations in `finally`.
- **Copy**: Chinese-only. Edit `lib/l10n/l10n.dart` (`context.appLocalizations`) directly; no ARB or `gen-l10n`.

## Verification

- Follow [AGENTS.md](../../../AGENTS.md#fast-development-rules) for verification. When behavior changes need widget coverage, focus on the affected states, taps, or async error paths.
- Avoid `pumpAndSettle` on `EditorView` and keep `dispose()` synchronous.
