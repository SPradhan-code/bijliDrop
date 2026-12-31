import 'package:bijlidrop/domain/device.dart';
import 'package:bijlidrop/domain/pairing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PairingCodeGenerator', () {
    test('generates valid 6-digit codes', () {
      final generator = PairingCodeGenerator();
      for (var i = 0; i < 50; i++) {
        final code = generator.generate();
        expect(code.length, 6);
        expect(PairingCodeGenerator.isValidFormat(code), isTrue);
      }
    });

    test('rejects invalid code formats', () {
      expect(PairingCodeGenerator.isValidFormat('12345'), isFalse);
      expect(PairingCodeGenerator.isValidFormat('1234567'), isFalse);
      expect(PairingCodeGenerator.isValidFormat('12a456'), isFalse);
      expect(PairingCodeGenerator.isValidFormat(''), isFalse);
    });
  });

  group('PairingSession', () {
    final now = DateTime.utc(2026, 12, 31, 6, 0, 0);
    final session = PairingSession(
      sessionId: 'sess-001',
      code: '042918',
      deviceId: 'dev-a',
      deviceName: 'Pixel',
      platform: DevicePlatform.android,
      host: '192.168.1.10',
      port: 53317,
      expiresAt: now.add(const Duration(minutes: 5)),
    );

    test('verifies matching code before expiry', () {
      expect(session.verifyCode('042918', now: now), isTrue);
      expect(session.verifyCode('042919', now: now), isFalse);
      expect(session.verifyCode('bad', now: now), isFalse);
    });

    test('rejects matching code once expired', () {
      final afterExpiry = now.add(const Duration(minutes: 5));
      expect(session.isExpired(now: afterExpiry), isTrue);
      expect(session.verifyCode('042918', now: afterExpiry), isFalse);
    });

    test('round-trips QR payload cleanly', () {
      final encoded = session.toQrPayload();
      final decoded = PairingSession.fromQrPayload(encoded);
      expect(decoded.sessionId, session.sessionId);
      expect(decoded.code, session.code);
      expect(decoded.deviceId, session.deviceId);
      expect(decoded.deviceName, session.deviceName);
      expect(decoded.platform, session.platform);
      expect(decoded.host, session.host);
      expect(decoded.port, session.port);
      expect(decoded.expiresAt, session.expiresAt);
    });

    test('rejects malformed or wrong-app QR payloads', () {
      expect(
        () => PairingSession.fromQrPayload('not-json'),
        throwsFormatException,
      );
      expect(
        () => PairingSession.fromQrPayload('{"app":"other","v":1}'),
        throwsFormatException,
      );
      expect(
        () => PairingSession.fromQrPayload(
          '{"app":"bijlidrop","v":1,"sid":"s","code":"abc","did":"d","name":"n","host":"1.2.3.4","port":80,"exp":1}',
        ),
        throwsFormatException,
      );
    });
  });
}
