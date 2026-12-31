# Changelog

All notable changes to BijliDrop will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- Initialized Git repository on `main`.
- Added open-source governance files (`README.md`, `LICENSE`, `CONTRIBUTING.md`, `CHANGELOG.md`, `SECURITY.md`, `.gitignore`).
- Added GitHub issue templates, pull request template, and CI workflow skeleton.
- Added [docs/SRS.md](docs/SRS.md) and [docs/TRANSPORT_MATRIX.md](docs/TRANSPORT_MATRIX.md).
- Scaffolded Flutter project for Android, iOS, and Windows (`com.bijlidrop`).
- Added `crypto` (streaming SHA-256) and `cryptography` (X25519 + HKDF-SHA256 + ChaCha20-Poly1305 AEAD).
- Implemented M1 domain models (`DeviceInfo`, `PairingSession`, `PairingCodeGenerator`, `TransferItem`, `TransferProgress`, `TransferCheckpoint`).
- Implemented streaming SHA-256 integrity verifier (`FileHasher`) and authenticated session encryption (`SecureSessionCrypto`).
- Implemented length-prefixed framing (`FrameReader`), crash-safe checkpoint storage (`TransferCheckpointStore`), and loopback-tested encrypted chunked LAN transfer engine (`LanTransferSender`, `LanTransferReceiver`).
- Added platform discovery interface (`DeviceDiscoveryService`).
- Added minimal Material 3 UI shell with light/dark/system theme toggle and expiring 6-digit pairing code display.
- Added 17 passing unit, loopback transfer, and widget tests.
