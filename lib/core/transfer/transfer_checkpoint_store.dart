import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../domain/transfer.dart';

/// Persistence contract for chunk-level transfer checkpoints.
///
/// Designed so SQLite can replace [JsonFileCheckpointStore] in M2 without
/// modifying the transfer engine.
abstract class TransferCheckpointStore {
  Future<void> save(TransferCheckpoint checkpoint);
  Future<TransferCheckpoint?> load(String transferId, String itemId);
  Future<void> delete(String transferId, String itemId);
}

/// In-memory checkpoint store useful for tests and ephemeral transfers.
class InMemoryCheckpointStore implements TransferCheckpointStore {
  final Map<String, TransferCheckpoint> _entries = {};

  String _key(String transferId, String itemId) => '$transferId::$itemId';

  @override
  Future<void> save(TransferCheckpoint checkpoint) async {
    _entries[_key(checkpoint.transferId, checkpoint.itemId)] = checkpoint;
  }

  @override
  Future<TransferCheckpoint?> load(String transferId, String itemId) async {
    return _entries[_key(transferId, itemId)];
  }

  @override
  Future<void> delete(String transferId, String itemId) async {
    _entries.remove(_key(transferId, itemId));
  }
}

/// Crash-safe file-backed checkpoint store using atomic temp-file renames.
class JsonFileCheckpointStore implements TransferCheckpointStore {
  JsonFileCheckpointStore(this.directory);

  final Directory directory;

  String _sanitize(String value) =>
      value.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');

  File _fileFor(String transferId, String itemId) {
    final name = '${_sanitize(transferId)}__${_sanitize(itemId)}.chk.json';
    return File('${directory.path}${Platform.pathSeparator}$name');
  }

  @override
  Future<void> save(TransferCheckpoint checkpoint) async {
    await directory.create(recursive: true);
    final target = _fileFor(checkpoint.transferId, checkpoint.itemId);
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(jsonEncode(checkpoint.toJson()), flush: true);
    await tmp.rename(target.path);
  }

  @override
  Future<TransferCheckpoint?> load(String transferId, String itemId) async {
    final target = _fileFor(transferId, itemId);
    if (!await target.exists()) return null;
    final raw = await target.readAsString();
    final decoded = jsonDecode(raw) as Map<String, Object?>;
    return TransferCheckpoint.fromJson(decoded);
  }

  @override
  Future<void> delete(String transferId, String itemId) async {
    final target = _fileFor(transferId, itemId);
    if (await target.exists()) {
      await target.delete();
    }
  }
}
