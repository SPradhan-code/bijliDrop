import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

/// Reads length-prefixed binary frames (`uint32 BE length + payload`) from a
/// byte stream without losing bytes when multiple frames arrive together or
/// split across TCP packets.
class FrameReader {
  FrameReader(
    Stream<Uint8List> stream, {
    this.maxFrameBytes = 16 * 1024 * 1024, // 16 MiB safety bound
  }) {
    _sub = stream.listen(
      _onData,
      onError: _onError,
      onDone: _onDone,
      cancelOnError: true,
    );
  }

  final int maxFrameBytes;
  late final StreamSubscription<Uint8List> _sub;

  final ListQueue<int> _buffer = ListQueue<int>();
  final ListQueue<Completer<Uint8List?>> _waiters = ListQueue();
  Object? _error;
  bool _done = false;

  void _onData(Uint8List chunk) {
    _buffer.addAll(chunk);
    _drain();
  }

  void _onError(Object error, StackTrace stackTrace) {
    _error = error;
    while (_waiters.isNotEmpty) {
      _waiters.removeFirst().completeError(error, stackTrace);
    }
  }

  void _onDone() {
    _done = true;
    _drain();
    while (_waiters.isNotEmpty) {
      _waiters.removeFirst().complete(null);
    }
  }

  Uint8List? _tryReadFrame() {
    if (_buffer.length < 4) return null;
    final it = _buffer.iterator;
    it.moveNext();
    final b0 = it.current;
    it.moveNext();
    final b1 = it.current;
    it.moveNext();
    final b2 = it.current;
    it.moveNext();
    final b3 = it.current;
    final length = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3;

    if (length < 0 || length > maxFrameBytes) {
      throw FormatException('Invalid frame length: $length bytes.');
    }
    if (_buffer.length < 4 + length) return null;

    for (var i = 0; i < 4; i++) {
      _buffer.removeFirst();
    }
    final payload = Uint8List(length);
    for (var i = 0; i < length; i++) {
      payload[i] = _buffer.removeFirst();
    }
    return payload;
  }

  void _drain() {
    while (_waiters.isNotEmpty) {
      final Uint8List? frame;
      try {
        frame = _tryReadFrame();
      } catch (err, st) {
        _error = err;
        while (_waiters.isNotEmpty) {
          _waiters.removeFirst().completeError(err, st);
        }
        unawaited(_sub.cancel());
        return;
      }
      if (frame == null) break;
      _waiters.removeFirst().complete(frame);
    }
  }

  /// Reads the next complete frame, or returns `null` when the stream closes
  /// cleanly before another frame starts.
  Future<Uint8List?> readFrame() {
    if (_error != null) return Future.error(_error!);
    final Uint8List? frame;
    try {
      frame = _tryReadFrame();
    } catch (err, st) {
      _error = err;
      return Future.error(err, st);
    }
    if (frame != null) return Future.value(frame);
    if (_done) return Future.value(null);

    final completer = Completer<Uint8List?>();
    _waiters.add(completer);
    return completer.future;
  }

  Future<void> dispose() => _sub.cancel();
}

/// Encodes [payload] with a 4-byte big-endian length prefix.
Uint8List encodeFrame(List<int> payload) {
  final out = Uint8List(4 + payload.length);
  final view = ByteData.sublistView(out);
  view.setUint32(0, payload.length, Endian.big);
  out.setRange(4, out.length, payload);
  return out;
}
