import '../domain/device.dart';

/// Platform-agnostic interface for discovering nearby BijliDrop peers.
///
/// Concrete implementations live behind native platform channels:
/// - Android (Kotlin): NSD / Wi-Fi Direct / LocalOnlyHotspot
/// - iOS (Swift): Bonjour / Network.framework / Multipeer Connectivity
/// - Windows (C++/WinRT): mDNS / Wi-Fi Direct
abstract class DeviceDiscoveryService {
  /// Stream of currently visible nearby devices.
  Stream<List<DeviceInfo>> get discoveredDevices;

  /// Begins advertising this device and scanning for peers.
  Future<void> start({
    required String localDeviceId,
    required String localDeviceName,
    required int listeningPort,
  });

  /// Stops advertising and scanning, releasing platform radio handles.
  Future<void> stop();
}
