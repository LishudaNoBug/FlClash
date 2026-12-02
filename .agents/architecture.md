# Architecture Map

Concise ownership map for FlClash (Windows + Android). Read source files directly for details.

## Core & Platform (`core/`, `lib/core/`, `services/helper/`, `android/`)

- **Go Core wrapper** (`core/`): wraps `core/Clash.Meta` (`mihomo`).
  - `core/method.go` & `core/protocol.go`: method registry and shared JSON RPC envelope (`CoreMethodCall`/`CoreMethodResponse`).
  - `core/message.go`: 3-tier batched event delivery (`state`, `priority`, `bulk`).
  - `core/server.go`: Windows named-pipe IPC server; `core/lib.go` + `core/mobile/`: Android gomobile bridge.
  - `core/delay.go`, `core/probe.go`, `core/outbound_ip.go`, `core/google_purity.go`, `core/preview.go`: proxy delay, probes, outbound IP, purity, and preview logic.
- **Dart Core layer** (`lib/core/`):
  - Facade & contract: `controller.dart`, `interface.dart`, `method.dart`.
  - Windows desktop: `service.dart`, `desktop/lifecycle.dart` (`DesktopCoreLifecycle`, `CoreProcessLease`), `desktop/launcher.dart`, `desktop/helper_client.dart`, `desktop/transport.dart`, `desktop/rpc_client.dart`.
  - Android: `lib/core/lib.dart`, `lib/plugins/service.dart`, native `android/service/` (`ServiceState`, `ServiceController`, `VpnService`, `ProxyService`).
- **Windows Helper** (`services/helper/`): Rust Windows service managing privileged Core start/stop & SHA256 verification.

## State, Actions & Persistence (`lib/providers/`, `lib/models/`, `lib/database/`)

- **Models** (`lib/models/`): Freezed/JSON models (`clash_config.dart`, `config.dart`, `core.dart`, `profile.dart`, `state.dart`, `ip_quality.dart`) -> generated in `lib/models/generated/`.
- **State & Actions** (`lib/providers/`): Riverpod providers (`app.dart`, `config.dart`, `core.dart`, `state/`, `actions/`) -> generated in `lib/providers/generated/`. Prefer hand-written providers for new UI state.
- **Database** (`lib/database/`): Drift SQLite (`database.dart`, `converter.dart`, DAOs like `proxy_purities.dart`, `traffic_stats.dart`) -> generated in `lib/database/generated/`.
- **Managers** (`lib/manager/`): Lifecycle & event observers (`core_manager.dart`, `vpn_manager.dart`, `window_manager.dart`, `tray_manager.dart`, `connectivity_manager.dart`).

## UI Layer (`plugins/prism_ui/`, `lib/ui/`, `lib/widgets/`, `lib/views/`, `lib/features/`, `lib/pages/`)

- `plugins/prism_ui/`: reusable app-agnostic UI primitives (`shape.dart`, `surface.dart`, `color.dart`, `typography.dart`, `prism_list.dart`, `snap_sheet.dart`, `side_sheet.dart`, `form_sheet.dart`, `popup.dart`, `press_surface.dart`).
- `lib/ui/`: app-specific visual assets without app state (`icons/app_glyphs.dart`, nested sheets, illustrations).
- `lib/widgets/`: shared app widgets (`config_item.dart`, cards, dialogs, status controls).
- `lib/views/` & `lib/features/` & `lib/pages/`: screens (`dashboard/`, `proxies/`, `profiles/`, `config/`, `ip_quality/`, `editor/`).
- **Transitions & Arrival**: use `NullStatusSwitcher` / `ArrivalHold` for async page load, `RouteMotionHoldMixin` for live feeds, `ArrivalCacheExtentMixin` for lists, `KeyboardInsetHold` + `MediaQuery.viewInsetsOf` / `paddingOf` for keyboard insets.

## Local Plugins (`plugins/`)

- `plugins/rust_api/`: Flutter Rust Bridge crate (`window/`, `tray/`, `ipc/`, `wifi/`, `editor/`, `launch/`).
- `plugins/code_forge/`: YAML/code editor backed by `rust_api` rope.
- `plugins/dynamic_color/`: system accent color seeds.
- `plugins/setup/`: Dart build hooks compiling Go Core + Rust Helper into `libclash/`.

## Copy (`lib/l10n/`)

- Single Chinese-only `AppLocalizations` class in `lib/l10n/l10n.dart` (no ARB / `gen-l10n`).
- Access via `context.appLocalizations` (widgets) or `currentAppLocalizations` (non-widget code).
