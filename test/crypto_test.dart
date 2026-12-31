import 'dart:convert';
import 'dart:io';

import 'package:bijlidrop/core/crypto/hasher.dart';
import 'package:bijlidrop/core/crypto/secure_channel.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FileHasher', () {
    const hasher = FileHasher();

    test('computes known SHA-256 digest for bytes', () {
      final digest = hasher.sha256Bytes(utf8.encode('hello'));
      expect(
        digest,
        '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824',
      );
    });

    test('verifies file and detects tampering', () async {
      final dir = await Directory.systemTemp.createTemp('bijlidrop_hash_');
      addTearDown(() => dir.delete(recursive: true));

      final file = File('${dir.path}${Platform.pathSeparator}sample.bin');
      await file.writeAsBytes(utf8.encode('bijlidrop-integrity-check'));

      final expected = await hasher.sha256File(file);
      expect(await hasher.verifyFile(file, expected), isTrue);

      await file.writeAsBytes(utf8.encode('bijlidrop-integrity-TAMPERED'));
      expect(await hasher.verifyFile(file, expected), isFalse);
    });
  });

  group('SecureSessionCrypto', () {
    test('round-trips directional authenticated encryption', () async {
      final aliceKeys = await SecureSessionCrypto.generateKeyPair();
      final bobKeys = await SecureSessionCrypto.generateKeyPair();
      final alicePub = await aliceKeys.extractPublicKey();
      final bobPub = await bobKeys.extractPublicKey();
      final info = utf8.encode('bijlidrop:session-123');

      final alice = await SecureSessionCrypto.establish(
        localKeyPair: aliceKeys,
        remotePublicKeyBytes: bobPub.bytes,
        isInitiator: true,
        sessionInfo: info,
      );
      final bob = await SecureSessionCrypto.establish(
        localKeyPair: bobKeys,
        remotePublicKeyBytes: alicePub.bytes,
        isInitiator: false,
        sessionInfo: info,
      );

      final sealed = await alice.encrypt(utf8.encode('secret file chunk'));
      final clear = await bob.decrypt(sealed);
      expect(utf8.decode(clear), 'secret file chunk');

      final replySealed = await bob.encrypt(utf8.encode('ack'));
      final replyClear = await alice.decrypt(replySealed);
      expect(utf8.decode(replyClear), 'ack');
    });

    test('rejects tampered ciphertext', () async {
      final aliceKeys = await SecureSessionCrypto.generateKeyPair();
      final bobKeys = await SecureSessionCrypto.generateKeyPair();
      final alicePub = await aliceKeys.extractPublicKey();
      final bobPub = await bobKeys.extractPublicKey();
      final info = utf8.encode('bijlidrop:session-tamper');

      final alice = await SecureSessionCrypto.establish(
        localKeyPair: aliceKeys,
        remotePublicKeyBytes: bobPub.bytes,
        isInitiator: true,
        sessionInfo: info,
      );
      final bob = await SecureSessionCrypto.establish(
        localKeyPair: bobKeys,
        remotePublicKeyBytes: alicePub.bytes,
        isInitiator: false,
        sessionInfo: info,
      );

      final sealed = await alice.encrypt(utf8.encode('important data'));
      sealed[0] ^= 0xFF;

      expect(
        () => bob.decrypt(sealed),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
    });
  });
}
