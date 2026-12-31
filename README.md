# BijliDrop

Open-source, cross-platform peer-to-peer file-sharing application built with **Flutter** and native platform integrations for **Android**, **iOS**, and **Windows**.

> **Status:** Early repository setup & architecture specification. Core nearby transfers are being built milestone by milestone—no cloud infrastructure is required for local peer-to-peer transfers.

## Goals

- Simple device pairing via a **6-digit pairing code** or **QR code**.
- Fast, reliable, resumable large-file transfers with **SHA-256** integrity verification.
- **Authenticated end-to-end encryption** and explicit receiver approval.
- Automatic selection of the best supported communication transport per platform.
- Clean, minimal UI with light and dark themes.

> **Important technical note:** A 6-digit pairing code handles session discovery and authentication—it is **not** a physical radio channel. Offline transfers always require a supported wireless medium (LAN/Wi-Fi, Wi-Fi Direct, temporary hotspot, Multipeer Connectivity, etc.).

## Planned Platforms

- Android (Flutter + Kotlin)
- iOS (Flutter + Swift)
- Windows (Flutter + C++ / C# where needed)

## Documentation

- [Software Requirements Specification (SRS)](docs/SRS.md)
- [Transport & Platform Compatibility Matrix](docs/TRANSPORT_MATRIX.md)
- [Contributing Guide](CONTRIBUTING.md)
- [Security Policy](SECURITY.md)
- [Changelog](CHANGELOG.md)

## Development Prerequisites

- Flutter SDK (stable channel) & Dart SDK
- Android Studio / Android SDK + JDK 17 (for Android builds)
- Visual Studio with **Desktop development with C++** workload (for Windows builds)
- macOS with Xcode (required for iOS builds & signing)

## Verification

Once the Flutter project is scaffolded:

```bash
flutter analyze
flutter test
```

## License

Licensed under the [MIT License](LICENSE).
