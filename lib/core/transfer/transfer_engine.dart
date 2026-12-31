import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../domain/pairing.dart';
import '../../domain/transfer.dart';
import '../crypto/hasher.dart';
import '../crypto/secure_channel.dart';
import 'frame_codec.dart';
import 'transfer_checkpoint_store.dart';

/// Frame tag bytes placed inside encrypted payloads.
const int kFrameControlJson = 0x01;
const int kFrameDataChunk = 0x02;

/// Default streaming chunk size (256 KiB).
const int kDefaultChunkSizeBytes = 256 * 1024;

/// Offer sent by the initiating peer and presented to the receiver for approval.
class TransferOffer {
  const TransferOffer({
    required this.transferId,
    required this.senderName,
    required this.items,
  });

  final String transferId;
  final String senderName;
  final List<TransferItem> items;

  int get totalBytes => items.fold(0, (sum, item) => sum + item.sizeBytes);
}

/// Callback invoked before a receiver accepts or writes any incoming files.
typedef TransferApprovalHandler = Future<bool> Function(TransferOffer offer);

/// Result of a completed receive session.
class ReceivedTransferResult {
  const ReceivedTransferResult({
    required this.transferId,
    required this.files,
    required this.textMessages,
  });

  final String transferId;
  final Map<String, File> files; // itemId -> finalized File on disk
  final Map<String, String> textMessages; // itemId -> decoded UTF-8 text
}

/// Controller allowing pause, resume, and cancel of an active transfer.
class TransferController {
  bool _paused = false;
  bool _cancelled = false;
  Completer<void>? _resumeCompleter;

  bool get isPaused => _paused;
  bool get isCancelled => _cancelled;

  void pause() {
    if (_paused || _cancelled) return;
    _paused = true;
    _resumeCompleter = Completer<void>();
  }

  void resume() {
    if (!_paused) return;
    _paused = false;
    final completer = _resumeCompleter;
    _resumeCompleter = null;
    completer?.complete();
  }

  void cancel() {
    _cancelled = true;
    if (_paused) {
      _paused = false;
      final completer = _resumeCompleter;
      _resumeCompleter = null;
      completer?.complete();
    }
  }

  Future<void> waitIfPaused() async {
    final completer = _resumeCompleter;
    if (_paused && completer != null) {
      await completer.future;
    }
  }
}

/// Prevents path traversal when saving incoming files or folder entries.
String sanitizeFileName(String raw) {
  final base = raw.replaceAll('\\', '/').split('/').last.trim();
  if (base.isEmpty || base == '.' || base == '..') {
    return 'bijlidrop_file';
  }
  return base.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_');
}

/// Sends encrypted, chunked files or UTF-8 text payloads over a TCP socket.
class LanTransferSender {
  LanTransferSender({
    this.chunkSizeBytes = kDefaultChunkSizeBytes,
    this.hasher = const FileHasher(),
  });

  final int chunkSizeBytes;
  final FileHasher hasher;

  Future<void> sendFiles({
    required PairingSession session,
    required String transferId,
    required String senderName,
    required List<File> files,
    TransferController? controller,
    void Function(TransferProgress progress)? onProgress,
  }) async {
    if (session.isExpired()) {
      throw StateError('Pairing session has expired.');
    }
    if (files.isEmpty) {
      throw ArgumentError('At least one file is required.');
    }

    final items = <TransferItem>[];
    for (var i = 0; i < files.length; i++) {
      final file = files[i];
      if (!await file.exists()) {
        throw FileSystemException('File does not exist.', file.path);
      }
      final length = await file.length();
      final digest = await hasher.sha256File(file);
      items.add(
        TransferItem(
          id: 'item-$i',
          name: sanitizeFileName(file.path),
          sizeBytes: length,
          sha256Hex: digest,
          kind: TransferKind.file,
        ),
      );
    }

    await _sendItems(
      session: session,
      transferId: transferId,
      senderName: senderName,
      items: items,
      fileMap: {for (var i = 0; i < files.length; i++) 'item-$i': files[i]},
      textMap: const {},
      controller: controller,
      onProgress: onProgress,
    );
  }

