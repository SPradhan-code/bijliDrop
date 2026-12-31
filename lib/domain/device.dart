/// Supported target platforms for BijliDrop peers.
enum DevicePlatform {
  android,
  ios,
  windows,
  unknown;

  static DevicePlatform fromName(String value) {
    return DevicePlatform.values.firstWhere(
      (p) => p.name == value.toLowerCase(),
      orElse: () => DevicePlatform.unknown,
    );
  }
}

/// Metadata describing a discovered or paired BijliDrop device.
class DeviceInfo {
  const DeviceInfo({
    required this.id,
    required this.name,
    required this.platform,
    this.host,
    this.port,
    this.lastSeen,
    this.isTrusted = false,
    this.isBlocked = false,
    this.isFavourite = false,
  });

  final String id;
  final String name;
  final DevicePlatform platform;
  final String? host;
  final int? port;
  final DateTime? lastSeen;
  final bool isTrusted;
  final bool isBlocked;
  final bool isFavourite;

  DeviceInfo copyWith({
    String? name,
    DevicePlatform? platform,
    String? host,
    int? port,
    DateTime? lastSeen,
    bool? isTrusted,
    bool? isBlocked,
    bool? isFavourite,
  }) {
    return DeviceInfo(
      id: id,
      name: name ?? this.name,
      platform: platform ?? this.platform,
      host: host ?? this.host,
      port: port ?? this.port,
      lastSeen: lastSeen ?? this.lastSeen,
      isTrusted: isTrusted ?? this.isTrusted,
      isBlocked: isBlocked ?? this.isBlocked,
      isFavourite: isFavourite ?? this.isFavourite,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'platform': platform.name,
        if (host != null) 'host': host,
        if (port != null) 'port': port,
        if (lastSeen != null) 'lastSeen': lastSeen!.toUtc().toIso8601String(),
        'isTrusted': isTrusted,
        'isBlocked': isBlocked,
        'isFavourite': isFavourite,
      };

  factory DeviceInfo.fromJson(Map<String, Object?> json) {
    final rawLastSeen = json['lastSeen'] as String?;
    return DeviceInfo(
      id: json['id']! as String,
      name: json['name']! as String,
      platform: DevicePlatform.fromName(
        (json['platform'] as String?) ?? 'unknown',
      ),
      host: json['host'] as String?,
      port: (json['port'] as num?)?.toInt(),
      lastSeen: rawLastSeen != null ? DateTime.tryParse(rawLastSeen) : null,
      isTrusted: (json['isTrusted'] as bool?) ?? false,
      isBlocked: (json['isBlocked'] as bool?) ?? false,
      isFavourite: (json['isFavourite'] as bool?) ?? false,
    );
  }
}
