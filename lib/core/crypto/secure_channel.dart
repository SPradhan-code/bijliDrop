import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Authenticated end-to-end encryption session built on:
/// - X25519 ephemeral Diffie-Hellman key agreement
/// - HKDF-SHA256 session key derivation
/// - ChaCha20-Poly1305 AEAD with monotonic 96-bit nonces
class SecureSessionCrypto {
  SecureSessionCrypto._({
    required this._sendKey,
    required this._receiveKey,
    required this._sendPrefix,
    required this._receivePrefix,
  });

  static final X25519 _x25519 = X25519();
  static final Chacha20 _cipher = Chacha20.poly1305Aead();
  static final Hkdf _hkdf = Hkdf(
    hmac: Hmac.sha256(),
    outputLength: 64,
  );

  final SecretKey _sendKey;
  final SecretKey _receiveKey;
  final Uint8List _sendPrefix;
  final Uint8List _receivePrefix;

  int _sendCounter = 0;
  int _receiveCounter = 0;

  /// Generates a fresh ephemeral X25519 key pair for a single session.
  static Future<SimpleKeyPair> generateKeyPair() {
    return _x25519.newKeyPair();
  }

  /// Derives directional AEAD keys from our [localKeyPair] and the peer's
  /// [remotePublicKeyBytes].
  ///
  /// [isInitiator] ensures sender and receiver derive distinct directional keys.
  /// [sessionInfo] binds the derived keys to the pairing session ID.
  static Future<SecureSessionCrypto> establish({
    required SimpleKeyPair localKeyPair,
    required List<int> remotePublicKeyBytes,
    required bool isInitiator,
    required List<int> sessionInfo,
  }) async {
    final remotePublicKey = SimplePublicKey(
      remotePublicKeyBytes,
      type: KeyPairType.x25519,
    );
    final sharedSecret = await _x25519.sharedSecretKey(
      keyPair: localKeyPair,
      remotePublicKey: remotePublicKey,
    );

    final derived = await _hkdf.deriveKey(
      secretKey: sharedSecret,
      nonce: const <int>[],
      info: sessionInfo,
    );
    final keyMaterial = await derived.extractBytes();
    final keyA = SecretKey(keyMaterial.sublist(0, 32));
    final keyB = SecretKey(keyMaterial.sublist(32, 64));

    // Distinct 4-byte nonce prefixes per direction.
    final prefixA = Uint8List.fromList(const [0x42, 0x44, 0x00, 0x01]);
    final prefixB = Uint8List.fromList(const [0x42, 0x44, 0x00, 0x02]);

    if (isInitiator) {
      return SecureSessionCrypto._(
        sendKey: keyA,
        receiveKey: keyB,
        sendPrefix: prefixA,
        receivePrefix: prefixB,
      );
    } else {
      return SecureSessionCrypto._(
        sendKey: keyB,
        receiveKey: keyA,
        sendPrefix: prefixB,
        receivePrefix: prefixA,
      );
    }
  }

  Uint8List _buildNonce(Uint8List prefix, int counter) {
    final nonce = Uint8List(12);
    nonce.setRange(0, 4, prefix);
    final view = ByteData.sublistView(nonce);
    view.setUint64(4, counter, Endian.big);
    return nonce;
  }

  /// Encrypts [plaintext] with optional [aad] and returns
  /// `ciphertext || 16-byte Poly1305 mac`.
  Future<Uint8List> encrypt(
    List<int> plaintext, {
    List<int> aad = const <int>[],
  }) async {
    final nonce = _buildNonce(_sendPrefix, _sendCounter++);
    final secretBox = await _cipher.encrypt(
      plaintext,
      secretKey: _sendKey,
      nonce: nonce,
      aad: aad,
    );
    final out = Uint8List(
      secretBox.cipherText.length + secretBox.mac.bytes.length,
    );
    out.setRange(0, secretBox.cipherText.length, secretBox.cipherText);
    out.setRange(
      secretBox.cipherText.length,
      out.length,
      secretBox.mac.bytes,
    );
    return out;
  }

  /// Decrypts and authenticates `ciphertext || 16-byte Poly1305 mac`.
  ///
  /// Throws [SecretBoxAuthenticationError] if authentication fails.
  Future<Uint8List> decrypt(
    List<int> sealed, {
    List<int> aad = const <int>[],
  }) async {
    const macLen = 16;
    if (sealed.length < macLen) {
      throw const FormatException('Encrypted payload is shorter than MAC.');
    }
    final nonce = _buildNonce(_receivePrefix, _receiveCounter++);
    final cipherLen = sealed.length - macLen;
    final box = SecretBox(
      sealed.sublist(0, cipherLen),
      nonce: nonce,
      mac: Mac(sealed.sublist(cipherLen)),
    );
    final clear = await _cipher.decrypt(
      box,
      secretKey: _receiveKey,
      aad: aad,
    );
    return Uint8List.fromList(clear);
  }
}
