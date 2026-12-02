---
name: core-platform
description: Use when changing FlClash Core integration, lifecycle/process ownership, Go event delivery, Android services, desktop IPC, platform managers, build hooks, system proxy, tray, VPN/TUN, or the Windows Helper.
---

# Core And Platform (Windows + Android)

Consult the [protocol safety rules](../../rules.md#core--protocol-safety), [lifecycle rules](../../rules.md#lifecycle-rules-windows--android), or [settings guide](../../setting-changes.md) for the area you touch.

## Authoritative Owners

- **Shared protocol/facade**: `lib/core/controller.dart`, `lib/core/interface.dart`, `lib/core/method.dart`, `core/method.go`, `core/protocol.go`.
- **Windows desktop Core**: `lib/core/service.dart`, `lib/core/desktop/lifecycle.dart` (`DesktopCoreLifecycle`, `CoreProcessLease`), `launcher.dart`, `transport.dart`, `rpc_client.dart`.
- **Windows Helper**: `lib/core/desktop/helper_client.dart` and `services/helper/` (Rust Windows service).
- **Android Core & Service**: `lib/core/lib.dart`, `lib/plugins/service.dart`, `android/service/` (`ServiceState` for latest-wins intent, `ServiceController` for runtime/binding, `VpnService` / `ProxyService`).
- **Orchestration & exit**: `lib/providers/actions/core.dart`, `system.dart`, `SystemExitCoordinator`, `lib/manager/`.

## Critical Pitfalls

- Always-on VPN (`VPN_START_REQUESTED`) and revoke (`VPN_REVOKED`) route through `ServiceState`; service creation/destruction is never user intent.

## Focused Verification

- Follow [AGENTS.md](../../../AGENTS.md#fast-development-rules) when selecting Dart checks. For native changes, use the check for the affected component in the [command reference](../../commands.md#native-component-checks).
