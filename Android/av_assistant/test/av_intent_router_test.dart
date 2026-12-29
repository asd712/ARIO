import 'package:flutter_test/flutter_test.dart';
import 'package:av_assistant/services/av_intent_router.dart';

void main() {
  final router = AVIntentRouter();

  test('routes duplicate searches before general file searches', () {
    expect(router.classify('find duplicate files').kind,
        AVIntentKind.duplicateSearch);
  });

  test('routes file search requests', () {
    expect(router.classify('find PDF files').kind, AVIntentKind.fileSearch);
  });

  test('routes storage analysis and cleanup requests', () {
    expect(router.classify('show downloads').kind, AVIntentKind.storageBrowse);
    expect(router.classify('clean my downloads').kind,
        AVIntentKind.storageCleanup);
  });

  test('routes supported app launch requests with a target key', () {
    final intent = router.classify('open youtube');
    expect(intent.kind, AVIntentKind.launchApp);
    expect(intent.appKey, 'youtube');
  });

  test('routes common phone utilities and file manager launches', () {
    expect(router.classify('open calculator').appKey, 'calculator');
    expect(router.classify('open calendar').appKey, 'calendar');
    expect(router.classify('open clock').appKey, 'clock');
    expect(router.classify('open file manager').appKey, 'files');
  });

  test('keeps unknown requests in the general conversation route', () {
    expect(router.classify('tell me an interesting fact').kind,
        AVIntentKind.general);
  });

  test('normalizes Persian commands through the existing command engine', () {
    expect(
        router
            .classify(
                '\u{641}\u{627}\u{6cc}\u{644}\u{200c}\u{647}\u{627} \u{628}\u{632}\u{631}\u{6af} \u{631}\u{648} \u{67e}\u{6cc}\u{62f}\u{627} \u{6a9}\u{646}')
            .kind,
        AVIntentKind.largeFileSearch);
  });
}