  Future<void> sendText({
    required PairingSession session,
    required String transferId,
    required String senderName,
    required String text,
    TransferController? controller,
    void Function(TransferProgress progress)? onProgress,
  }) async {
    if (session.isExpired()) {
      throw StateError('Pairing session has expired.');
    }
    final bytes = utf8.encode(text);
    final digest = hasher.sha256Bytes(bytes);
    final item = TransferItem(
      id: 'text-0',
      name: 'clipboard.txt',
      sizeBytes: bytes.length,
      sha256Hex: digest,
      kind: TransferKind.text,
      mimeType: 'text/plain; charset=utf-8',
    );

    await _sendItems(
      session: session,
      transferId: transferId,
      senderName: senderName,
      items: [item],
      fileMap: const {},
      textMap: {'text-0': Uint8List.fromList(bytes)},
      controller: controller,
      onProgress: onProgress,
    );
  }

  Future<void> _sendItems({
    required PairingSession session,
    required String transferId,
    required String senderName,
    required List<TransferItem> items,
    required Map<String, File> fileMap,
    required Map<String, Uint8List> textMap,
    TransferController? controller,
    void Function(TransferProgress progress)? onProgress,
  }) async {
    final totalBytes = items.fold<int>(0, (sum, i) => sum + i.sizeBytes);
    final socket = await Socket.connect(session.host, session.port);
    final reader = FrameReader(socket);

    try {
      // 1. Unencrypted X25519 ephemeral key exchange.
      final localKeys = await SecureSessionCrypto.generateKeyPair();
      final localPub = await localKeys.extractPublicKey();
      socket.add(encodeFrame(jsonEncode({
        'type': 'hello',
        'sid': session.sessionId,
        'pub': base64Encode(localPub.bytes),
      }).codeUnits));
      await socket.flush();

      final serverHelloRaw = await reader.readFrame();
      if (serverHelloRaw == null) {
        throw StateError('Connection closed during handshake.');
      }
      final serverHello =
          jsonDecode(utf8.decode(serverHelloRaw)) as Map<String, dynamic>;
      if (serverHello['type'] == 'error') {
        throw StateError(serverHello['message']?.toString() ?? 'Peer error.');
      }
      final remotePub = base64Decode(serverHello['pub']! as String);

      final crypto = await SecureSessionCrypto.establish(
        localKeyPair: localKeys,
        remotePublicKeyBytes: remotePub,
        isInitiator: true,
        sessionInfo: utf8.encode('bijlidrop:${session.sessionId}'),
      );

      Future<void> sendControl(Map<String, Object?> msg) async {
        final jsonBytes = utf8.encode(jsonEncode(msg));
        final tagged = Uint8List(1 + jsonBytes.length);
        tagged[0] = kFrameControlJson;
        tagged.setRange(1, tagged.length, jsonBytes);
        final sealed = await crypto.encrypt(tagged);
        socket.add(encodeFrame(sealed));
        await socket.flush();
      }

      Future<Map<String, dynamic>> readControl() async {
        final raw = await reader.readFrame();
        if (raw == null) {
          throw StateError('Connection closed unexpectedly.');
        }
        final clear = await crypto.decrypt(raw);
        if (clear.isEmpty || clear[0] != kFrameControlJson) {
          throw const FormatException('Expected encrypted control frame.');
        }
        return jsonDecode(utf8.decode(clear.sublist(1)))
            as Map<String, dynamic>;
      }

      // 2. Authenticate pairing code & send offer over encrypted channel.
      await sendControl({
        'type': 'offer',
        'transferId': transferId,
        'code': session.code,
        'senderName': senderName,
        'chunkSizeBytes': chunkSizeBytes,
        'items': items.map((e) => e.toJson()).toList(),
      });

      onProgress?.call(TransferProgress(
        transferId: transferId,
        status: TransferStatus.pendingApproval,
        bytesTransferred: 0,
        totalBytes: totalBytes,
      ));

      final approval = await readControl();
      if (approval['type'] == 'error') {
        throw StateError(approval['message']?.toString() ?? 'Transfer failed.');
      }
      if (approval['accepted'] != true) {
        onProgress?.call(TransferProgress(
          transferId: transferId,
          status: TransferStatus.rejected,
          bytesTransferred: 0,
          totalBytes: totalBytes,
        ));
        return;
      }

      final stopwatch = Stopwatch()..start();
      var bytesSent = 0;

      // 3. Stream items in encrypted chunks.
      for (final item in items) {
        final itemBytesSentStart = bytesSent;
        if (item.kind == TransferKind.text) {
          final data = textMap[item.id]!;
          final totalChunks =
              data.isEmpty ? 0 : (data.length + chunkSizeBytes - 1) ~/ chunkSizeBytes;
          for (var idx = 0; idx < totalChunks; idx++) {
            await _waitOrCancel(controller, sendControl, transferId, totalBytes,
                bytesSent, onProgress);
            final start = idx * chunkSizeBytes;
            final end = (start + chunkSizeBytes < data.length)
                ? start + chunkSizeBytes
                : data.length;
            await _sendChunk(
              socket,
              crypto,
              item.id,
              idx,
              data.sublist(start, end),
            );
            bytesSent += end - start;
            _emitProgress(onProgress, transferId, bytesSent, totalBytes,
                stopwatch, item.name);
          }
        } else {
          final file = fileMap[item.id]!;
          final raf = await file.open();
          try {
            var idx = 0;
            while (true) {
              await _waitOrCancel(controller, sendControl, transferId,
                  totalBytes, bytesSent, onProgress);
              final chunk = await raf.read(chunkSizeBytes);
              if (chunk.isEmpty) break;
              await _sendChunk(socket, crypto, item.id, idx++, chunk);
              bytesSent += chunk.length;
              _emitProgress(onProgress, transferId, bytesSent, totalBytes,
                  stopwatch, item.name);
            }
          } finally {
            await raf.close();
          }
        }
        assert(bytesSent - itemBytesSentStart == item.sizeBytes);
      }

      // 4. Signal completion & wait for receiver's SHA-256 verification ack.
      onProgress?.call(TransferProgress(
        transferId: transferId,
        status: TransferStatus.verifying,
        bytesTransferred: bytesSent,
        totalBytes: totalBytes,
      ));
      await sendControl({'type': 'complete', 'transferId': transferId});

      final ack = await readControl();
      if (ack['type'] != 'complete_ack' || ack['ok'] != true) {
        final msg = ack['message']?.toString() ?? 'Integrity verification failed.';
        onProgress?.call(TransferProgress(
          transferId: transferId,
          status: TransferStatus.failed,
          bytesTransferred: bytesSent,
          totalBytes: totalBytes,
          errorMessage: msg,
        ));
        throw StateError(msg);
      }

      onProgress?.call(TransferProgress(
        transferId: transferId,
        status: TransferStatus.completed,
        bytesTransferred: totalBytes,
        totalBytes: totalBytes,
        speedBytesPerSec: stopwatch.elapsedMilliseconds > 0
            ? totalBytes / (stopwatch.elapsedMilliseconds / 1000.0)
            : 0,
      ));
    } finally {
      await reader.dispose();
      await socket.close();
    }
  }

