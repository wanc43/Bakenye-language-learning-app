# Android build

The web app is being wrapped with Capacitor 9. The Android project is generated during CI rather than committed, so the repository stays focused on the web source and the build is reproducible from the configuration.

## Build in GitHub Actions

The `Android debug APK` workflow builds the web app, generates the Android project, syncs the bundled assets, runs Gradle, and uploads a debug APK artifact named `bakenye-android-debug-apk`.

The artifact is for testing only. It is not a Play Store release and is not signed with a release key. The workflow is still being validated; do not treat an APK as available until a successful run publishes the artifact.

## Build locally on Windows

Install:
- Node.js 24
- Android Studio 2026.1.4 or newer
- Android SDK platform 37.0 and build tools 36.0.0
- The JDK supplied by the installed Android Studio (Capacitor 9 Android uses Java 21)

Then run in PowerShell from the repository root:

```powershell
npm ci
npm run build
npx cap add android
npx cap sync android
npx cap open android
```

After the first `cap add android`, use `npx cap sync android` for future updates. To build a local debug APK from PowerShell:

```powershell
cd android
.\gradlew.bat assembleDebug
```

The APK is written to `android/app/build/outputs/apk/debug/app-debug.apk`.

## Supabase configuration

For an APK built by GitHub Actions to connect to the Supabase project, add these repository Actions secrets:
- `VITE_SUPABASE_URL`
- `VITE_SUPABASE_ANON_KEY`

The anon key is intended for client use, but keep the repository configuration tidy and never add the Supabase service-role key to a frontend build. Without these two secrets, the APK can still build but Supabase-backed features will not connect.

## Current limitations

- CI currently produces a debug APK only.
- A Play Store AAB, release signing, app icon/splash branding, device testing, and offline data synchronization are still pending.
- The native app bundles the web assets. The browser service worker is deliberately disabled inside the native WebView; remote Supabase content still needs a network connection unless separately cached by app features.
