# Life 0.1.0 — Foundation

[Open Life](https://atchoglogilbert5.github.io/Life/)

One Flutter project for Android, Windows x64 and web. The black screens are intentionally empty. Shifts opens first. Select Shifts, AR, AP or Profile using the four icons. Below 720 logical pixels the controls sit along the bottom. Wider windows use the left edge. Riverpod keeps selection across resizes.

## Run locally

Use Flutter 3.50.3 stable. Run `flutter doctor -v`. Windows desktop requires Developer Mode and Visual Studio with Desktop development with C++. Android requires the Android SDK, accepted SDK licenses and a compatible JDK.

```sh
flutter pub get
flutter analyze
flutter test
flutter run -d chrome
flutter run -d windows
flutter devices
flutter run -d DEVICE_ID
```

## Connect Supabase

1. Create a dedicated Supabase project. In its SQL Editor, execute [the migration](supabase/migrations/20261215000000_foundation.sql) once. Alternatively use the Supabase CLI from this directory with `supabase init` if needed, `supabase login`, `supabase link --project-ref PROJECT_REF`, then `supabase db push`. Review the target before applying.
2. Keep anonymous sign-ins disabled. Configure email authentication and confirmation in Authentication settings. Set the site URL to the deployed HTTPS address. No sign-in UI or data operations are included.
3. Copy config.example.json to config.local.json. Enter the project URL and an sb_publishable_ key. Append `--dart-define-from-file=config.local.json` to run and build commands. With both settings empty the shell runs disconnected. For CI, define SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY as repository Actions variables and rerun the workflow.
4. Client settings are visible in compiled apps. Never include a database password, secret or service-role key. RLS limits all four tables to the signed-in owner. To test on a disposable migrated instance, execute [isolation.sql](supabase/tests/isolation.sql) as postgres. The transaction rolls back.

All devices must use the same project. UUIDs and server timestamps support future shared reads. Authentication sessions are handled by the Supabase SDK when configured. Business fields, synchronization clients and conflict resolution are outside this release.

## Build and deploy

```sh
flutter build apk --release
flutter build windows --release
flutter build web --release --base-href /Life/
```

The APK is at build/app/outputs/flutter-apk/app-release.apk. It uses Flutter's development signing configuration for evaluation. Configure a persistent private signing key before distribution. Extract the entire Windows bundle from build/windows/x64/runner/Release and run life.exe alongside its DLLs and data folder. Serve build/web under /Life/ or use / as the base for root hosting.

GitHub Actions builds all targets on main, pull requests and manual runs. Download Life-apk and Life-windows from the run. GitHub Pages uses the Actions source and publishes the web artifact from main. The approved L asset is pending. No replacement artwork has been designed.