  Future<void> _waitOrCancel(
    TransferController? controller,
    Future<void> Function(Map<String, Object?>) sendControl,
    String transferId,
    int totalBytes,
    int bytesSent,
    void Function(TransferProgress progress)? onProgress,
  ) async {
    if (controller == null) return;
    if (controller.isPaused) {
      onProgress?.call(TransferProgress(
        transferId: transferId,
        status: TransferStatus.paused,
        bytesTransferred: bytesSent,
        totalBytes: totalBytes,
      ));
      await controller.waitIfPaused();
    }
    if (controller.isCancelled) {
      await sendControl({'type': 'cancel', 'transferId': transferId});
      onProgress?.call(TransferProgress(
        transferId: transferId,
        status: TransferStatus.cancelled,
        bytesTransferred: bytesSent,
        totalBytes: totalBytes,
      ));
      throw const _TransferCancelledException();
    }
  }

  Future<void> _sendChunk(
    Socket socket,
    SecureSessionCrypto crypto,
    String itemId,
    int chunkIndex,
    Uint8List chunkData,
  ) async {
    final idBytes = utf8.encode(itemId);
    final payload = Uint8List(1 + 2 + idBytes.length + 4 + chunkData.length);
    payload[0] = kFrameDataChunk;
    final header = ByteData.sublistView(payload);
    header.setUint16(1, idBytes.length, Endian.big);
    payload.setRange(3, 3 + idBytes.length, idBytes);
    header.setUint32(3 + idBytes.length, chunkIndex, Endian.big);
    payload.setRange(7 + idBytes.length, payload.length, chunkData);

    final sealed = await crypto.encrypt(payload);
    socket.add(encodeFrame(sealed));
    await socket.flush();
  }

