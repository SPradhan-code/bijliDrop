import 'dart:io';

import 'package:crypto/crypto.dart';

/// Streaming SHA-256 helper for file integrity verification.
class FileHasher {
  const FileHasher();

  /// Computes the lowercase hex SHA-256 digest of [bytes].
  String sha256Bytes(List<int> bytes) {
    return sha256.convert(bytes).toString();
  }

  /// Streams [file] from disk and computes its lowercase hex SHA-256 digest
  /// without loading the entire file into memory.
  Future<String> sha256File(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  /// Returns `true` if [file]'s SHA-256 digest matches [expectedHex].
  Future<bool> verifyFile(File file, String expectedHex) async {
    final actual = await sha256File(file);
    return actual.toLowerCase() == expectedHex.toLowerCase();
  }
}
