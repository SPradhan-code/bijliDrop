import 'dart:convert';
import 'dart:math';

import 'device.dart';

/// Generates cryptographically secure 6-digit pairing codes.
///
/// Note: A pairing code handles session discovery and authentication only.
/// It is not a physical wireless transport.
class PairingCodeGenerator {
  PairingCodeGenerator({Random? random}) : _random = random ?? Random.secure();

  final Random _random;

  String generate() {
    final value = _random.nextInt(1000000);
    return value.toString().padLeft(6, '0');
  }

  static bool isValidFormat(String code) {
    if (code.length != 6) return false;
    for (var i = 0; i < 6; i++) {
      final unit = code.codeUnitAt(i);
      if (unit < 0x30 || unit > 0x39) return false;
    }
    return true;
  }
}

/// Expiring pairing session metadata shared via 6-digit code or QR code.
class PairingSession {
  const PairingSession({
    required this.sessionId,
    required this.code,
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.host,
    required this.port,
    required this.expiresAt,
  });

  static const int schemaVersion = 1;
  static const Duration defaultTtl = Duration(minutes: 5);

  final String sessionId;
  final String code;
  final String deviceId;
  final String deviceName;
  final DevicePlatform platform;
  final String host;
  final int port;
  final DateTime expiresAt;

  bool isExpired({DateTime? now}) {
    final current = (now ?? DateTime.now()).toUtc();
    return !current.isBefore(expiresAt.toUtc());
  }

  bool verifyCode(String candidate, {DateTime? now}) {
    if (isExpired(now: now)) return false;
    if (!PairingCodeGenerator.isValidFormat(candidate)) return false;
    // Constant-time character comparison to avoid trivial timing leaks.
    var diff = 0;
    for (var i = 0; i < 6; i++) {
      diff |= code.codeUnitAt(i) ^ candidate.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// Serializes this session into a compact JSON payload suitable for QR codes.
  String toQrPayload() {
    return jsonEncode({
      'v': schemaVersion,
      'app': 'bijlidrop',
      'sid': sessionId,
      'code': code,
      'did': deviceId,
      'name': deviceName,
      'plat': platform.name,
      'host': host,
      'port': port,
      'exp': expiresAt.toUtc().millisecondsSinceEpoch,
    });
  }

  /// Parses and validates a QR pairing payload.
  ///
  /// Throws [FormatException] when the payload is malformed, unsupported, or
  /// contains invalid pairing metadata.
  factory PairingSession.fromQrPayload(String payload) {
    final dynamic decoded = jsonDecode(payload);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('QR payload must be a JSON object.');
    }
    if (decoded['app'] != 'bijlidrop') {
      throw const FormatException('QR payload is not a BijliDrop session.');
    }
    final version = decoded['v'];
    if (version != schemaVersion) {
      throw FormatException('Unsupported QR payload version: $version.');
    }
    final code = decoded['code'];
    if (code is! String || !PairingCodeGenerator.isValidFormat(code)) {
      throw const FormatException('QR payload has an invalid 6-digit code.');
    }
    final port = decoded['port'];
    if (port is! int || port < 1 || port > 65535) {
      throw const FormatException('QR payload has an invalid port.');
    }
    final expMs = decoded['exp'];
    if (expMs is! int) {
      throw const FormatException('QR payload is missing expiration time.');
    }
    final sid = decoded['sid'];
    final did = decoded['did'];
    final name = decoded['name'];
    final host = decoded['host'];
    if (sid is! String ||
        sid.isEmpty ||
        did is! String ||
        did.isEmpty ||
        name is! String ||
        name.isEmpty ||
        host is! String ||
        host.isEmpty) {
      throw const FormatException('QR payload is missing required fields.');
    }

    return PairingSession(
      sessionId: sid,
      code: code,
      deviceId: did,
      deviceName: name,
      platform: DevicePlatform.fromName((decoded['plat'] as String?) ?? ''),
      host: host,
      port: port,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(expMs, isUtc: true),
    );
  }
}
