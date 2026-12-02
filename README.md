# Pro Video Player (`jahedhasanwww-cell/pro-video-player`)

## Features Included
- **Animated Neon Ribbon Splash Logo** (3-stroke cyan/purple/magenta path-draw animation + bounce reveal)
- **Adaptive Launcher Icon** (Option 2 Neon Ribbon Play across all Android densities + Android 8+ adaptive XML)
- **Media3 ExoPlayer** with HLS (`.m3u8`), DASH (`.mpd`), ABR, Manual Quality & Speed controls
- **Widevine DRM**, Side-loaded **SRT/VTT Subtitles**, **200 MB SimpleCache**, Decoder Fallback & Audio Focus
- **Background Playback** (`MediaSessionService`) + **Picture-in-Picture (PiP)**
- **MX Player Gestures**: Left swipe brightness, Right swipe volume, Double-tap ±10s seek, Screen Lock, Fullscreen Landscape
- **GitHub Releases Auto-Updater** pre-configured for `https://github.com/jahedhasanwww-cell/pro-video-player`
- **GitHub Actions Workflow** (`.github/workflows/release.yml`) for automatic APK builds on `v*` tag push

## Quick Setup
1. Open `app/build.gradle.kts` and set your own `applicationId`.
2. Push to `https://github.com/jahedhasanwww-cell/pro-video-player.git`.
3. Build APK in Android Studio (or push tag `v2.0.0` for auto-release).
