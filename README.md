# life app 0.1.0

| Platform | Open or download | How to start |
| --- | --- | --- |
| Web | **[Open life app](https://atchoglogilbert5.github.io/Life/)** | Use your browser. |
| Android | **[Download APK](https://github.com/atchoglogilbert5/Life/releases/download/v0.1.0/Life-0.1.0.apk)** | Open the APK on your Android device to install the test build. |
| Windows x64 | **[Download Windows ZIP](https://github.com/atchoglogilbert5/Life/releases/download/v0.1.0/Life-Windows.zip)** | Extract all files, then open `life.exe`. Keep the DLLs and data folder beside it. |

[All downloads and release notes](https://github.com/atchoglogilbert5/Life/releases/tag/v0.1.0)

## Foundation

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

## Build and deploy

```sh
flutter build apk --release
flutter build windows --release
flutter build web --release --base-href /Life/
```

The APK is at build/app/outputs/flutter-apk/app-release.apk. It uses Flutter's development signing configuration for evaluation. Configure a persistent private signing key before distribution. Extract the entire Windows bundle from build/windows/x64/runner/Release and run life.exe alongside its DLLs and data folder. Serve build/web under /Life/ or use / as the base for root hosting.

GitHub Actions builds all targets on main, pull requests and manual runs. Download Life-apk and Life-windows from the run. GitHub Pages uses the Actions source and publishes the web artifact from main. The approved L asset is pending. No replacement artwork has been designed.



