/// Direction of a transfer from the local device's perspective.
enum TransferDirection { send, receive }

/// Kind of payload carried in a transfer item.
enum TransferKind { file, folder, text }

/// Lifecycle state of a BijliDrop transfer.
enum TransferStatus {
  pendingApproval,
  queued,
  transferring,
  paused,
  verifying,
  completed,
  failed,
  cancelled,
  rejected,
}

/// Describes a single file, folder entry, or text item inside a transfer.
class TransferItem {
  const TransferItem({
    required this.id,
    required this.name,
    required this.sizeBytes,
    required this.sha256Hex,
    required this.kind,
    this.relativePath,
    this.mimeType,
  });

  final String id;
  final String name;
  final int sizeBytes;
  final String sha256Hex;
  final TransferKind kind;
  final String? relativePath;
  final String? mimeType;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'sizeBytes': sizeBytes,
        'sha256Hex': sha256Hex,
        'kind': kind.name,
        if (relativePath != null) 'relativePath': relativePath,
        if (mimeType != null) 'mimeType': mimeType,
      };

  factory TransferItem.fromJson(Map<String, Object?> json) {
    final size = (json['sizeBytes'] as num?)?.toInt();
    final sha = json['sha256Hex'] as String?;
    final id = json['id'] as String?;
    final name = json['name'] as String?;
    if (size == null || size < 0 || sha == null || id == null || name == null) {
      throw const FormatException('Invalid TransferItem payload.');
    }
    return TransferItem(
      id: id,
      name: name,
      sizeBytes: size,
      sha256Hex: sha,
      kind: TransferKind.values.firstWhere(
        (k) => k.name == json['kind'],
        orElse: () => TransferKind.file,
      ),
      relativePath: json['relativePath'] as String?,
      mimeType: json['mimeType'] as String?,
    );
  }
}

/// Live progress snapshot emitted during a transfer.
class TransferProgress {
  const TransferProgress({
    required this.transferId,
    required this.status,
    required this.bytesTransferred,
    required this.totalBytes,
    this.speedBytesPerSec = 0,
    this.currentItemName,
    this.errorMessage,
  });

  final String transferId;
  final TransferStatus status;
  final int bytesTransferred;
  final int totalBytes;
  final double speedBytesPerSec;
  final String? currentItemName;
  final String? errorMessage;

  double get fraction {
    if (totalBytes <= 0) return status == TransferStatus.completed ? 1.0 : 0.0;
    final raw = bytesTransferred / totalBytes;
    if (raw < 0) return 0.0;
    if (raw > 1) return 1.0;
    return raw;
  }

  double? get etaSeconds {
    if (speedBytesPerSec <= 0 || bytesTransferred >= totalBytes) return null;
    return (totalBytes - bytesTransferred) / speedBytesPerSec;
  }
}

/// Persisted chunk bitmap enabling resume after interruption or restart.
class TransferCheckpoint {
  const TransferCheckpoint({
    required this.transferId,
    required this.itemId,
    required this.chunkSizeBytes,
    required this.totalChunks,
    required this.completedChunkIndices,
    required this.updatedAt,
  });

  final String transferId;
  final String itemId;
  final int chunkSizeBytes;
  final int totalChunks;
  final Set<int> completedChunkIndices;
  final DateTime updatedAt;

  bool get isComplete =>
      totalChunks == 0 || completedChunkIndices.length >= totalChunks;

  Map<String, Object?> toJson() => {
        'transferId': transferId,
        'itemId': itemId,
        'chunkSizeBytes': chunkSizeBytes,
        'totalChunks': totalChunks,
        'completedChunkIndices': completedChunkIndices.toList()..sort(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  factory TransferCheckpoint.fromJson(Map<String, Object?> json) {
    final rawIndices = json['completedChunkIndices'];
    final indices = <int>{};
    if (rawIndices is List) {
      for (final entry in rawIndices) {
        if (entry is int) indices.add(entry);
      }
    }
    return TransferCheckpoint(
      transferId: json['transferId']! as String,
      itemId: json['itemId']! as String,
      chunkSizeBytes: (json['chunkSizeBytes']! as num).toInt(),
      totalChunks: (json['totalChunks']! as num).toInt(),
      completedChunkIndices: indices,
      updatedAt: DateTime.parse(json['updatedAt']! as String),
    );
  }
}
