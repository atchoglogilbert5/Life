# Ops 0.1.4

Personal operations; active builds target Android only. Repository and existing installation identities remain Life for compatibility. Shifts, AR and AP now have editable local records; AP covers payments and legal/compliance matters. Records are stored on the current device/browser only; do not enter sensitive data on a shared device. Shifts include unpaid breaks, paid hours, gross hourly wage or fixed payment, payment status, date filtering and totals. Records are still local. Profile is a read-only authenticated Supabase view; the live backend must be provisioned separately. Apply supabase/profile.sql, create the user and their profile row externally, and set GitHub Actions repository variables SUPABASE_URL and SUPABASE_ANON_KEY (public anon key only). No service-role key or private profile data belongs in the repository. No automated reminders or cloud synchronization of shift/payment records are configured. AG5 Google Drive is the build delivery destination.

Run `flutter pub get`, `flutter analyze`, `flutter test`. Build with `flutter build apk --release`, `flutter build windows --release`, or `flutter build web --release --base-href /Life/`. Windows installer: run NSIS from the windows folder. Android still uses development signing; upgrades require the same signing certificate.

Web: https://atchoglogilbert5.github.io/Life/
