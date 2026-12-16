# Ops 0.1.4

Personal operations; active builds target Android only. Repository and existing installation identities remain Life for compatibility. Shifts, AR and AP now have editable local records; AP covers payments and legal/compliance matters. Records are stored on the current device/browser only; do not enter sensitive data on a shared device. Shifts include unpaid breaks, paid hours, gross hourly wage or fixed payment, payment status, date filtering and totals. Records are still local. Profile is a read-only authenticated Supabase view; the live backend must be provisioned separately. Apply supabase/profile.sql, create the user and their profile row externally, and set GitHub Actions repository variables SUPABASE_URL and SUPABASE_ANON_KEY (public anon key only). No service-role key or private profile data belongs in the repository. No automated reminders or cloud synchronization of shift/payment records are configured. AG5 Google Drive is the build delivery destination.

Run `flutter pub get`, `flutter analyze`, `flutter test`. Build with `flutter build apk --release`, `flutter build windows --release`, or `flutter build web --release --base-href /Life/`. Windows installer: run NSIS from the windows folder. Android still uses development signing; upgrades require the same signing certificate.

Web: https://atchoglogilbert5.github.io/Life/

## Android Gmail setup

Google OAuth requires an Android client in Google Cloud matching the signed APK: package `app.ag5.life`, release SHA-1 `99:AD:D1:6A:B5:80:76:4A:65:A6:09:77:08:53:8D:E5:AD:6F:7B:42` (extracted from the signed 0.1.11 APK). Configure the consent screen and add intended accounts as test users when the project is in Testing. The requested scope is `https://mail.google.com/`; Google may impose verification requirements for restricted scopes. The app cannot register its own OAuth client. Connect in Profile, then use Test connection. No account password is stored.

The Results calendar derives green from Confirmed or Completed shifts, yellow from Planned shifts and red from no qualifying shifts. University days can be marked black manually; previous manual work-color overrides are ignored. Availability is no longer a Shifts tab; its stored data is retained.
