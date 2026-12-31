# Transport & Platform Compatibility Matrix

BijliDrop does **not** assume a single offline transport works across every operating system. A 6-digit pairing code handles session discovery and authentication only—physical data transfer still requires a supported wireless or network medium.

## Pairwise Transport Options (No Cloud)

| Pair | Same Wi-Fi / LAN | No Shared Wi-Fi (Direct / Offline) | Key Limitations |
| :--- | :--- | :--- | :--- |
| **Android ↔ Android** | mDNS/NSD + encrypted TCP | Wi-Fi Direct or `LocalOnlyHotspot` + TCP | Location/nearby-devices runtime permissions required; OS OEM power-saving can kill background transfers. |
| **iOS ↔ iOS** | Bonjour / `Network.framework` + encrypted TCP | Multipeer Connectivity / peer-to-peer Wi-Fi | iOS suspends sockets shortly after app backgrounds; custom save locations are restricted by the sandbox. |
| **Android ↔ iOS** | mDNS/Bonjour + encrypted TCP | Temporary Wi-Fi hotspot (QR encodes SSID + passphrase + session) | No shared native Wi-Fi Direct API between Android and iOS. User may need to confirm joining the temporary Wi-Fi network. |
| **Android ↔ Windows** | mDNS + encrypted TCP | Temporary hotspot or Wi-Fi Direct (driver-dependent) | Windows Firewall may prompt on first inbound connection; Wi-Fi Direct driver support varies. |
| **iOS ↔ Windows** | mDNS/Bonjour + encrypted TCP | Temporary hotspot (user confirms join) | Same iOS sandbox/background limits and Windows Firewall prompt. |
| **Windows ↔ Windows** | mDNS + encrypted TCP | Wi-Fi Direct (WinRT, driver-dependent) or mobile hotspot | Hardware/driver dependent; fallback to LAN clearly reported when unsupported. |

## Browser-Based Receiving Limitations

- Local LAN HTTP servers (`http://<ip>:<port>`) are not secure contexts in browsers, restricting APIs such as WebCrypto and Clipboard API.
- Very large multi-GB downloads should stream directly to disk via standard HTTP downloads (`Content-Disposition: attachment`) rather than buffering into JS memory/Blobs.

## Remote Transfers (Milestone 4 — Deferred)

Remote transfers over the internet are intentionally deferred until nearby LAN/direct transfers are proven, keeping the core application 100% cloud-free.
