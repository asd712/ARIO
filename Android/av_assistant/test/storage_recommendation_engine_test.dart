import 'package:flutter_test/flutter_test.dart';
import 'package:av_assistant/services/storage_recommendation_engine.dart';

void main() {
  Map<String, dynamic> file(String category, int size, String id) => {
    'category': category,
    'size': size,
    'uri': 'content://media/$id',
    'name': '$id.bin',
    'modifiedAtMillis': DateTime.now().millisecondsSinceEpoch,
  };

  test('recommends only large review candidates by category thresholds', () {
    final mib = StorageRecommendationEngine.mib;
    final result = StorageRecommendationEngine.analyze([
      file('videos', 250 * mib, 'video'),
      file('downloads', 100 * mib, 'download'),
      file('audio', 150 * mib, 'audio'),
      file('other', 200 * mib, 'other'),
      file('photos', 900 * mib, 'photo'),
      file('videos', 249 * mib, 'small-video'),
    ]);

    expect(result.map((item) => item.reasonKey).toSet(), {
      'large_video', 'large_download', 'large_audio', 'large_other',
    });
    expect(result.first.sizeBytes, 250 * mib);
  });

  test('does not recommend missing URI, zero size, or unknown category', () {
    final mib = StorageRecommendationEngine.mib;
    final result = StorageRecommendationEngine.analyze([
      {'category': 'videos', 'size': 300 * mib},
      file('unknown', 500 * mib, 'unknown'),
      file('videos', 0, 'empty'),
    ]);
    expect(result, isEmpty);
  });

  test('flags downloads older than 180 days but not recent or unknown dates', () {
    final now = DateTime.now().millisecondsSinceEpoch;
    final day = const Duration(days: 1).inMilliseconds;
    final result = StorageRecommendationEngine.analyze([
      {...file('downloads', 2 * StorageRecommendationEngine.mib, 'old'), 'modifiedAtMillis': now - 181 * day},
      {...file('downloads', 2 * StorageRecommendationEngine.mib, 'recent'), 'modifiedAtMillis': now - 179 * day},
      {...file('downloads', 2 * StorageRecommendationEngine.mib, 'unknown-date'), 'modifiedAtMillis': 0},
    ]);
    expect(result.map((item) => item.uri), ['content://media/old']);
    expect(result.single.reasonKey, 'stale_download');
  });

  test('returns candidates largest first', () {
    final mib = StorageRecommendationEngine.mib;
    final result = StorageRecommendationEngine.analyze([
      file('downloads', 120 * mib, 'a'),
      file('videos', 400 * mib, 'b'),
      file('other', 250 * mib, 'c'),
    ]);
    expect(result.map((item) => item.sizeBytes).toList(), [
      400 * mib, 250 * mib, 120 * mib,
    ]);
  });
}
