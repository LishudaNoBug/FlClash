# Project Context

FlClash is a Flutter proxy client based on ClashMeta (`mihomo`), maintained in this fork for **Windows** and **Android** with a **Simplified Chinese** interface.

## Versions

- **Flutter**: 3.50.x (`pubspec.yaml` requires `>=3.50.0` for `ScrollCacheExtent`).
- **Dart SDK constraint**: `>=3.10.0 <4.0.0` (keep lower bound at 3.10 to avoid formatting/syntax churn).

## Local Packages & Submodules

- `core/Clash.Meta/` (submodule): forked `mihomo` Go core.
- `plugins/prism_ui/` (submodule): custom UI component library (no Material/Cupertino design package imports in `lib/`).
- `plugins/rust_api/`: Rust native library via `flutter_rust_bridge` (desktop window, tray, IPC server, Wi-Fi SSID, editor rope, launch-at-startup).
- `plugins/code_forge/`: trimmed in-repo code editor backed by `rust_api`'s `editor/` module.
- `plugins/dynamic_color/`: system accent color / dynamic color seeds.
- `plugins/setup/`: build hook harness (`setup_hooks`) that compiles `FlClashCore` (Go) and `FlClashHelperService` (Rust) into `libclash/`.

## Windows / Android Build Dependencies

- **Windows**: Go, Rust (`cargo`/`rustc`), Visual Studio C++ toolchain (MSVC), GCC / Inno Setup (for installer packaging).
- **Android**: JDK 17, Go (for `gomobile bind` AAR in `:core`), Android NDK, Rust targets + `LIBCLANG_PATH` (for `rquickjs` bindgen in `plugins/rust_api/hook/build.dart`).
