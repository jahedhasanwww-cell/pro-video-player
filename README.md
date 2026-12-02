# Pro Video Player (Flutter) - Fixed & Verified

## Fixes Applied
- Fixed `SubtitleTrack.uri(...)` arguments (removed unsupported `selected:` parameter)
- Added missing `_toggleSubtitles`, `_selectQuality`, and `_setSpeed` methods
- Replaced `floating`, `volume_controller`, and `screen_brightness` plugins with native Android `MethodChannel` in `MainActivity.kt` (zero plugin JVM conflicts, zero `PiPSBuilder` / `void` await errors)
- Configured Gradle `9.5.0`, AGP `9.1.1`, `compileSdk = 36`, `Java/Kotlin 11`, and `signingConfigs.getByName("debug")`

## Quick Build
```bash
flutter clean
flutter pub get
flutter build apk --debug
```