  void _emitProgress(
    void Function(TransferProgress progress)? onProgress,
    String transferId,
    int bytesTransferred,
    int totalBytes,
    Stopwatch stopwatch,
    String itemName,
  ) {
    if (onProgress == null) return;
    final elapsedSec = stopwatch.elapsedMilliseconds / 1000.0;
    onProgress(TransferProgress(
      transferId: transferId,
      status: TransferStatus.transferring,
      bytesTransferred: bytesTransferred,
      totalBytes: totalBytes,
      speedBytesPerSec: elapsedSec > 0 ? bytesTransferred / elapsedSec : 0,
      currentItemName: itemName,
    ));
  }
}

class _TransferCancelledException implements Exception {
  const _TransferCancelledException();
}

/// Receives encrypted, chunked transfers on a local TCP port, verifies SHA-256
/// integrity before finalizing files, and persists chunk checkpoints.
class LanTransferReceiver {
  LanTransferReceiver({
    required this.saveDirectory,
    required this.onApproval,
    TransferCheckpointStore? checkpointStore,
    this.hasher = const FileHasher(),
  }) : _checkpointStore = checkpointStore ?? InMemoryCheckpointStore();

  final Directory saveDirectory;
  final TransferApprovalHandler onApproval;
  final TransferCheckpointStore _checkpointStore;
  final FileHasher hasher;

  ServerSocket? _server;

  int get port => _server?.port ?? 0;

  Future<int> start({
    required PairingSession session,
    required void Function(ReceivedTransferResult result) onReceived,
    void Function(TransferProgress progress)? onProgress,
    void Function(Object error)? onError,
    InternetAddress? bindAddress,
    int bindPort = 0,
  }) async {
    await saveDirectory.create(recursive: true);
    final server = await ServerSocket.bind(
      bindAddress ?? InternetAddress.anyIPv4,
      bindPort,
    );
    _server = server;

    unawaited(() async {
      await for (final socket in server) {
        unawaited(
          _handleClient(
            socket: socket,
            session: session,
            onReceived: onReceived,
            onProgress: onProgress,
          ).catchError((Object err) {
            onError?.call(err);
          }),
        );
      }
    }());

    return server.port;
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    await server?.close();
  }

