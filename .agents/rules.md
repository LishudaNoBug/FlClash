# Rules

Essential coding, UI, Core, lifecycle, and testing invariants.

## Dart & Flutter Style

- Enforced via `lint_options.yaml`: `prefer_single_quotes`, `require_trailing_commas`, `sort_child_properties_last`, `avoid_print`, `prefer_const_constructors`, `prefer_const_declarations`, `prefer_final_locals`, `prefer_final_in_for_each`, `always_declare_return_types`, `only_throw_errors`.
- Throw `MessageException` (`lib/common/exception.dart`) for user-facing error messages; never throw bare `String`.
- Do not import `package:flutter/material.dart` or `cupertino.dart` in `lib/`; use `package:flutter/widgets.dart` + `prism_ui`.
- Comments: write only non-obvious constraints or external couplings; never restate code, narrate diffs, or leave commented-out code.

## UI Invariants

- **Corners**: Always use superellipses from `prism_ui/lib/shape.dart` (`AppCorner`, `AppRadius`, `AppShape`, `RoundedSuperellipseBorder`, `ClipRSuperellipse`, `ShapeDecoration`, `canvas.drawRSuperellipse`). Never use `RoundedRectangleBorder`, `ClipRRect`, `StadiumBorder`, `BoxDecoration(borderRadius:)`, or `drawRRect`.
- **Typography**: Use `AppTextStyle.<role>.of(context)` (`prism_ui/lib/typography.dart`), with `emphasized: true` for bold/semibold. Avoid bare `fontSize:` / `fontWeight:` or `textTheme` (except code editor font size).
- **Icons**: Use `AppGlyphs` + `GlyphIcon` / `AnimatedGlyph` (no Material icon fonts). Give icon-only `IconButton`s a `tooltip`.
- **Text fields**: Never set `enableSuggestions: false` or `TextInputType.visiblePassword` outside `SecretTextFormField` / `FormRowSecretTextField` (breaks Android clipboard/IME). Use `autocorrect: false` alone for URLs/keys/rules.
- **Lazy lists & performance**: Use `PrismListView` / `SliverPrismList` (`prism_ui/lib/prism_list.dart`) for unbounded data. Wrap long-running spinners/live cards in `RepaintBoundary`. Keep synchronous UI work under 8 ms; move heavy data processing (thousands of rules/proxies) to `compute` / `Isolate.run`.
- **Disposal**: Release every controller/notifier/focus node created by a class in `dispose()`, and never `await` inside `dispose()`.

## Core & Protocol Safety

- Avoid patching `core/Clash.Meta` submodule unless no FlClash-side solution exists.
- Keep `CoreMethodCall` / `CoreMethodResponse` JSON envelopes identical across Dart (`lib/core/`), Go (`core/protocol.go`), Android gomobile, and desktop IPC; never double-encode payloads. Spilled responses (`file` set) must go through `resolveSpilledResponse`.
- `core/message.go`: keep the 3 event queues separate (state = no eviction; priority/bulk = evict oldest under backpressure; DNS enters bulk via `enqueueState`).
- Go handlers in `core/method.go` run on their own goroutines with panic recovery; background goroutines must use `safeGo`, never bare `go`. Never report desktop send errors via `logError` (feedback loop); use `logDeliveryError`.
- Android gomobile callbacks (`TunHandler`, `ResultHandler`) must return `error` and check `callbacks` under `th.mu`. Keep `core/` free of cgo (`//go:build android` vs `!android`).
- `tunnel.AllProxies()` returns a shared cached map — never mutate it. Selection writes take `selectMu` (lock order: `configMu` -> `selectMu`).
- Delay test timeouts return `-1` (`delayTimedOutValue`); transport/core failures throw instead of writing `-1`. Progress lives in `pendingDelayTestsProvider`, never as a `0` sentinel in `DelayDataSource`.

## Lifecycle Rules (Windows + Android)

- **Windows Desktop**: `DesktopCoreLifecycle` (`lib/core/desktop/lifecycle.dart`) owns `FlClashCore` via `CoreProcessLease`. Never spawn/kill `FlClashCore` directly from UI/providers. Shutdown stays centralized in `SystemAction` / `SystemExitCoordinator`.
- **Windows Helper**: `/stop` returning 200 means Core is terminated; `coreStopFailed` must stay out of pre-spawn fallback in `launcher.dart`.
- **Android**: Start/stop MethodChannel calls are optimistic; native `ServiceState` arbitrates latest-wins intent, `ServiceController` owns runtime binding, and `RunState` is derived in `ServiceStateMachine.publish`. Every `BroadcastReceiver.goAsync()` finishes `PendingResult` once. `BootGuard` (`lib/common/boot_guard.dart`) is Android-only.
- **Tray / Safe Mode**: `Tray.hide()` is idempotent and `AppTray.shutdown()` latches so shutdown cannot leave Windows ghost icons. Safe mode checks `safeModeProvider` / `safeModeBuild` at owners without mutating saved settings.
- **Wi-Fi SSID**: Opt-in only while `excludeSSIDs` is non-empty; never block the platform thread.

## Testing Rules

- Register mocktail fallback values for Freezed types used with `any()`.
- Prefer `coreHandlerProvider.overrideWithValue(CoreController.scoped(fake))` over `CoreController.test(fake)`.
- Shared-isolate safety (`tool/test.dart`): keep `main()` free of singleton setup; rebind `appPath` (`useAppPaths`) and `preferences` (`mockPreferences`) in `setUp`/`setUpAll`.
- Go tests touching `sendMessage` must call `settleMessageBatcher` and install connections with `swapConn`.
