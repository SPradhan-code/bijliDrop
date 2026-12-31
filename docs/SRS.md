# BijliDrop — Software Requirements Specification (SRS)

This document is the source of truth for BijliDrop features. Additional requirements require explicit project-owner approval.

## Approved Core Features

| # | Feature | Milestone | Notes |
| ---: | :--- | :--- | :--- |
| 1 | Send all file types | M1 | Streaming binary transfer |
| 2 | Send entire folders | M2 | Preserve relative directory structure |
| 3 | Send text and clipboard content | M1 | UTF-8 payload transfer |
| 4 | Send multiple files | M1 | Multi-item transfer batch |
| 5 | Support very large transfers | M1 | Chunk-based streaming, no full-file buffering in RAM |
| 6 | Six-digit pairing codes | M1 | Discovery/authentication only (not a radio link) |
| 7 | QR pairing | M1 | Encodes session + transport metadata |
| 8 | Automatic device discovery | M1 | Local network discovery (mDNS/NSD/Bonjour) |
| 9 | Direct connections without existing shared Wi-Fi | M2 | Platform-dependent; see [TRANSPORT_MATRIX.md](TRANSPORT_MATRIX.md) |
| 10 | Automatic temporary network setup where supported | M2 | e.g., Android `LocalOnlyHotspot` / Wi-Fi Direct |
| 11 | Automatic reconnection | M2 | Re-establish session on transient drops |
| 12 | Live transfer speed and progress | M1 | Smoothed throughput, bytes transferred, ETA |
| 13 | Pause, resume and cancel | M1 | Chunk-checkpointed pause/resume |
| 14 | Transfer queue | M2 | Ordered management of multiple transfers |
| 15 | Automatic retry | M2 | Bounded exponential backoff on transient failures |
| 16 | File integrity verification | M1 | Streaming SHA-256 verification |
| 17 | End-to-end encryption | M1 | Authenticated encryption for all payloads |
| 18 | Receiver approval | M1 | Explicit accept/reject before writing files |
| 19 | Expiring pairing codes | M1 | TTL enforced on both sides |
| 20 | Trusted and blocked devices | M2 | Stored locally in SQLite |
| 21 | Optional transfer history | M2 | Toggleable in settings |
| 22 | Transfer history management | M2 | View, delete individual entries, clear all |
| 23 | Favourite devices | M2 | Stored locally in SQLite |
| 24 | Light and dark themes | M1 | System default + manual toggle |
| 25 | Notifications | M2 | Transfer completion/approval alerts |
| 26 | Custom save locations | M2 | Subject to OS sandbox limits (especially iOS) |
| 27 | Windows drag and drop | M2 | Native file/folder drop target |
| 28 | Multiple recipients | M3 | Fan-out queue management |
| 29 | Group sharing | M3 | Multi-peer session |
| 30 | Browser-based receiving | M3 | Local HTTP server (see browser limitations) |
| 31 | Remote transfers where connectivity permits | M4 (Deferred) | Kept separate so nearby core stays 100% cloud-free |
| 32 | Automatic transport selection | M2 | Priority order based on actual platform capability |
| 33 | Resume after application restart | M2 | Persisted chunk checkpoints in SQLite + temp files |

## Non-Functional Priorities

1. Connection simplicity
2. Maximum practical transfer speed
3. Reliability (interruption recovery, free-space checks, integrity verification)
4. Security (authenticated E2E encryption, explicit approval, expiring pairing codes)
5. Cross-platform compatibility (Android, iOS, Windows)

## Architectural Boundaries

- No microservices or unnecessary backend infrastructure.
- Core nearby transfers must **not** depend on cloud infrastructure.
- Platform-specific networking lives behind Dart interfaces in `lib/platform/`.
