import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:bijlidrop/core/crypto/hasher.dart';
import 'package:bijlidrop/core/transfer/transfer_checkpoint_store.dart';
import 'package:bijlidrop/core/transfer/transfer_engine.dart';
import 'package:bijlidrop/domain/device.dart';
import 'package:bijlidrop/domain/pairing.dart';
import 'package:bijlidrop/domain/transfer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LanTransfer loopback end-to-end', () {
    late Directory tempRoot;
    late Directory sendDir;
    late Directory receiveDir;
    const hasher = FileHasher();

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('bijlidrop_xfer_');
      sendDir = await Directory('${tempRoot.path}${Platform.pathSeparator}send')
          .create();
      receiveDir =
          await Directory('${tempRoot.path}${Platform.pathSeparator}recv')
              .create();
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    PairingSession makeSession(int port, {String code = '123456'}) {
      return PairingSession(
        sessionId: 'loopback-session',
        code: code,
        deviceId: 'receiver-1',
        deviceName: 'Test Receiver',
        platform: DevicePlatform.windows,
        host: InternetAddress.loopbackIPv4.address,
        port: port,
        expiresAt: DateTime.now().add(const Duration(minutes: 5)),
      );
    }

    test('transfers multiple chunked files with SHA-256 verification',
        () async {
      final fileA = File('${sendDir.path}${Platform.pathSeparator}large.bin');
      final fileB = File('${sendDir.path}${Platform.pathSeparator}notes.txt');

      // 640 KiB pseudo-random binary payload across multiple 64 KiB chunks.
      final rng = Random(42);
      final bytesA = Uint8List.fromList(
        List.generate(640 * 1024, (_) => rng.nextInt(256)),
      );
      await fileA.writeAsBytes(bytesA);
      await fileB.writeAsString('BijliDrop multi-file verification payload.');

      final receivedCompleter = Completer<ReceivedTransferResult>();
      final checkpointStore = InMemoryCheckpointStore();
      final receiver = LanTransferReceiver(
        saveDirectory: receiveDir,
        checkpointStore: checkpointStore,
        onApproval: (offer) async => offer.items.length == 2,
      );

      final placeholderSession = makeSession(0);
      final boundPort = await receiver.start(
        session: placeholderSession,
        bindAddress: InternetAddress.loopbackIPv4,
        onReceived: receivedCompleter.complete,
      );
      addTearDown(receiver.stop);

      final session = makeSession(boundPort);
      final sender = LanTransferSender(chunkSizeBytes: 64 * 1024);
      final statuses = <TransferStatus>[];

      await sender.sendFiles(
        session: session,
        transferId: 'xfer-multi-1',
        senderName: 'Test Sender',
        files: [fileA, fileB],
        onProgress: (p) => statuses.add(p.status),
      );

      final result = await receivedCompleter.future.timeout(
        const Duration(seconds: 10),
      );
      expect(result.files.length, 2);

      final recvA = result.files['item-0']!;
      final recvB = result.files['item-1']!;
      expect(
        await hasher.sha256File(recvA),
        await hasher.sha256File(fileA),
      );
      expect(await recvB.readAsString(), await fileB.readAsString());
      expect(statuses, contains(TransferStatus.completed));
      // Checkpoints cleaned up after verified completion.
      expect(await checkpointStore.load('xfer-multi-1', 'item-0'), isNull);
    });

    test('transfers UTF-8 text payload', () async {
      final receivedCompleter = Completer<ReceivedTransferResult>();
      final receiver = LanTransferReceiver(
        saveDirectory: receiveDir,
        onApproval: (_) async => true,
      );
      final port = await receiver.start(
        session: makeSession(0),
        bindAddress: InternetAddress.loopbackIPv4,
        onReceived: receivedCompleter.complete,
      );
      addTearDown(receiver.stop);

      final sender = LanTransferSender();
      await sender.sendText(
        session: makeSession(port),
        transferId: 'xfer-text-1',
        senderName: 'Sender',
        text: 'Hello BijliDrop ⚡ 123456',
      );

      final result = await receivedCompleter.future.timeout(
        const Duration(seconds: 5),
      );
      expect(result.textMessages['text-0'], 'Hello BijliDrop ⚡ 123456');
    });

    test('respects receiver rejection and writes no files', () async {
      final file = File('${sendDir.path}${Platform.pathSeparator}secret.txt');
      await file.writeAsString('do not save');

      final receiver = LanTransferReceiver(
        saveDirectory: receiveDir,
        onApproval: (_) async => false,
      );
      final port = await receiver.start(
        session: makeSession(0),
        bindAddress: InternetAddress.loopbackIPv4,
        onReceived: (_) => fail('Rejected transfer must not complete.'),
      );
      addTearDown(receiver.stop);

      final statuses = <TransferStatus>[];
      await LanTransferSender().sendFiles(
        session: makeSession(port),
        transferId: 'xfer-reject-1',
        senderName: 'Sender',
        files: [file],
        onProgress: (p) => statuses.add(p.status),
      );

      expect(statuses, contains(TransferStatus.rejected));
      expect(await receiveDir.list().isEmpty, isTrue);
    });

    test('rejects mismatched 6-digit pairing code', () async {
      final receiver = LanTransferReceiver(
        saveDirectory: receiveDir,
        onApproval: (_) async => true,
      );
      final port = await receiver.start(
        session: makeSession(0, code: '111111'),
        bindAddress: InternetAddress.loopbackIPv4,
        onReceived: (_) => fail('Wrong pairing code must not succeed.'),
      );
      addTearDown(receiver.stop);

      expect(
        () => LanTransferSender().sendText(
          session: makeSession(port, code: '999999'),
          transferId: 'xfer-bad-code',
          senderName: 'Attacker',
          text: 'nope',
        ),
        throwsStateError,
      );
    });

    test('JsonFileCheckpointStore persists and deletes checkpoints atomically',
        () async {
      final store = JsonFileCheckpointStore(receiveDir);
      final checkpoint = TransferCheckpoint(
        transferId: 'xfer-chk',
        itemId: 'item-0',
        chunkSizeBytes: 65536,
        totalChunks: 4,
        completedChunkIndices: {0, 2},
        updatedAt: DateTime.utc(2026, 12, 31),
      );
      await store.save(checkpoint);

      final loaded = await store.load('xfer-chk', 'item-0');
      expect(loaded, isNotNull);
      expect(loaded!.completedChunkIndices, {0, 2});
      expect(loaded.totalChunks, 4);

      await store.delete('xfer-chk', 'item-0');
      expect(await store.load('xfer-chk', 'item-0'), isNull);
    });

    test('sanitizeFileName prevents path traversal', () {
      expect(sanitizeFileName('../../etc/passwd'), 'passwd');
      expect(sanitizeFileName(r'C:\Users\bob\file.zip'), 'file.zip');
      expect(sanitizeFileName('..'), 'bijlidrop_file');
    });
  });
}
