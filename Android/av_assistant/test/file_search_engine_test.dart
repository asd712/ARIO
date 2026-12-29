import 'package:flutter_test/flutter_test.dart';
import 'package:av_assistant/services/file_search_engine.dart';

void main() {
  final engine = FileSearchEngine();

  Map<String, dynamic> file(String name, String category, int size,
          {int modified = 0}) =>
      {
        'name': name,
        'category': category,
        'size': size,
        'modifiedAtMillis': modified,
      };

  test('recognizes English and Persian file search commands', () {
    expect(engine.isFileSearchCommand('find pdf files'), isTrue);
    expect(engine.isFileSearchCommand('show videos'), isTrue);
    expect(
        engine.isFileSearchCommand(
            '\u{641}\u{627}\u{6cc}\u{644}\u{200c}\u{647}\u{627} \u{631}\u{648} \u{67e}\u{6cc}\u{62f}\u{627} \u{6a9}\u{646}'),
        isTrue);
    expect(engine.isFileSearchCommand('hello'), isFalse);
  });

  test('parses extension, category and size bounds', () {
    final criteria = engine.parse('find .pdf files over 5 MB under 20 MB');
    expect(criteria.extension, 'pdf');
    expect(criteria.minBytes, 5 * 1024 * 1024);
    expect(criteria.maxBytes, 20 * 1024 * 1024);
    expect(engine.parse('find large files').minBytes, 100 * 1024 * 1024);
  });

  test('parses English and Persian file names', () {
    expect(
        engine.parse('find files named annual report').name, 'annual report');
    expect(
        engine
            .parse(
                '\u{641}\u{627}\u{6cc}\u{644} \u{628}\u{627} \u{646}\u{627}\u{645} \u{6af}\u{632}\u{627}\u{631}\u{634} \u{631}\u{627} \u{67e}\u{6cc}\u{62f}\u{627} \u{6a9}\u{646}')
            .name,
        '\u{6af}\u{632}\u{627}\u{631}\u{634}');
  });

  test('parses Persian numerals and size units', () {
    final criteria = engine.parse(
        'find pdf files larger than \u{6f5} \u{645}\u{6af}\u{627}\u{628}\u{627}\u{6cc}\u{62a}');
    expect(criteria.extension, 'pdf');
    expect(criteria.minBytes, 5 * 1024 * 1024);
  });

  test('parses and applies a recent-modification window with compound filters',
      () {
    final criteria = engine
        .parse('find pdf files over 20 MB modified within the last 90 days');
    expect(criteria.extension, 'pdf');
    expect(criteria.minBytes, 20 * 1024 * 1024);
    expect(criteria.modifiedWithinDays, 90);
    final persianCriteria = engine.parse(
        '\u{67e}\u{6cc}\u{62f}\u{627} \u{6a9}\u{646} \u{641}\u{627}\u{6cc}\u{644}\u{200c}\u{647}\u{627} pdf \u{628}\u{632}\u{631}\u{6af}\u{62a}\u{631} \u{627}\u{632} 20 mb \u{62f}\u{631} 90 \u{631}\u{648}\u{632} \u{6af}\u{630}\u{634}\u{62a}\u{647}');
    expect(persianCriteria.modifiedWithinDays, 90);
    expect(persianCriteria.minBytes, 20 * 1024 * 1024);

    final now = DateTime(2026, 11, 20, 12);
    final files = [
      file('recent-large.pdf', 'downloads', 25 * 1024 * 1024,
          modified:
              now.subtract(const Duration(days: 30)).millisecondsSinceEpoch),
      file('old-large.pdf', 'downloads', 30 * 1024 * 1024,
          modified:
              now.subtract(const Duration(days: 120)).millisecondsSinceEpoch),
      file('recent-small.pdf', 'downloads', 5 * 1024 * 1024,
          modified:
              now.subtract(const Duration(days: 10)).millisecondsSinceEpoch),
      file('recent-large.mp4', 'videos', 40 * 1024 * 1024,
          modified:
              now.subtract(const Duration(days: 5)).millisecondsSinceEpoch),
    ];
    final result = engine.filter(files, criteria, now: now);
    expect(result.map((item) => item['name']), ['recent-large.pdf']);
  });

  test('filters by category, extension, size and age', () {
    final now = DateTime(2026, 11, 20);
    final files = [
      file('report.pdf', 'downloads', 8 * 1024 * 1024,
          modified:
              now.subtract(const Duration(days: 200)).millisecondsSinceEpoch),
      file('clip.mp4', 'videos', 30 * 1024 * 1024,
          modified:
              now.subtract(const Duration(days: 250)).millisecondsSinceEpoch),
      file('notes.pdf', 'downloads', 2 * 1024 * 1024,
          modified:
              now.subtract(const Duration(days: 20)).millisecondsSinceEpoch),
    ];
    final criteria = FileSearchCriteria(
      extension: 'pdf',
      category: 'downloads',
      minBytes: 5 * 1024 * 1024,
      olderThanDays: 180,
    );
    final result = engine.filter(files, criteria, now: now);
    expect(result.map((item) => item['name']), ['report.pdf']);
  });
}
