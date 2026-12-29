class LocalCommandEngine {
  String reply(String input) {
    final command = _normalize(input);
    if (command.isEmpty) {
      return '\u{644}\u{637}\u{641}\u{627}\u{64b} \u{6cc}\u{6a9} \u{641}\u{631}\u{645}\u{627}\u{646} \u{6cc}\u{627} \u{67e}\u{631}\u{633}\u{634} \u{628}\u{646}\u{648}\u{6cc}\u{633}.';
    }
    if (_has(command, [
      '\u{633}\u{644}\u{627}\u{645}',
      '\u{62f}\u{631}\u{648}\u{62f}',
      '\u{635}\u{628}\u{62d} \u{628}\u{62e}\u{6cc}\u{631}',
      '\u{639}\u{635}\u{631} \u{628}\u{62e}\u{6cc}\u{631}'
    ])) {
      return '\u{633}\u{644}\u{627}\u{645}! \u{622}\u{645}\u{627}\u{62f}\u{647}\u{200c}\u{627}\u{645}. \u{686}\u{647} \u{6a9}\u{627}\u{631}\u{6cc} \u{645}\u{6cc}\u{200c}\u{62a}\u{648}\u{627}\u{646}\u{645} \u{627}\u{646}\u{62c}\u{627}\u{645} \u{628}\u{62f}\u{647}\u{645}\u{61f}';
    }
    if (_has(command, [
      '\u{633}\u{627}\u{639}\u{62a} \u{686}\u{646}\u{62f}\u{647}',
      '\u{633}\u{627}\u{639}\u{62a}',
      'time'
    ])) {
      final now = DateTime.now();
      final time =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      return '\u{633}\u{627}\u{639}\u{62a} \u{645}\u{62d}\u{644}\u{6cc} \u{6af}\u{648}\u{634}\u{6cc} $time \u{627}\u{633}\u{62a}.';
    }
    if (_has(command, [
      '\u{627}\u{645}\u{631}\u{648}\u{632} \u{686}\u{646}\u{62f}\u{645}\u{647}',
      '\u{62a}\u{627}\u{631}\u{6cc}\u{62e}',
      'date'
    ])) {
      final now = DateTime.now();
      return '\u{62a}\u{627}\u{631}\u{6cc}\u{62e} \u{645}\u{6cc}\u{644}\u{627}\u{62f}\u{6cc} \u{62f}\u{633}\u{62a}\u{6af}\u{627}\u{647} ${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} \u{627}\u{633}\u{62a}.';
    }
    if (_has(command, [
      '\u{6a9}\u{645}\u{6a9}',
      '\u{631}\u{627}\u{647}\u{646}\u{645}\u{627}',
      '\u{686}\u{647} \u{6a9}\u{627}\u{631}\u{647}\u{627}\u{6cc}\u{6cc}',
      'help'
    ])) {
      return '\u{641}\u{639}\u{644}\u{627}\u{64b} \u{645}\u{6cc}\u{200c}\u{62a}\u{648}\u{627}\u{646}\u{645} \u{6af}\u{641}\u{62a}\u{627}\u{631} \u{641}\u{627}\u{631}\u{633}\u{6cc} \u{631}\u{627} \u{622}\u{641}\u{644}\u{627}\u{6cc}\u{646} \u{62f}\u{631}\u{6cc}\u{627}\u{641}\u{62a} \u{6a9}\u{646}\u{645}\u{60c} \u{645}\u{62a}\u{646} \u{631}\u{627} \u{67e}\u{631}\u{62f}\u{627}\u{632}\u{634} \u{6a9}\u{646}\u{645} \u{648} \u{633}\u{627}\u{639}\u{62a} \u{648} \u{62a}\u{627}\u{631}\u{6cc}\u{62e} \u{62f}\u{633}\u{62a}\u{6af}\u{627}\u{647} \u{631}\u{627} \u{628}\u{6af}\u{648}\u{6cc}\u{645}. \u{6a9}\u{646}\u{62a}\u{631}\u{644} \u{628}\u{631}\u{646}\u{627}\u{645}\u{647}\u{200c}\u{647}\u{627}\u{6cc} \u{6af}\u{648}\u{634}\u{6cc} \u{648} \u{627}\u{62a}\u{635}\u{627}\u{644} \u{628}\u{647} \u{648}\u{6cc}\u{646}\u{62f}\u{648}\u{632} \u{647}\u{646}\u{648}\u{632} \u{62f}\u{631} \u{62d}\u{627}\u{644} \u{62a}\u{648}\u{633}\u{639}\u{647} \u{627}\u{633}\u{62a}.';
    }
    if (_has(command, [
      '\u{648}\u{6cc}\u{646}\u{62f}\u{648}\u{632}',
      '\u{6a9}\u{627}\u{645}\u{67e}\u{6cc}\u{648}\u{62a}\u{631}',
      '\u{631}\u{627}\u{6cc}\u{627}\u{646}\u{647}',
      '\u{644}\u{67e} \u{62a}\u{627}\u{67e}'
    ])) {
      return '\u{627}\u{62a}\u{635}\u{627}\u{644} \u{627}\u{645}\u{646} \u{628}\u{647} \u{62f}\u{633}\u{62a}\u{6cc}\u{627}\u{631} \u{648}\u{6cc}\u{646}\u{62f}\u{648}\u{632} \u{647}\u{646}\u{648}\u{632} \u{631}\u{627}\u{647}\u{200c}\u{627}\u{646}\u{62f}\u{627}\u{632}\u{6cc} \u{646}\u{634}\u{62f}\u{647} \u{627}\u{633}\u{62a}\u{61b} \u{627}\u{6cc}\u{646} \u{628}\u{62e}\u{634} \u{62f}\u{631} \u{645}\u{631}\u{62d}\u{644}\u{647} \u{62a}\u{648}\u{633}\u{639}\u{647} \u{642}\u{631}\u{627}\u{631} \u{62f}\u{627}\u{631}\u{62f}.';
    }
    if (_has(command, [
      '\u{628}\u{627}\u{632} \u{6a9}\u{646}',
      '\u{627}\u{62c}\u{631}\u{627} \u{6a9}\u{646}',
      '\u{62a}\u{645}\u{627}\u{633} \u{628}\u{6af}\u{6cc}\u{631}',
      '\u{67e}\u{6cc}\u{627}\u{645}\u{6a9}'
    ])) {
      return '\u{645}\u{627}\u{698}\u{648}\u{644} \u{627}\u{62c}\u{631}\u{627}\u{6cc} \u{627}\u{6cc}\u{646} \u{641}\u{631}\u{645}\u{627}\u{646} \u{647}\u{646}\u{648}\u{632} \u{67e}\u{6cc}\u{627}\u{62f}\u{647}\u{200c}\u{633}\u{627}\u{632}\u{6cc} \u{646}\u{634}\u{62f}\u{647} \u{627}\u{633}\u{62a}. \u{641}\u{639}\u{644}\u{627}\u{64b} \u{647}\u{6cc}\u{686} \u{627}\u{642}\u{62f}\u{627}\u{645}\u{6cc} \u{631}\u{648}\u{6cc} \u{6af}\u{648}\u{634}\u{6cc} \u{627}\u{646}\u{62c}\u{627}\u{645} \u{646}\u{62f}\u{627}\u{62f}\u{645}.';
    }
    return '\u{645}\u{62a}\u{648}\u{62c}\u{647} \u{634}\u{62f}\u{645}: \u{ab}$input\u{bb}. \u{645}\u{648}\u{62a}\u{648}\u{631} \u{641}\u{631}\u{645}\u{627}\u{646} \u{622}\u{641}\u{644}\u{627}\u{6cc}\u{646} \u{647}\u{646}\u{648}\u{632} \u{645}\u{62d}\u{62f}\u{648}\u{62f} \u{627}\u{633}\u{62a} \u{648} \u{628}\u{631}\u{627}\u{6cc} \u{627}\u{6cc}\u{646} \u{62f}\u{631}\u{62e}\u{648}\u{627}\u{633}\u{62a} \u{645}\u{647}\u{627}\u{631}\u{62a}\u{6cc} \u{62a}\u{639}\u{631}\u{6cc}\u{641} \u{646}\u{634}\u{62f}\u{647} \u{627}\u{633}\u{62a}.';
  }

  bool isDuplicateSearchCommand(String input) {
    final command = _normalize(input);
    final mentionsDuplicate = _has(command, [
      '\u{62a}\u{6a9}\u{631}\u{627}\u{631}\u{6cc}',
      'duplicate',
      'duplicates',
      'same files'
    ]);
    final mentionsSearch = _has(command, [
      '\u{67e}\u{6cc}\u{62f}\u{627}',
      '\u{67e}\u{6cc}\u{62f}\u{627} \u{6a9}\u{646}',
      'find',
      'search',
      'scan',
      'check'
    ]);
    return mentionsDuplicate && mentionsSearch;
  }

  bool isLargeFileSearchCommand(String input) {
    final command = _normalize(input);
    final mentionsFiles = _has(command, [
      'files',
      'file',
      'downloads',
      'download',
      '\u{641}\u{627}\u{6cc}\u{644}',
      '\u{641}\u{627}\u{6cc}\u{644}\u{200c}\u{647}\u{627}',
      '\u{62f}\u{627}\u{646}\u{644}\u{648}\u{62f}'
    ]);
    final mentionsLarge = _has(command, [
      'large',
      'largest',
      'big files',
      'large files',
      'size',
      '\u{628}\u{632}\u{631}\u{6af}',
      '\u{62d}\u{62c}\u{6cc}\u{645}',
      '\u{62d}\u{62c}\u{645}',
      '\u{633}\u{646}\u{6af}\u{6cc}\u{646}'
    ]);
    final asksToFind = _has(command, [
      'find',
      'search',
      'scan',
      'show',
      'list',
      'check',
      '\u{67e}\u{6cc}\u{62f}\u{627}',
      '\u{628}\u{6af}\u{631}\u{62f}',
      '\u{646}\u{634}\u{648}\u{646}',
      '\u{646}\u{645}\u{627}\u{6cc}\u{634}',
      '\u{628}\u{631}\u{631}\u{633}\u{6cc}'
    ]);
    return mentionsFiles && mentionsLarge && asksToFind;
  }

  bool isStorageBrowseCommand(String input) {
    final command = _normalize(input);
    final mentionsStorage = _has(command, [
      '\u{62d}\u{627}\u{641}\u{638}\u{647}',
      '\u{62d}\u{62c}\u{645} \u{62e}\u{627}\u{644}\u{6cc}',
      '\u{62d}\u{62c}\u{645} \u{62a}\u{62e}\u{635}\u{6cc}\u{635} \u{6af}\u{648}\u{634}\u{6cc}',
      'storage',
      'space',
      'downloads',
      'download',
      'files',
      '\u{641}\u{627}\u{6cc}\u{644}',
      '\u{62f}\u{627}\u{646}\u{644}\u{648}\u{62f}',
      '\u{62f}\u{631}\u{6cc}\u{627}\u{641}\u{62a}\u{647}\u{627}',
      '\u{62c}\u{627} \u{6af}\u{631}\u{641}\u{62a}\u{647}'
    ]);
    final asksToView = _has(command, [
      '\u{646}\u{634}\u{648}\u{646}',
      '\u{646}\u{645}\u{627}\u{6cc}\u{634}',
      '\u{646}\u{634}\u{627}\u{646}',
      '\u{628}\u{6af}\u{648}',
      '\u{628}\u{628}\u{6cc}\u{646}',
      '\u{686}\u{642}\u{62f}\u{631}',
      '\u{686}\u{642}\u{62f}\u{631}\u{647}',
      '\u{628}\u{631}\u{631}\u{633}\u{6cc}',
      'show',
      'list',
      'view',
      'how much',
      'check',
      'taking up',
      'what is',
      "what's",
      'using space',
      'occupying space',
      '\u{62c}\u{627} \u{6af}\u{631}\u{641}\u{62a}\u{647}'
    ]);
    return mentionsStorage && asksToView;
  }

  bool isStorageCleanupCommand(String input) {
    final command = _normalize(input);
    final mentionsStorage = _has(command, [
      '\u{62d}\u{627}\u{641}\u{638}\u{647}',
      '\u{641}\u{636}\u{627}',
      '\u{62c}\u{627} \u{646}\u{62f}\u{627}\u{631}\u{647}',
      'storage',
      'memory',
      'space',
      'no space',
      'out of space',
      'download',
      'downloads',
      'file',
      'files',
      '\u{62f}\u{627}\u{646}\u{644}\u{648}\u{62f}',
      '\u{641}\u{627}\u{6cc}\u{644}',
      '\u{641}\u{648}\u{644}\u{62f}\u{631}',
      '\u{62c}\u{627} \u{646}\u{62f}\u{627}\u{631}\u{647}'
    ]);
    final mentionsFix = _has(command, [
      '\u{62f}\u{631}\u{633}\u{62a}',
      '\u{62e}\u{627}\u{644}\u{6cc}',
      '\u{67e}\u{627}\u{6a9}',
      '\u{633}\u{628}\u{6a9}',
      '\u{645}\u{62f}\u{6cc}\u{631}\u{6cc}\u{62a}',
      '\u{67e}\u{631}',
      '\u{62a}\u{645}\u{648}\u{645}',
      '\u{62c}\u{627} \u{646}\u{62f}\u{627}\u{631}\u{647}',
      'clean',
      'free',
      'fix',
      'full',
      'delete',
      'remove',
      'no space',
      'out of space'
    ]);
    return mentionsStorage && mentionsFix;
  }

  bool isEitaaCleanupCommand(String input) {
    final command = _normalize(input);
    final mentionsEitaa =
        _has(command, ['\u{627}\u{6cc}\u{62a}\u{627}', 'eitaa']);
    final mentionsCleanup = _has(command, [
      '\u{67e}\u{627}\u{6a9}',
      '\u{62d}\u{630}\u{641}',
      '\u{62e}\u{644}\u{627}\u{635}',
      'delete',
      'remove',
      'clean',
      'clear'
    ]);
    final mentionsTarget = _has(command, [
      '\u{62f}\u{627}\u{646}\u{644}\u{648}\u{62f}',
      'download',
      '\u{641}\u{6cc}\u{644}\u{645}',
      '\u{648}\u{6cc}\u{62f}\u{626}\u{648}',
      '\u{639}\u{6a9}\u{633}',
      '\u{641}\u{627}\u{6cc}\u{644}',
      'video',
      'videos',
      'photo',
      'image'
    ]);
    return mentionsEitaa && mentionsCleanup && mentionsTarget;
  }

  String? appKeyForCommand(String input) {
    final command = _normalize(input);
    if (_has(command, [
      '\u{627}\u{6cc}\u{646}\u{633}\u{62a}\u{627}\u{6af}\u{631}\u{627}\u{645}',
      '\u{627}\u{6cc}\u{646}\u{633}\u{62a}\u{627}',
      'instagram'
    ])) {
      return 'instagram';
    }
    if (_has(command, [
      '\u{628}\u{627}\u{632} \u{6a9}\u{646} \u{6a9}\u{631}\u{648}\u{645}',
      '\u{6a9}\u{631}\u{648}\u{645}',
      'chrome',
      '\u{645}\u{631}\u{648}\u{631}\u{6af}\u{631}'
    ])) {
      return 'chrome';
    }
    if (_has(command, [
      '\u{628}\u{627}\u{632} \u{6a9}\u{646} \u{62f}\u{648}\u{631}\u{628}\u{6cc}\u{646}',
      '\u{62f}\u{648}\u{631}\u{628}\u{6cc}\u{646}'
    ])) {
      return 'camera';
    }
    if (_has(command, [
      '\u{628}\u{627}\u{632} \u{6a9}\u{646} \u{62a}\u{646}\u{638}\u{6cc}\u{645}\u{627}\u{62a}',
      '\u{62a}\u{646}\u{638}\u{6cc}\u{645}\u{627}\u{62a}',
      'settings'
    ])) {
      return 'settings';
    }
    if (_has(command, [
      '\u{628}\u{627}\u{632} \u{6a9}\u{646} \u{62a}\u{645}\u{627}\u{633}',
      '\u{62a}\u{645}\u{627}\u{633}',
      '\u{634}\u{645}\u{627}\u{631}\u{647} \u{6af}\u{6cc}\u{631}'
    ])) {
      return 'phone';
    }
    if (_has(command, [
      '\u{628}\u{627}\u{632} \u{6a9}\u{646} \u{67e}\u{6cc}\u{627}\u{645}\u{6a9}',
      '\u{67e}\u{6cc}\u{627}\u{645}\u{6a9}',
      '\u{67e}\u{6cc}\u{627}\u{645} \u{647}\u{627}'
    ])) {
      return 'messages';
    }
    if (_has(command, [
      '\u{628}\u{627}\u{632} \u{6a9}\u{646} \u{646}\u{642}\u{634}\u{647}',
      '\u{646}\u{642}\u{634}\u{647}',
      'maps'
    ])) {
      return 'maps';
    }
    if (_has(command, [
      '\u{628}\u{627}\u{632} \u{6a9}\u{646} \u{6cc}\u{648}\u{62a}\u{6cc}\u{648}\u{628}',
      '\u{6cc}\u{648}\u{62a}\u{6cc}\u{648}\u{628}',
      'youtube'
    ])) {
      return 'youtube';
    }
    if (_has(command, [
      '\u{628}\u{627}\u{632} \u{6a9}\u{646} \u{648}\u{627}\u{62a}\u{633}\u{627}\u{67e}',
      '\u{648}\u{627}\u{62a}\u{633}\u{627}\u{67e}',
      'whatsapp'
    ])) {
      return 'whatsapp';
    }
    if (_has(command, ['calculator', 'calc', 'حاسب', 'ماشین حساب'])) {
      return 'calculator';
    }
    if (_has(command, ['calendar', 'تقویم'])) {
      return 'calendar';
    }
    if (_has(command, ['clock', 'alarm', 'ساعت', 'زنگ هشدار'])) {
      return 'clock';
    }
    if (_has(command, [
      'file manager',
      'my files',
      'files app',
      'مدیریت فایل',
      'فایل های من'
    ])) {
      return 'files';
    }
    return null;
  }

  String _normalize(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll('\u{64a}', '\u{6cc}')
      .replaceAll('\u{643}', '\u{6a9}')
      .replaceAll(RegExp(r'\s+'), ' ');

  bool _has(String value, List<String> terms) => terms.any(value.contains);
}
