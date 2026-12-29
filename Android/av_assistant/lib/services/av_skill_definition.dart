import 'dart:convert';

class AVSkillDefinition {
  const AVSkillDefinition({
    required this.id,
    required this.aliases,
    required this.intentKind,
    this.appKey,
    this.version = 1,
    this.createdAt,
    this.expiresAt,
    this.validated = false,
  });

  final String id;
  final List<String> aliases;
  final String intentKind;
  final String? appKey;
  final int version;
  final DateTime? createdAt;
  final DateTime? expiresAt;
  final bool validated;

  static const supportedIntentKinds = <String>{
    'launchApp',
    'fileSearch',
    'largeFileSearch',
    'storageBrowse',
  };

  static const supportedAppKeys = <String>{
    'instagram',
    'chrome',
    'camera',
    'settings',
    'phone',
    'messages',
    'maps',
    'youtube',
    'whatsapp',
  };

  bool get isExpired =>
      expiresAt != null && !expiresAt!.isAfter(DateTime.now());

  void validateForStorage() {
    if (!validated) {
      throw ArgumentError('Only validated skills can be cached.');
    }
    if (id.trim().isEmpty || id.length > 100) {
      throw ArgumentError.value(id, 'id');
    }
    if (version != 1) {
      throw ArgumentError.value(version, 'version');
    }
    if (!supportedIntentKinds.contains(intentKind)) {
      throw ArgumentError.value(intentKind, 'intentKind');
    }
    if (aliases.isEmpty || aliases.length > 12) {
      throw ArgumentError.value(aliases, 'aliases');
    }
    if (intentKind == 'launchApp') {
      if (appKey == null || !supportedAppKeys.contains(appKey)) {
        throw ArgumentError.value(appKey, 'appKey');
      }
    } else if (appKey != null) {
      throw ArgumentError('appKey is only valid for launchApp skills.');
    }
    final normalized = aliases.map(normalizeAlias).toSet();
    if (normalized.any((alias) => alias.length < 2 || alias.length > 120)) {
      throw ArgumentError.value(aliases, 'aliases');
    }
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'aliases': aliases,
        'intentKind': intentKind,
        'appKey': appKey,
        'version': version,
        'createdAt': createdAt?.toUtc().toIso8601String(),
        'expiresAt': expiresAt?.toUtc().toIso8601String(),
        'validated': validated,
      };

  factory AVSkillDefinition.fromJson(Map<String, Object?> json) {
    DateTime? parseDate(Object? value) =>
        value is String ? DateTime.tryParse(value) : null;
    return AVSkillDefinition(
      id: json['id'] as String,
      aliases: (json['aliases'] as List).whereType<String>().toList(),
      intentKind: json['intentKind'] as String,
      appKey: json['appKey'] as String?,
      version: json['version'] as int? ?? 1,
      createdAt: parseDate(json['createdAt']),
      expiresAt: parseDate(json['expiresAt']),
      validated: json['validated'] == true,
    );
  }

  static String normalizeAlias(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(
          String.fromCharCode(0x064a),
          String.fromCharCode(0x06cc),
        )
        .replaceAll(
          String.fromCharCode(0x0643),
          String.fromCharCode(0x06a9),
        )
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
        .replaceAll(RegExp(r'[^a-z0-9\u0600-\u06FF]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String encodeList(List<AVSkillDefinition> skills) =>
      jsonEncode(skills.map((skill) => skill.toJson()).toList());
}
