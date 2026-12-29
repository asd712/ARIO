import 'package:flutter_test/flutter_test.dart';
import 'package:av_assistant/services/local_command_engine.dart';

void main() {
  final engine = LocalCommandEngine();

  test('answers greetings locally in Persian', () {
    expect(engine.reply('\u{633}\u{644}\u{627}\u{645}'), contains('\u{633}\u{644}\u{627}\u{645}'));
  });

  test('answers time requests without network access', () {
    expect(engine.reply('\u{633}\u{627}\u{639}\u{62a} \u{686}\u{646}\u{62f} \u{627}\u{633}\u{62a}\u{61f}'), matches(RegExp(r'\d{2}:\d{2}')));
  });

  test('clearly reports Windows connection is not implemented yet', () {
    expect(engine.reply('\u{648}\u{6cc}\u{646}\u{62f}\u{648}\u{632}'), contains('\u{627}\u{62a}\u{635}\u{627}\u{644}'));
  });

  test('maps supported app names to launch keys', () {
    expect(engine.appKeyForCommand('open chrome'), 'chrome');
    expect(engine.appKeyForCommand('open youtube'), 'youtube');
    expect(engine.appKeyForCommand('open whatsapp'), 'whatsapp');
    expect(engine.appKeyForCommand('unknown application'), isNull);
  });

  test('recognizes duplicate file search commands', () {
    expect(engine.isDuplicateSearchCommand('find duplicate files'), isTrue);
    expect(engine.isDuplicateSearchCommand('scan duplicates'), isTrue);
    expect(engine.isDuplicateSearchCommand('hello'), isFalse);
  });

  test('recognizes large file search commands', () {
    expect(engine.isLargeFileSearchCommand('find large files'), isTrue);
    expect(engine.isLargeFileSearchCommand('show the largest downloads'), isTrue);
    expect(engine.isLargeFileSearchCommand('\u{641}\u{627}\u{6cc}\u{644}\u{200c}\u{647}\u{627}\u{6cc} \u{628}\u{632}\u{631}\u{6af} \u{631}\u{648} \u{67e}\u{6cc}\u{62f}\u{627} \u{6a9}\u{646}'), isTrue);
    expect(engine.isLargeFileSearchCommand('hello'), isFalse);
  });

  test('recognizes storage browsing and capacity questions', () {
    expect(engine.isStorageBrowseCommand('show downloads'), isTrue);
    expect(engine.isStorageBrowseCommand('how much free space do I have'), isTrue);
    expect(engine.isStorageBrowseCommand("show me what's taking up space"), isTrue);
    expect(engine.isStorageBrowseCommand('check what is using space before cleanup'), isTrue);
    expect(engine.isStorageBrowseCommand('\u{627}\u{648}\u{644} \u{628}\u{628}\u{6cc}\u{646} \u{686}\u{647} \u{686}\u{6cc}\u{632}\u{647}\u{627}\u{6cc}\u{6cc} \u{62c}\u{627} \u{6af}\u{631}\u{641}\u{62a}\u{647} \u{628}\u{639}\u{62f} \u{67e}\u{627}\u{6a9} \u{6a9}\u{646}'), isTrue);
    expect(engine.isStorageBrowseCommand('hello'), isFalse);
    expect(engine.isStorageBrowseCommand('delete downloaded files'), isFalse);
    expect(engine.isStorageBrowseCommand('\u{641}\u{627}\u{6cc}\u{644}\u{200c}\u{647}\u{627} \u{631}\u{648} \u{646}\u{634}\u{648}\u{646} \u{628}\u{62f}\u{647}'), isTrue);
  });

  test('recognizes storage cleanup requests', () {
    expect(engine.isStorageCleanupCommand('my phone storage is full, fix it'), isTrue);
    expect(engine.isStorageCleanupCommand('hello'), isFalse);
    expect(engine.isStorageCleanupCommand('my phone has no space'), isTrue);
    expect(engine.isStorageCleanupCommand('clean my downloads'), isTrue);
    expect(engine.isStorageCleanupCommand('delete downloaded files'), isTrue);
    expect(engine.isStorageCleanupCommand('\u{67e}\u{627}\u{6a9}\u{633}\u{627}\u{632}\u{6cc} \u{641}\u{627}\u{6cc}\u{644}\u{200c}\u{647}\u{627}\u{6cc} \u{62f}\u{627}\u{646}\u{644}\u{648}\u{62f}\u{6cc}'), isTrue);
    expect(engine.isStorageCleanupCommand('\u{62d}\u{627}\u{641}\u{638}\u{647} \u{6af}\u{648}\u{634}\u{6cc} \u{67e}\u{631} \u{634}\u{62f}\u{647}'), isTrue);
    expect(engine.isStorageCleanupCommand('\u{6af}\u{648}\u{634}\u{6cc}\u{645} \u{62c}\u{627} \u{646}\u{62f}\u{627}\u{631}\u{647}'), isTrue);
  });

  test('recognizes Eitaa downloads cleanup commands', () {
    expect(engine.isEitaaCleanupCommand('delete eitaa downloads'), isTrue);
    expect(engine.isEitaaCleanupCommand('open eitaa'), isFalse);
    expect(engine.isEitaaCleanupCommand('delete eitaa videos'), isTrue);
  });
}
