class FileSearchCriteria {
  const FileSearchCriteria(
      {this.name,
      this.extension,
      this.category,
      this.minBytes,
      this.maxBytes,
      this.olderThanDays,
      this.modifiedWithinDays});
  final String? name;
  final String? extension;
  final String? category;
  final int? minBytes;
  final int? maxBytes;
  final int? olderThanDays;
  final int? modifiedWithinDays;
}

class FileSearchEngine {
  static const int _mib = 1024 * 1024;
  static const int _gib = 1024 * _mib;

  bool isFileSearchCommand(String input) {
    final value = _normalize(input);
    final asks = _has(value, [
      'find',
      'search',
      'look for',
      'show',
      'list',
      'locate',
      '\u{67e}\u{6cc}\u{62f}\u{627}',
      '\u{67e}\u{6cc}\u{62f}\u{627} \u{6a9}\u{646}',
      '\u{628}\u{6af}\u{631}',
      '\u{646}\u{634}\u{648}\u{646}',
      '\u{646}\u{645}\u{627}\u{6cc}\u{634}',
      '\u{645}\u{646}\u{646}\u{647}',
      '\u{62c}\u{633}\u{62a}\u{62c}\u{648}'
    ]);
    final targets = _has(value, [
      'file',
      'files',
      'document',
      'documents',
      'pdf',
      'docx',
      'xlsx',
      'video',
      'videos',
      'photo',
      'photos',
      'image',
      'images',
      'audio',
      'music',
      '\u{641}\u{627}\u{6cc}\u{644}',
      '\u{641}\u{627}\u{6cc}\u{644}\u{200c}\u{647}\u{627}',
      '\u{645}\u{62f}\u{631}\u{6a9}',
      '\u{633}\u{646}\u{62f}',
      '\u{62a}\u{635}\u{648}\u{6cc}\u{631}',
      '\u{639}\u{6a9}\u{633}',
      '\u{648}\u{6cc}\u{62f}\u{626}\u{648}',
      '\u{645}\u{648}\u{633}\u{6cc}\u{642}'
    ]);
    return asks && targets;
  }

  FileSearchCriteria parse(String input) {
    final value = _normalize(input);
    String? extension;
    final extensionMatch = RegExp(
            r'(?:\.([a-z0-9]{2,8})\b|\b(pdf|docx|doc|xlsx|xls|pptx|txt|zip|mp3|mp4|jpg|jpeg|png)\b)')
        .firstMatch(value);
    if (extensionMatch != null) {
      extension = extensionMatch.group(1) ?? extensionMatch.group(2);
    }

    String? category;
    if (_has(value, [
      'video',
      'videos',
      '\u{648}\u{6cc}\u{62f}\u{626}\u{648}',
      '\u{641}\u{6cc}\u{644}\u{645}'
    ])) {
      category = 'videos';
    } else if (_has(value, [
      'photo',
      'photos',
      'image',
      'images',
      '\u{639}\u{6a9}\u{633}',
      '\u{62a}\u{635}\u{648}\u{6cc}\u{631}'
    ])) {
      category = 'photos';
    } else if (_has(value, [
      'audio',
      'music',
      '\u{645}\u{648}\u{633}\u{6cc}\u{642}',
      '\u{635}\u{648}\u{62a}'
    ])) {
      category = 'audio';
    } else if (_has(value, [
      'download',
      'downloads',
      '\u{62f}\u{627}\u{646}\u{644}\u{648}\u{62f}',
      '\u{62f}\u{631}\u{6cc}\u{627}\u{641}\u{62a}'
    ])) {
      category = 'downloads';
    }

    final sizeMatch = RegExp(
            r'(?:over|above|larger than|at least|greater than)\s*(\d+(?:\.\d+)?)\s*(kb|mb|gb)')
        .firstMatch(value);
    final underMatch = RegExp(
            r'(?:under|below|smaller than|less than|up to)\s*(\d+(?:\.\d+)?)\s*(kb|mb|gb)')
        .firstMatch(value);
    final asksForLarge = _has(value, [
      'large',
      'largest',
      'big files',
      '\u{628}\u{632}\u{631}\u{6af}',
      '\u{62d}\u{62c}\u{6cc}\u{645}'
    ]);
    final minBytes = sizeMatch == null
        ? (asksForLarge ? 100 * _mib : null)
        : _bytes(double.parse(sizeMatch.group(1)!), sizeMatch.group(2)!);
    final maxBytes = underMatch == null
        ? null
        : _bytes(double.parse(underMatch.group(1)!), underMatch.group(2)!);
    final ageMatch =
        RegExp(r'(?:older than|more than)\s*(\d+)\s*days?').firstMatch(value);
    final olderThanDays =
        ageMatch == null ? null : int.parse(ageMatch.group(1)!);
    final recentMatch = RegExp(
            r'(?:modified\s+)?(?:within|in|during)\s+(?:the\s+)?last\s+(\d+)\s+days?|(?:in\s+)?(\d+)\s+days?\s+(?:last|past)')
        .firstMatch(value);
    final modifiedWithinDays = recentMatch == null
        ? null
        : int.parse(recentMatch.group(1) ?? recentMatch.group(2)!);

    String? name;
    final namedMatch =
        RegExp(r'(?:named|called)\s+([a-z0-9 _.-]+)$').firstMatch(value);
    name = namedMatch?.group(1)?.trim();
    if (name == null) {
      const markers = [
        '\u{628}\u{647} \u{646}\u{627}\u{645}',
        '\u{628}\u{627} \u{646}\u{627}\u{645}',
        '\u{646}\u{627}\u{645}'
      ];
      const endings = [
        ' \u{631}\u{627} \u{67e}\u{6cc}\u{62f}\u{627} \u{6a9}\u{646}',
        ' \u{631}\u{648} \u{67e}\u{6cc}\u{62f}\u{627} \u{6a9}\u{646}',
        ' \u{67e}\u{6cc}\u{62f}\u{627} \u{6a9}\u{646}',
        ' \u{646}\u{634}\u{627}\u{646} \u{628}\u{62f}\u{647}',
        ' \u{62c}\u{633}\u{62a}\u{62c}\u{648} \u{6a9}\u{646}'
      ];
      for (final marker in markers) {
        final markerIndex = value.indexOf(marker);
        if (markerIndex < 0) continue;
        var candidate = value.substring(markerIndex + marker.length).trim();
        for (final ending in endings) {
          if (candidate.endsWith(ending)) {
            candidate =
                candidate.substring(0, candidate.length - ending.length).trim();
          }
        }
        if (candidate.isNotEmpty) name = candidate;
        break;
      }
    }

    return FileSearchCriteria(
      name: name?.isEmpty == true ? null : name,
      extension: extension,
      category: category,
      minBytes: minBytes,
      maxBytes: maxBytes,
      olderThanDays: olderThanDays,
      modifiedWithinDays: modifiedWithinDays,
    );
  }

