class StorageReviewCandidate {
  const StorageReviewCandidate({
    required this.file,
    required this.reasonKey,
  });

  final Map<String, dynamic> file;
  final String reasonKey;

  int get sizeBytes => (file['size'] as num?)?.toInt() ?? 0;
  String get uri => file['uri']?.toString() ?? '';
}

class StorageRecommendationEngine {
  static const int mib = 1024 * 1024;
  static const int staleDownloadAgeDays = 180;

  static List<StorageReviewCandidate> analyze(
    List<Map<String, dynamic>> files,
  ) {
    final candidates = <StorageReviewCandidate>[];
    for (final file in files) {
      final size = (file['size'] as num?)?.toInt() ?? 0;
      final category = file['category']?.toString() ?? '';
      String? reason;
      final modifiedAtMillis = (file['modifiedAtMillis'] as num?)?.toInt() ?? 0;
      final ageMillis =
          DateTime.now().millisecondsSinceEpoch - modifiedAtMillis;
      final staleThreshold =
          Duration(days: staleDownloadAgeDays).inMilliseconds;
      final path =
          (file['path'] ?? '').toString().replaceAll('\\', '/').toLowerCase();
      final name = (file['name'] ?? '').toString().toLowerCase();
      final temporaryLocation =
          RegExp(r'(^|/)(cache|temp|tmp)(/|$)').hasMatch(path);
      final temporaryExtension =
          RegExp(r'\.(tmp|temp|part|crdownload)$').hasMatch(name);
      final oldEnoughForCleanup = modifiedAtMillis > 0 &&
          ageMillis >= const Duration(days: 2).inMilliseconds;
      if ((temporaryLocation || temporaryExtension) && oldEnoughForCleanup) {
        reason = 'temporary_file';
      } else if (category == 'downloads' &&
          modifiedAtMillis > 0 &&
          ageMillis >= staleThreshold) {
        reason = 'stale_download';
      } else if (category == 'videos' && size >= 250 * mib) {
        reason = 'large_video';
      } else if (category == 'downloads' && size >= 100 * mib) {
        reason = 'large_download';
      } else if (category == 'audio' && size >= 150 * mib) {
        reason = 'large_audio';
      } else if (category == 'other' && size >= 200 * mib) {
        reason = 'large_other';
      }
      if (reason != null && (file['uri']?.toString().isNotEmpty ?? false)) {
        candidates.add(StorageReviewCandidate(file: file, reasonKey: reason));
      }
    }
    candidates.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
    return candidates;
  }
}
