# App theme requirements

Bakenye has one app-wide theme system shared by Android and Windows.

## Required behavior

- Every release must include both Light and Dark themes.
- The theme switch lives in the global app bar and is available regardless of the active section.
- The selected theme is persisted with `SharedPreferences` and restored on launch.
- Theme selection is device-local; it must not depend on a Supabase session.
- `MaterialApp.theme`, `darkTheme` and `themeMode` are the single source of truth.

## UI implementation rule

New and updated screens must use `Theme.of(context).colorScheme` and the app's component themes for surfaces, text, borders, icons and controls. Do not introduce fixed light-only values such as `Colors.white`, `Color(0xFFF...)` or hard-coded navy text on content surfaces. Brand colors may be used for decorative accents when contrast remains accessible in both modes.

Any new page or component must be checked in both modes before a release. Theme preference behavior is covered by `test/theme_preference_test.dart`.