  List<Map<String, dynamic>> filter(
      List<Map<String, dynamic>> files, FileSearchCriteria criteria,
      {DateTime? now}) {
    final current = now ?? DateTime.now();
    return files.where((file) {
      final name = (file['name'] ?? '').toString().toLowerCase();
      final category = (file['category'] ?? 'other').toString();
      final size = (file['size'] as num?)?.toInt() ?? 0;
      final modified = (file['modifiedAtMillis'] as num?)?.toInt() ?? 0;
      if (criteria.name != null && !name.contains(criteria.name!.toLowerCase())) {
        return false;
      }
      if (criteria.extension != null &&
          !name.endsWith('.${criteria.extension}')) {
        return false;
      }
      if (criteria.category != null && category != criteria.category) {
        return false;
      }
      if (criteria.minBytes != null && size < criteria.minBytes!) return false;
      if (criteria.maxBytes != null && size > criteria.maxBytes!) return false;
      if (criteria.olderThanDays != null) {
        if (modified <= 0) return false;
        final age = current
            .difference(DateTime.fromMillisecondsSinceEpoch(modified))
            .inDays;
        if (age < criteria.olderThanDays!) return false;
      }
      if (criteria.modifiedWithinDays != null) {
        if (modified <= 0 || modified > current.millisecondsSinceEpoch) {
          return false;
        }
        final age = current
            .difference(DateTime.fromMillisecondsSinceEpoch(modified))
            .inDays;
        if (age > criteria.modifiedWithinDays!) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => ((b['size'] as num?)?.toInt() ?? 0)
          .compareTo((a['size'] as num?)?.toInt() ?? 0));
  }

  int _bytes(double amount, String unit) {
    final factor =
        switch (unit) { 'kb' => 1024, 'mb' => _mib, 'gb' => _gib, _ => 1 };
    return (amount * factor).round();
  }

  String _normalize(String value) {
    var normalized = value
        .trim()
        .toLowerCase()
        .replaceAll('\u{64a}', '\u{6cc}')
        .replaceAll('\u{643}', '\u{6a9}')
        .replaceAll('\u{628}\u{632}\u{631}\u{6af}\u{62a}\u{631} \u{627}\u{632}',
            'larger than')
        .replaceAll(
            '\u{628}\u{6cc}\u{634}\u{62a}\u{631} \u{627}\u{632}', 'larger than')
        .replaceAll('\u{6a9}\u{645}\u{62a}\u{631} \u{627}\u{632}', 'under')
        .replaceAll('\u{6a9}\u{645}\u{62a}\u{631}', 'under')
        .replaceAll('\u{645}\u{6af}\u{627}\u{628}\u{627}\u{6cc}\u{62a}', 'mb')
        .replaceAll(
            '\u{6af}\u{6cc}\u{6af}\u{627}\u{628}\u{627}\u{6cc}\u{62a}', 'gb')
        .replaceAll(
            '\u{6a9}\u{6cc}\u{644}\u{648}\u{628}\u{627}\u{6cc}\u{62a}', 'kb')
        .replaceAll(
            '\u{642}\u{62f}\u{6cc}\u{645}\u{6cc} \u{62a}\u{631} \u{627}\u{632}',
            'older than')
        .replaceAll('\u{62f}\u{631}', 'in')
        .replaceAll('\u{6af}\u{630}\u{634}\u{62a}\u{647}', 'last')
        .replaceAll('\u{627}\u{62e}\u{6cc}\u{631}', 'last')
        .replaceAll('\u{631}\u{648}\u{632}', 'days');
    const persian =
        '\u{6f0}\u{6f1}\u{6f2}\u{6f3}\u{6f4}\u{6f5}\u{6f6}\u{6f7}\u{6f8}\u{6f9}';
    const arabic =
        '\u{660}\u{661}\u{662}\u{663}\u{664}\u{665}\u{666}\u{667}\u{668}\u{669}';
    for (var i = 0; i < 10; i++) {
      normalized =
          normalized.replaceAll(persian[i], '$i').replaceAll(arabic[i], '$i');
    }
    return normalized.replaceAll(RegExp(r'\s+'), ' ');
  }

  bool _has(String value, List<String> terms) => terms.any(value.contains);
}
