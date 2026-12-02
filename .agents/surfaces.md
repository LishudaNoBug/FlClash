# Surfaces & Colors

Structure is drawn with fill lightness steps (`SurfaceLevel`), not structural borders. Color is reserved for state and primary actions.

## Surface Levels (`prism_ui/lib/surface.dart`)

| Level | Light | Dark | Use |
| --- | --- | --- | --- |
| `page` | `surfaceContainer` | `surface` | Scaffold body, sheets |
| `card` | `surfaceBright` | `surfaceContainer` | Cards, grouped row runs, light floats |
| `block` | `surfaceContainer` | `surfaceContainerHigh` | Unselected segments, tiles/wells inside a card |
| `inset` | `surfaceContainerHighest` | `surfaceContainerHighest` | Glyph wells, badges, tracks (floor level) |

- Never pick surface level manually at call sites; shared surfaces (`Card`, etc.) read `context.raisedSurfaceLevel` and wrap children in `SurfaceScope`.
- Dark sheets lift one level automatically via `ElevatedSurfaceTheme`.
- Floating overlays (dialogs, menus, popups, mobile dock, toasts) use `SurfaceLevel.floatingOf` (`card` in light, `block` in dark).
- Keep shadows only on floating overlays and dashboard cards (not scrolling list cards). Paint custom shadows with `drawRSuperellipse`.

## State & Text Colors

- **Selected list row / card**: Keep neutral surface fill; mark selection with `SelectionCheck` (rows) or `SelectionBadge` (cards/tiles). Use `SelectionBadge.preferred` for pinned/preferred proxies in URLTest/Fallback groups.
- **Chosen segment / active chip** (`Card.fillsSelection`): solid `primary` with `onPrimary`.
- **Error row/card**: `errorContainer` / `onErrorContainer` (no border).
- **Status (delay/success/warning)**: tint text/glyph/chip only, never a whole card (`ColorScheme.delayColor`, `success`/`warning`, `successContainer`/`warningContainer`).
- **Destructive alert action**: `ColorScheme.destructive` (menu danger item uses `error`).
- **Text**: titles/values `onSurface`; labels/secondary `onSurfaceVariant`. Never use `outline` for text.
- **Avoid** `primaryContainer`, `secondaryContainer`, `tertiaryContainer` on cards, rows, marks, or nav indicators (exception: editor completion popup highlight).

## Allowed Borders & Dividers

- **Focus ring**: 2 dp `primary` stroke for keyboard/remote focus (`FocusMovedByKey`).
- **Inputs**: `FormRowTextField` in `FormRow` has no outline; standalone fields use default `AppInputBorder` (`AppShape.input`, leave `border` unset).
- **Window chrome**: sidebar inner edge and title bar bottom edge draw a divider (`ColorScheme.chromeSurface`).
- **Dividers**: use `Divider.colorOf` (`onSurface` at 14%) or `prism_ui/lib/list_row_separator.dart` for grouped runs; never `outlineVariant`.