  Future<void> _handleClient({
    required Socket socket,
    required PairingSession session,
    required void Function(ReceivedTransferResult result) onReceived,
    void Function(TransferProgress progress)? onProgress,
  }) async {
    final reader = FrameReader(socket);
    final openPartFiles = <String, ({RandomAccessFile raf, File part, File finalFile, TransferItem item, Set<int> completed, int chunkSize})>{};
    final textBuffers = <String, BytesBuilder>{};
    var transferId = '';

    try {
      // 1. Handshake.
      final helloRaw = await reader.readFrame();
      if (helloRaw == null) return;
      final hello = jsonDecode(utf8.decode(helloRaw)) as Map<String, dynamic>;
      if (hello['sid'] != session.sessionId) {
        socket.add(encodeFrame(utf8.encode(jsonEncode({
          'type': 'error',
          'message': 'Unknown or mismatched pairing session.',
        }))));
        await socket.flush();
        return;
      }

      final remotePub = base64Decode(hello['pub']! as String);
      final localKeys = await SecureSessionCrypto.generateKeyPair();
      final localPub = await localKeys.extractPublicKey();
      socket.add(encodeFrame(utf8.encode(jsonEncode({
        'type': 'hello_ack',
        'pub': base64Encode(localPub.bytes),
      }))));
      await socket.flush();

      final crypto = await SecureSessionCrypto.establish(
        localKeyPair: localKeys,
        remotePublicKeyBytes: remotePub,
        isInitiator: false,
        sessionInfo: utf8.encode('bijlidrop:${session.sessionId}'),
      );

      Future<void> sendControl(Map<String, Object?> msg) async {
        final jsonBytes = utf8.encode(jsonEncode(msg));
        final tagged = Uint8List(1 + jsonBytes.length);
        tagged[0] = kFrameControlJson;
        tagged.setRange(1, tagged.length, jsonBytes);
        final sealed = await crypto.encrypt(tagged);
        socket.add(encodeFrame(sealed));
        await socket.flush();
      }

      // 2. Receive offer & verify pairing code + TTL.
      final offerSealed = await reader.readFrame();
      if (offerSealed == null) return;
      final offerClear = await crypto.decrypt(offerSealed);
      if (offerClear.isEmpty || offerClear[0] != kFrameControlJson) {
        throw const FormatException('Expected encrypted offer control frame.');
      }
      final offerJson =
          jsonDecode(utf8.decode(offerClear.sublist(1))) as Map<String, dynamic>;

      final candidateCode = (offerJson['code'] as String?) ?? '';
      if (!session.verifyCode(candidateCode)) {
        await sendControl({
          'type': 'error',
          'message': session.isExpired()
              ? 'Pairing code expired.'
              : 'Invalid pairing code.',
        });
        return;
      }

      transferId = offerJson['transferId']! as String;
      final senderName = (offerJson['senderName'] as String?) ?? 'Peer';
      final chunkSize =
          (offerJson['chunkSizeBytes'] as int?) ?? kDefaultChunkSizeBytes;
      final rawItems = (offerJson['items'] as List).cast<Map<String, Object?>>();
      final items = rawItems.map(TransferItem.fromJson).toList();
      final offer = TransferOffer(
        transferId: transferId,
        senderName: senderName,
        items: items,
      );

      onProgress?.call(TransferProgress(
        transferId: transferId,
        status: TransferStatus.pendingApproval,
        bytesTransferred: 0,
        totalBytes: offer.totalBytes,
      ));

      final accepted = await onApproval(offer);
      await sendControl({'type': 'approval', 'accepted': accepted});
      if (!accepted) {
        onProgress?.call(TransferProgress(
          transferId: transferId,
          status: TransferStatus.rejected,
          bytesTransferred: 0,
          totalBytes: offer.totalBytes,
        ));
        return;
      }

      // 3. Prepare temp files for incoming items.
      for (final item in items) {
        if (item.kind == TransferKind.text) {
          textBuffers[item.id] = BytesBuilder(copy: false);
        } else {
          final safeName = sanitizeFileName(item.name);
          final finalFile =
              File('${saveDirectory.path}${Platform.pathSeparator}$safeName');
          final partFile = File('${finalFile.path}.part');
          final raf = await partFile.open(mode: FileMode.write);
          openPartFiles[item.id] = (
            raf: raf,
            part: partFile,
            finalFile: finalFile,
            item: item,
            completed: <int>{},
            chunkSize: chunkSize,
          );
        }
      }

      final stopwatch = Stopwatch()..start();
      var bytesReceived = 0;

      // 4. Receive encrypted chunks until completion/cancel.
      while (true) {
        final sealed = await reader.readFrame();
        if (sealed == null) {
          throw StateError('Transfer interrupted before completion.');
        }
        final clear = await crypto.decrypt(sealed);
        if (clear.isEmpty) continue;

        final tag = clear[0];
        if (tag == kFrameDataChunk) {
          final header = ByteData.sublistView(clear);
          final idLen = header.getUint16(1, Endian.big);
          final itemId = utf8.decode(clear.sublist(3, 3 + idLen));
          final chunkIndex = header.getUint32(3 + idLen, Endian.big);
          final data = clear.sublist(7 + idLen);

          final textBuf = textBuffers[itemId];
          if (textBuf != null) {
            textBuf.add(data);
          } else {
            final entry = openPartFiles[itemId];
            if (entry == null) {
              throw FormatException('Chunk received for unknown item: $itemId');
            }
            await entry.raf.setPosition(chunkIndex * entry.chunkSize);
            await entry.raf.writeFrom(data);
            entry.completed.add(chunkIndex);
            final totalChunks = entry.item.sizeBytes == 0
                ? 0
                : (entry.item.sizeBytes + entry.chunkSize - 1) ~/
                    entry.chunkSize;
            await _checkpointStore.save(TransferCheckpoint(
              transferId: transferId,
              itemId: itemId,
              chunkSizeBytes: entry.chunkSize,
              totalChunks: totalChunks,
              completedChunkIndices: entry.completed,
              updatedAt: DateTime.now().toUtc(),
            ));
          }

          bytesReceived += data.length;
          final elapsedSec = stopwatch.elapsedMilliseconds / 1000.0;
          onProgress?.call(TransferProgress(
            transferId: transferId,
            status: TransferStatus.transferring,
            bytesTransferred: bytesReceived,
            totalBytes: offer.totalBytes,
            speedBytesPerSec: elapsedSec > 0 ? bytesReceived / elapsedSec : 0,
          ));
        } else if (tag == kFrameControlJson) {
          final msg =
              jsonDecode(utf8.decode(clear.sublist(1))) as Map<String, dynamic>;
          if (msg['type'] == 'cancel') {
            for (final entry in openPartFiles.values) {
              await entry.raf.close();
              if (await entry.part.exists()) await entry.part.delete();
            }
            openPartFiles.clear();
            onProgress?.call(TransferProgress(
              transferId: transferId,
              status: TransferStatus.cancelled,
              bytesTransferred: bytesReceived,
              totalBytes: offer.totalBytes,
            ));
            return;
          }
          if (msg['type'] == 'complete') {
            break;
          }
        }
      }

      // 5. Verify SHA-256 integrity of every received item before finalizing.
      onProgress?.call(TransferProgress(
        transferId: transferId,
        status: TransferStatus.verifying,
        bytesTransferred: bytesReceived,
        totalBytes: offer.totalBytes,
      ));

      final finalizedFiles = <String, File>{};
      final textMessages = <String, String>{};

      for (final item in items) {
        if (item.kind == TransferKind.text) {
          final bytes = textBuffers[item.id]!.takeBytes();
          final actual = hasher.sha256Bytes(bytes);
          if (actual != item.sha256Hex.toLowerCase()) {
            await sendControl({
              'type': 'complete_ack',
              'ok': false,
              'message': 'SHA-256 mismatch for text item ${item.name}.',
            });
            throw StateError('SHA-256 mismatch for text item ${item.name}.');
          }
          textMessages[item.id] = utf8.decode(bytes);
        } else {
          final entry = openPartFiles.remove(item.id)!;
          await entry.raf.flush();
          await entry.raf.close();
          final ok = await hasher.verifyFile(entry.part, item.sha256Hex);
          if (!ok) {
            await entry.part.delete();
            await _checkpointStore.delete(transferId, item.id);
            await sendControl({
              'type': 'complete_ack',
              'ok': false,
              'message': 'SHA-256 mismatch for ${item.name}.',
            });
            throw StateError('SHA-256 mismatch for ${item.name}.');
          }
          if (await entry.finalFile.exists()) {
            await entry.finalFile.delete();
          }
          final moved = await entry.part.rename(entry.finalFile.path);
          await _checkpointStore.delete(transferId, item.id);
          finalizedFiles[item.id] = moved;
        }
      }

      await sendControl({'type': 'complete_ack', 'ok': true});
      onProgress?.call(TransferProgress(
        transferId: transferId,
        status: TransferStatus.completed,
        bytesTransferred: offer.totalBytes,
        totalBytes: offer.totalBytes,
      ));
      onReceived(ReceivedTransferResult(
        transferId: transferId,
        files: finalizedFiles,
        textMessages: textMessages,
      ));
    } finally {
      for (final entry in openPartFiles.values) {
        await entry.raf.close();
      }
      await reader.dispose();
      await socket.close();
    }
  }
}
