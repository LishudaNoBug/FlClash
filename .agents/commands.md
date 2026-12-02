# Commands

Focused commands for **Windows** and **Android** development.

## Fast Verification

Use the [verification rules in AGENTS.md](../AGENTS.md#fast-development-rules) to choose checks. For a Dart behavior change, a typical PowerShell run is:

```powershell
# Targeted format + analyze + 1-3 directly relevant tests in ONE pass (PowerShell 5.1)
dart format lib/path/to/changed.dart test/path/to/changed_test.dart; if ($LASTEXITCODE -eq 0) { flutter analyze --no-fatal-infos lib/path/to/changed.dart test/path/to/changed_test.dart }; if ($LASTEXITCODE -eq 0) { flutter test test/path/to/changed_test.dart }
```

- Only if the user explicitly asks for broad regression testing, use bundled runner: `dart tool/test.dart test/widgets test/views` (use `dart`, not `dart run`, to avoid triggering build hooks before the script starts).

## Native Build Hooks (`pubspec.yaml`)

`flutter test` and `flutter build` trigger native build hooks (`plugins/setup` and `plugins/rust_api`). Cache/logs live in `.dart_tool/setup_build_cache/hook.log`.

```yaml
hooks:
  user_defines:
    setup:
      build_assets: true   # false skips Go core + Rust helper hook (fast Dart/UI tests)
    rust_api:
      build_assets: true   # false skips Rust library hook (needed only for editor/IPC tests & builds)
```

Force Core/Helper hook rebuild: remove `.dart_tool/setup_build_cache/`.

## Code Generation

```powershell
# After editing @freezed / @riverpod / drift files
dart run build_runner build

# After editing plugins/rust_api/rust/src/api/**
cd plugins/rust_api; flutter_rust_bridge_codegen generate
```

## Native Component Checks

```powershell
# Go wrapper (no CGO required)
cd core
$env:CGO_ENABLED="0"; go test .; go vet . ./cmd/...
$env:GOOS="android"; $env:GOARCH="arm64"; $env:CGO_ENABLED="0"; go vet -tags=with_gvisor . ./mobile ./tun ./platform

# Windows Rust Helper
cargo test --manifest-path services/helper/Cargo.toml --features windows-service

# Android Kotlin compile (JDK 17)
cd android
.\gradlew :core:compileDebugKotlin -Ptarget-platform=android-arm64
.\gradlew :service:compileDebugKotlin :app:compileDebugKotlin
```

## Running Locally (Safe Mode Only)

```powershell
flutter run --dart-define-from-file=env.json --dart-define=SAFE_MODE=true
```

Build release binaries on Windows (only when explicitly requested by the user; otherwise provide the command): `flutter build windows`.
