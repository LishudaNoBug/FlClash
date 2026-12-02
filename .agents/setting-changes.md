# Setting Changes

Each setting follows one (or more) of three paths based on who reads it:

| Path | Reader | Watched Provider | Owner & Effect |
| --- | --- | --- | --- |
| **Update** | Core (live setter in Go) | `updateParamsProvider` | `CoreManager` -> `SetupAction.updateConfigDebounce` -> patches running Core without reload |
| **Apply** | Core (config parse only) | `setupPatchProvider` | `CoreManager` -> `applyProfileDebounce` -> rebuilds YAML and reloads Core |
| **Restart** | Android `VpnService` / `ProxyService` at start | `vpnOptionsProvider` vs `runningVpnOptionsProvider` | `VpnManager` prompts user -> `SetupAction.restartVpn` |

Flutter-only settings take no path.

## Adding a Setting

1. **Live Update** (preferred when Go has a setter):
   - Add to Dart `UpdateParams` / `PatchClashConfig.toUpdateParams`, Go `UpdateParams` (`core/protocol.go`) + `updateConfig` (`core/config.go`).
   - Reset the field in `PatchClashConfig.setupOnly` (prevents triggering a redundant full profile reload; checked by `test/models/config_test.dart`).
   - Still emit it in `_makeRealProfileTask` (`lib/common/task.dart`) so full applies match.
2. **Profile Apply**:
   - Any `PatchClashConfig` field not reset by `setupOnly` (plus `NetworkProps.appendSystemDns` and desktop `bypassPrivateRoute`) flows through `setupPatchProvider`.
   - Values read from other settings objects in `_makeRealProfileTask` must be added to `setupPatchProvider`.
   - Profile content (rules/groups/scripts) is not watched; callers invoke `autoApplyProfile` / `applyProfileDebounce` / `fullSetup` explicitly.
3. **Android VPN Restart**:
   - Add to Dart & Kotlin `VpnOptions`, `vpnOptionsProvider`, and `VpnOptions.effective` (mirroring what `ServiceController.start` / `VpnService.handleStart` actually reads).
   - Examples taking multiple paths: `mixedPort` (Update + Android systemProxy Restart), `bypassPrivateRoute` (Windows Apply + Android Restart), `tun` switch/stack (Windows Update + Android Restart).
