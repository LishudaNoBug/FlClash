# AGENTS.md

Entry point for AI coding agents in this repository. Keep edits surgical and fast.

## Scope & Platforms

- **Target platforms**: **Windows** and **Android** only. Ignore macOS and Linux adaptation unless explicitly requested.
- **Locale**: **Chinese only**. Edit shared UI copy in `lib/l10n/l10n.dart` (one standalone class) or inline Chinese strings where local.
- **On-demand docs**: Do **not** pre-read `.agents/` before starting work. Open a reference file only when the task directly touches its area:
  - [.agents/project.md](.agents/project.md): SDK versions and local packages.
  - [.agents/commands.md](.agents/commands.md): build, codegen, and test commands.
  - [.agents/rules.md](.agents/rules.md): lint, UI, Core safety, lifecycle, and testing invariants.
  - [.agents/architecture.md](.agents/architecture.md): module ownership map (Core, state, DB, UI, plugins).
  - [.agents/surfaces.md](.agents/surfaces.md): `SurfaceLevel`, colors, state marks, and borders.
  - [.agents/setting-changes.md](.agents/setting-changes.md): live update vs. profile re-apply vs. Android VPN restart.

## Highest Priority Rules

- **Communication style**: Keep replies concise and in plain Chinese, speaking to the user as a product manager / non-programmer. Avoid code jargon, class/widget/variable names, file paths, or implementation details unless explicitly requested; describe UI, layout, and trade-offs from a user/product perspective.
- Implement explicitly requested, scoped, low-risk changes directly without unnecessary plans or confirmations; ask only when ambiguity or destructive impact could change the result.
- Keep scope tight; list unrequested fixes/refactors as follow-ups. Never commit scratch files or machine-local identifiers (home paths, usernames, hostnames, personal emails).
- Follow `lint_options.yaml`: single quotes, trailing commas, `child:` last, no `print()`, `const`/`final`, declared return types. Throw `MessageException` for user-facing errors.
- UI uses `prism_ui` without Material/Cupertino imports. Follow [ui-work](.agents/skills/ui-work/SKILL.md) for component conventions.
- Core lifecycle ownership: desktop process convergence lives in `lib/core/desktop/` (`DesktopCoreLifecycle` / `CoreProcessLease`), Android service arbitration in native `ServiceState`. UI/providers only request transitions.
- Start FlClash locally only in safe mode (`--dart-define=SAFE_MODE=true`), and only stop PIDs you started (never kill by process name).
- On Windows, **do not** run `flutter build windows` automatically (run it only when explicitly requested by the user; otherwise provide the `flutter build windows` command in the final response), and never terminate running `FlClash` / `FlClashCore` processes.
- Never manually edit generated files (`lib/**/generated/**`). Use `flutter test`, never `dart test`, for root package tests.
- Commits follow Conventional Commits without agent `Co-authored-by` trailers. Keep comments minimal and high-signal (why, not what).

## Fast Development Rules

- Search task-relevant directories with `rg` and read the matching line ranges. `.rgignore` filters generated code, `core/Clash.Meta/`, build outputs, and unused platforms from default searches. Use a direct file path when inspecting an excluded file.
- Prefer hand-written Riverpod `NotifierProvider`/`Provider` and plain Dart classes for new UI/ephemeral state instead of `@riverpod`/`@freezed` to avoid running `build_runner`.
- Keep new UI/feature modules small (<500 lines) instead of growing monolith files.
- **Verification (Keep It Fast — Do Not Over-Test)**:
  - Skip `flutter pub get` unless `pubspec.yaml` changed.
  - **Documentation or search filters only**: check the diff, affected links, and search results as applicable.
  - **Dart copy / minor UI styling tweaks**: run `dart format` and `flutter analyze --no-fatal-infos` on the touched Dart files. Skip `flutter test`.
  - **Logic / state / interaction changes**: batch `dart format <touched files>` + `flutter analyze --no-fatal-infos <touched files>` + **one single** `flutter test` call with **only the 1–3 directly relevant test files** (use `--name` to narrow large files).
  - **Never run broad regression sweeps by default**: skip `test/lint/`, `test/models/config_test.dart`, `test/widgets/uncovered_views_test.dart`, `test/providers/state_derived_test.dart`, and other peripheral suites unless directly editing their target or explicitly asked by the user. Never split checks into multiple sequential `flutter test` cold starts.
  - Analyze only `<touched files>` (avoid full `lib/` analyze unless changing widely-used public model/provider signatures).
  - For Dart/UI-only test loops, `hooks.user_defines.setup.build_assets: false` in `pubspec.yaml` skips Go/Helper build hooks (restore `true` before building binaries).

## Repo Skills

Load a skill from `.agents/skills/` only when the task matches: `ui-work`, `core-platform`, `localization`.
