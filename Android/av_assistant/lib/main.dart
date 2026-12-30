// ignore_for_file: prefer_interpolation_to_compose_strings
import 'dart:async';
import 'dart:math' as math;
import 'services/av_ai_provider_manager.dart';
import 'services/av_free_ai_provider_catalog.dart';
import 'package:flutter/material.dart';
import 'services/file_search_engine.dart';
import 'services/av_intent_router.dart';
import 'services/av_skill_cache.dart';
import 'services/local_command_engine.dart';
import 'services/storage_recommendation_engine.dart';
import 'services/voice_bridge.dart';
import 'services/windows_automation_bridge.dart';
import 'services/remote/ario_remote_client.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AVAssistantApp());
}

class AVAssistantApp extends StatelessWidget {
  const AVAssistantApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'AV Android',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          fontFamily: 'AVArabic',
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF050B18),
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF087BFF),
            brightness: Brightness.dark,
            surface: const Color(0xFF091A35),
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF050D20),
            foregroundColor: Color(0xFFEAF3FF),
            elevation: 0,
          ),
          cardTheme: CardThemeData(
            color: const Color(0xFF0B1B36),
            elevation: 1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: AVAssistantHome(),
        ),
      );
}

class AVAssistantHome extends StatefulWidget {
  const AVAssistantHome({super.key});
  @override
  State<AVAssistantHome> createState() => _AVAssistantHomeState();
}

class _AVAssistantHomeState extends State<AVAssistantHome> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final ArioRemoteClient _remoteClient = ArioRemoteClient();
  final AVIntentRouter _intentRouter = AVIntentRouter();
  final AVSkillCache _skillCache = SecureStorageAVSkillCache();
  final LocalCommandEngine _localCommandEngine = LocalCommandEngine();
  final AVProviderSecretStore _providerSecrets =
      AVFlutterSecureProviderSecretStore();
  late final AVAIProviderManager _aiProviderManager = AVAIProviderManager(
    providers:
        AVFreeAIProviderCatalog(secrets: _providerSecrets).buildProviders(),
    providerTimeout: const Duration(seconds: 9),
    requestTimeout: const Duration(seconds: 27),
  );
  List<ArioEndpoint> _discoveredArio = [];
  bool _remoteBusy = false;
  final List<_ChatMessage> _messages = [
    const _ChatMessage(
      'سلام! من AV هستم؛ دستیار فارسی برای کار با ویندوز و مدیریت دستگاه. می‌توانی با متن یا گفتار فرمان بدهی. در نسخهٔ ویندوز، شناسایی پنجرهٔ فعال و کنترل‌های معنایی آن اضافه شده و قابلیت‌های اجرای فرمان و یادگیری گردش‌کار در حال توسعه‌اند.',
      false,
    ),
  ];
  StreamSubscription<Map<String, dynamic>>? _subscription;
  bool _listening = false;
  bool _ready = false;
  bool _loading = false;
  bool _initializeRequested = false;
  bool _startWhenReady = false;
  bool _liveConversation = false;
  bool _voiceCaptureFinalizing = false;
  bool _speaking = false;
  String _lastVoiceText = '';
  Timer? _silenceTimer;
  String _status = 'تشخیص گفتار آفلاین هنگام درخواست آماده می‌شود.';

  @override
  void initState() {
    super.initState();
    _remoteClient.addListener(_onRemoteChanged);
    unawaited(_remoteClient.autoReconnect());
    _subscription = VoiceBridge.events.listen(_onVoiceEvent,
        onError: (_) => _setStatus(
            '\u{627}\u{631}\u{62a}\u{628}\u{627}\u{637} \u{628}\u{627} \u{645}\u{648}\u{62a}\u{648}\u{631} \u{635}\u{648}\u{62a}\u{6cc} \u{628}\u{631}\u{642}\u{631}\u{627}\u{631} \u{646}\u{634}\u{62f}.'));
  }

  Future<void> _initializeVoice() async {
    if (_initializeRequested || _ready) return;
    _initializeRequested = true;
    if (mounted) {
      setState(() {
        _loading = true;
        _status = 'در حال آماده‌سازی موتور گفتار...';
      });
    }
    try {
      await VoiceBridge.initialize();
    } catch (error) {
      _initializeRequested = false;
      _startWhenReady = false;
      if (!mounted) return;
      setState(() {
        _loading = false;
        _status =
            '\u{628}\u{627}\u{631}\u{6af}\u{630}\u{627}\u{631}\u{6cc} \u{645}\u{648}\u{62a}\u{648}\u{631} \u{6af}\u{641}\u{62a}\u{627}\u{631} \u{646}\u{627}\u{645}\u{648}\u{641}\u{642} \u{628}\u{648}\u{62f}: $error';
      });
    }
  }

  Future<void> _startListeningWhenReady() async {
    _startWhenReady = false;
    try {
      await VoiceBridge.startListening();
    } catch (error) {
      _setStatus('شروع میکروفن ناموفق بود: $error');
    }
  }

  void _onVoiceEvent(Map<String, dynamic> event) {
    if (!mounted) return;
    final type = event['type']?.toString();
    if (type == 'model_loading') {
      setState(() {
        _loading = true;
        _ready = false;
        _status = 'در حال آماده‌سازی مدل گفتار آفلاین...';
      });
    } else if (type == 'model_ready') {
      _initializeRequested = false;
      final shouldStart = _startWhenReady;
      setState(() {
        _loading = false;
        _ready = true;
        _status = 'تشخیص گفتار فارسی و انگلیسی آفلاین آماده است.';
      });
      if (shouldStart) _startListeningWhenReady();
    } else if (type == 'listening') {
      setState(() {
        _listening = true;
        _status =
            '\u{62f}\u{631} \u{62d}\u{627}\u{644} \u{6af}\u{648}\u{634}\u{200c}\u{62f}\u{627}\u{62f}\u{646}... \u{635}\u{62d}\u{628}\u{62a} \u{6a9}\u{646}';
      });
    } else if (type == 'language') {
      final language = event['language'] == 'en' ? 'انگلیسی' : 'فارسی';
      setState(() => _status = 'زبان تشخیص‌داده‌شده: ' + language);
    } else if (type == 'partial') {
      final value = event['text']?.toString() ?? '';
      if (value.isNotEmpty) {
        _lastVoiceText = value;
        _input.value = TextEditingValue(
          text: value,
          selection: TextSelection.collapsed(offset: value.length),
        );
        _scheduleVoiceSend();
      }
    } else if (type == 'result') {
      final value = event['text']?.toString() ?? _lastVoiceText;
      if (value.trim().isNotEmpty) _lastVoiceText = value;
      if (_voiceCaptureFinalizing) return;
      _scheduleVoiceSend();
      setState(() {
        _listening = false;
        _status = 'گفتار دریافت شد؛ منتظر پایان مکث...';
      });
    } else if (type == 'tts_done') {
      setState(() {
        _speaking = false;
        _status = 'پخش صدای فارسی به پایان رسید.';
      });
      if (_liveConversation) _startListeningWhenReady();
    } else if (type == 'tts_stopped') {
      setState(() {
        _speaking = false;
        _status = 'پخش صدای فارسی متوقف شد.';
      });
      if (_liveConversation) _startListeningWhenReady();
    } else if (type == 'tts_error') {
      setState(() {
        _speaking = false;
        _status = event['message']?.toString() ??
            'صدای فارسی در نسخهٔ ویندوز هنوز فعال نشده است.';
      });
      if (_liveConversation) _startListeningWhenReady();
    } else if (type == 'error') {
      unawaited(VoiceBridge.stopListening().catchError((_) {}));
      _initializeRequested = false;
      _startWhenReady = false;
      setState(() {
        _loading = false;
        _listening = false;
        _status = event['message']?.toString() ??
            '\u{62e}\u{637}\u{627} \u{62f}\u{631} \u{62f}\u{631}\u{6cc}\u{627}\u{641}\u{62a} \u{635}\u{62f}\u{627}.';
      });
    } else if (type == 'ended') {
      if (_lastVoiceText.trim().isNotEmpty &&
          (_silenceTimer == null || !_silenceTimer!.isActive)) {
        _scheduleVoiceSend();
      }
      setState(() {
        _listening = false;
        if (_ready) {
          _status = 'گفتار دریافت شد؛ منتظر پایان مکث...';
        }
      });
    }
  }

  void _setStatus(String value) {
    if (mounted) setState(() => _status = value);
  }

  Future<void> _inspectWindowsContext() async {
    _setStatus('در حال شناسایی برنامه و کنترل‌های پنجرهٔ فعال...');
    try {
      final info = await WindowsAutomationBridge.inspectForegroundWindow();
      final error = info['error']?.toString();
      if (error != null && error.isNotEmpty) {
        throw StateError(error);
      }
      final title = info['windowTitle']?.toString().trim() ?? '';
      final process = info['processName']?.toString() ?? 'برنامهٔ ناشناخته';
      final controls = (info['controls'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      if (!mounted) return;
      setState(() {
        _status = title.isEmpty
            ? 'برنامهٔ فعال شناسایی شد: ' + process
            : 'پنجرهٔ ' +
                title +
                ' شناسایی شد؛ ' +
                controls.length.toString() +
                ' کنترل معنایی پیدا شد.';
      });
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('شناخت معنایی پنجرهٔ فعال'),
          content: SizedBox(
            width: 460,
            height: 420,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(process,
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(title.isEmpty ? 'بدون عنوان' : title,
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                const Divider(height: 20),
                Text('کنترل‌های قابل‌شناسایی: ' + controls.length.toString()),
                const SizedBox(height: 8),
                Expanded(
                  child: controls.isEmpty
                      ? const Center(
                          child: Text(
                            'کنترل قابل‌خواندنی پیدا نشد. ممکن است این برنامه از UI Automation پشتیبانی نکند.',
                            textAlign: TextAlign.center,
                          ),
                        )
                      : ListView.builder(
                          itemCount: controls.length,
                          itemBuilder: (context, index) {
                            final item = controls[index];
                            final name = item['name']?.toString() ?? '';
                            final id = item['automationId']?.toString() ?? '';
                            final type = item['controlType']?.toString() ?? '';
                            return ListTile(
                              dense: true,
                              leading: Icon(
                                type == 'button'
                                    ? Icons.smart_button_outlined
                                    : type == 'edit'
                                        ? Icons.text_fields_rounded
                                        : Icons.widgets_outlined,
                                color: const Color(0xFF2878F0),
                              ),
                              title: Text(
                                name.isEmpty ? 'کنترل بدون نام' : name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                id.isEmpty ? type : type + '  •  ' + id,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Icon(
                                item['enabled'] == true
                                    ? Icons.check_circle_outline
                                    : Icons.block_outlined,
                                size: 17,
                                color: item['enabled'] == true
                                    ? const Color(0xFF2878F0)
                                    : Colors.grey,
                              ),
                            );
                          },
                        ),
                ),
                const Text(
                  'فقط نام و شناسهٔ کنترل‌ها خوانده می‌شود؛ محتوای فیلدهای متنی یا رمزها خوانده نمی‌شود.',
                  style: TextStyle(fontSize: 11, color: Color(0xFF9BB7DC)),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('بستن'),
            ),
          ],
        ),
      );
    } catch (error) {
      _setStatus('شناسایی پنجره انجام نشد: ' + error.toString());
    }
  }

  void _scheduleVoiceSend() {
    _silenceTimer?.cancel();
    _silenceTimer = Timer(const Duration(seconds: 4), () {
      final value = _lastVoiceText.trim();
      _lastVoiceText = '';
      if (value.isNotEmpty) _send(value);
    });
  }

  Future<void> _finishVoiceCapture() async {
    if (_voiceCaptureFinalizing) return;
    if (!_listening && _lastVoiceText.trim().isEmpty) return;
    _silenceTimer?.cancel();
    _voiceCaptureFinalizing = true;
    if (_listening) await VoiceBridge.stopListening();
    final value = _lastVoiceText.trim();
    _lastVoiceText = '';
    if (mounted) setState(() => _listening = false);
    if (value.isNotEmpty) await _send(value);
    _voiceCaptureFinalizing = false;
  }

  Future<void> _toggleMic() async {
    if (_listening) {
      await _finishVoiceCapture();
      return;
    }
    if (_lastVoiceText.trim().isNotEmpty) {
      await _finishVoiceCapture();
    }
    if (!_ready) {
      if (_loading || _initializeRequested) {
        _setStatus('مدل گفتار هنوز در حال آماده‌سازی است.');
      } else {
        _startWhenReady = true;
        await _initializeVoice();
      }
      return;
    }
    try {
      await VoiceBridge.startListening();
    } catch (error) {
      _setStatus('شروع میکروفن ناموفق بود: $error');
    }
  }

  Future<void> _stopSpeech() async {
    if (!_speaking) return;
    try {
      await VoiceBridge.stopSpeaking();
      if (!mounted) return;
      setState(() {
        _speaking = false;
        _status = 'پخش صدا متوقف شد.';
      });
    } catch (error) {
      _setStatus('توقف پخش صدا ناموفق بود: $error');
    }
  }

  Future<void> _toggleLiveConversation() async {
    if (_liveConversation) {
      setState(() => _liveConversation = false);
      _silenceTimer?.cancel();
      if (_listening || _lastVoiceText.trim().isNotEmpty) {
        await _finishVoiceCapture();
      }
      await VoiceBridge.stopSpeaking();
      if (mounted) _setStatus('گفت‌وگوی زنده خاموش شد.');
      return;
    }
    setState(() => _liveConversation = true);
    _setStatus('گفت‌وگوی زنده روشن شد؛ صحبت کن.');
    if (_listening) return;
    if (!_ready) {
      _startWhenReady = true;
      await _initializeVoice();
    } else {
      await _startListeningWhenReady();
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Future<String> _handleSelectedFolderFiles(
      {bool chooseNewFolder = false}) async {
    List<Map<String, dynamic>> picked;
    try {
      if (chooseNewFolder) {
        picked = await VoiceBridge.pickDownloadsFolder() ?? [];
      } else {
        picked = await VoiceBridge.listPickedFiles();
        if (picked.isEmpty) {
          picked = await VoiceBridge.pickDownloadsFolder() ?? [];
        }
      }
    } catch (error) {
      return 'دسترسی به پوشه ناموفق بود: $error';
    }
    if (picked.isEmpty) {
      return 'فایلی فهرست نشده است. برای بررسی، یک پوشه انتخاب کنید.';
    }
    final orderedPicked = [...picked]..sort((a, b) =>
        ((b['size'] as num?)?.toInt() ?? 0)
            .compareTo((a['size'] as num?)?.toInt() ?? 0));
    final totalFolderBytes = orderedPicked.fold<int>(
        0, (sum, file) => sum + ((file['size'] as num?)?.toInt() ?? 0));
    final selected = <String>{};
    if (!mounted) return 'عملیات لغو شد.';
    final approved = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (context, refresh) => AlertDialog(
              title: const Text('فایل‌های پوشهٔ انتخاب‌شده'),
              content: SizedBox(
                width: double.maxFinite,
                height: 360,
                child: ListView(
                  children: [
                    Text('تعداد فایل‌ها: ' +
                        orderedPicked.length.toString() +
                        ' | حجم کل: ' +
                        _formatBytes(totalFolderBytes)),
                    Wrap(spacing: 8, children: [
                      TextButton(
                          onPressed: () => refresh(() => selected.addAll(
                              orderedPicked
                                  .map((file) => file['uri'].toString()))),
                          child: const Text('انتخاب همه')),
                      TextButton(
                          onPressed: () => refresh(selected.clear),
                          child: const Text('پاک‌کردن انتخاب')),
                    ]),
                    ...orderedPicked.map((file) {
                      final uri = file['uri'].toString();
                      final checked = selected.contains(uri);
                      final size = (file['size'] as num?)?.toInt() ?? 0;
                      return CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: checked,
                        title: Text(file['name']?.toString() ?? 'File'),
                        subtitle: Text(_formatBytes(size) +
                            ((file['path']?.toString().isNotEmpty ?? false)
                                ? ' | ' + file['path'].toString()
                                : '')),
                        onChanged: (value) => refresh(() {
                          if (value == true) {
                            selected.add(uri);
                          } else {
                            selected.remove(uri);
                          }
                        }),
                      );
                    }),
                  ],
                ),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text(
                        '\u{627}\u{646}\u{635}\u{631}\u{627}\u{641}')),
                FilledButton(
                  onPressed: selected.isEmpty
                      ? null
                      : () => Navigator.pop(dialogContext, true),
                  child: const Text(
                      '\u{62a}\u{623}\u{6cc}\u{6cc}\u{62f} \u{62d}\u{630}\u{641}'),
                ),
              ],
            ),
          ),
        ) ??
        false;
    if (!approved) {
      return '\u{647}\u{6cc}\u{686} \u{641}\u{627}\u{6cc}\u{644}\u{6cc} \u{62d}\u{630}\u{641} \u{646}\u{634}\u{62f}.';
    }
    try {
      final count = await VoiceBridge.deletePickedFiles(selected.toList());
      return '\u{62f}\u{631}\u{62e}\u{648}\u{627}\u{633}\u{62a} \u{62d}\u{630}\u{641} $count \u{641}\u{627}\u{6cc}\u{644} \u{62a}\u{627}\u{6cc}\u{6cc}\u{62f} \u{634}\u{62f}.';
    } catch (error) {
      return 'حذف فایل ناموفق بود: $error';
    }
  }

  Future<void> _reviewDuplicates() async {
    try {
      final files = await VoiceBridge.scanStorage();
      final result = await VoiceBridge.findDuplicateMedia(files);
      final groups = (result['groups'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final skipped = (result['skipped'] as num?)?.toInt() ?? 0;
      final selected = <String>{};
      if (!mounted) return;
      final approved = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => StatefulBuilder(
              builder: (context, refresh) => AlertDialog(
                title: const Text(
                    '\u{0641}\u{0627}\u{06cc}\u{0644}\u{0647}\u{0627}\u{06cc} \u{062a}\u{06a9}\u{0631}\u{0627}\u{0631}\u{06cc} \u{062f}\u{0642}\u{06cc}\u{0642}'),
                content: SizedBox(
                  width: double.maxFinite,
                  height: 420,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(groups.length.toString() +
                          ' \u{06af}\u{0631}\u{0648}\u{0647} \u{0645}\u{06a9}\u{0631}\u{0631}'),
                      if (skipped > 0)
                        Text(skipped.toString() +
                            ' \u{0641}\u{0627}\u{06cc}\u{0644} \u{0628}\u{0647}\u{062f}\u{0644}\u{06cc}\u{0644} \u{0645}\u{062d}\u{062f}\u{0648}\u{062f}\u{06cc}\u{062a} \u{0628}\u{0631}\u{0631}\u{0633}\u{06cc} \u{0646}\u{0634}\u{062f}'),
                      const Text(
                          '\u{0627}\u{0632} \u{0647}\u{0631} \u{06af}\u{0631}\u{0648}\u{0647} \u{062d}\u{062f}\u{0627}\u{0642}\u{0644} \u{06cc}\u{06a9} \u{0646}\u{0633}\u{062e}\u{0647} \u{0631}\u{0627} \u{0646}\u{06af}\u{0647} \u{062f}\u{0627}\u{0631}\u{06cc}\u{062f}.'),
                      const Divider(),
                      Expanded(
                        child: ListView(
                          children: [
                            for (var i = 0; i < groups.length; i++) ...[
                              Text('\u{06af}\u{0631}\u{0648}\u{0647} ' +
                                  (i + 1).toString() +
                                  ' - ' +
                                  _formatBytes(
                                      (groups[i]['size'] as num?)?.toInt() ??
                                          0)),
                              ...((groups[i]['files'] as List<dynamic>? ?? [])
                                  .map((raw) {
                                final file =
                                    Map<String, dynamic>.from(raw as Map);
                                final uri = file['uri'].toString();
                                return CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  value: selected.contains(uri),
                                  title:
                                      Text(file['name']?.toString() ?? 'File'),
                                  subtitle: Text(file['path']?.toString() ??
                                      file['mime']?.toString() ??
                                      ''),
                                  onChanged: (value) => refresh(() {
                                    if (value == true) {
                                      selected.add(uri);
                                    } else {
                                      selected.remove(uri);
                                    }
                                  }),
                                );
                              })),
                              const Divider(),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text(
                          '\u{0627}\u{0646}\u{0635}\u{0631}\u{0627}\u{0641}')),
                  FilledButton(
                      onPressed: selected.isEmpty
                          ? null
                          : () => Navigator.pop(dialogContext, true),
                      child: Text('\u{062d}\u{0630}\u{0641} ' +
                          selected.length.toString() +
                          ' \u{0645}\u{0648}\u{0631}\u{062f}')),
                ],
              ),
            ),
          ) ??
          false;
      if (!approved || selected.isEmpty || !mounted) return;
      final confirm = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text(
                  '\u{062a}\u{0623}\u{06cc}\u{06cc}\u{062f} \u{0646}\u{0647}\u{0627}\u{06cc}\u{06cc}'),
              content: Text(selected.length.toString() +
                  ' \u{0641}\u{0627}\u{06cc}\u{0644} \u{0627}\u{0646}\u{062a}\u{062e}\u{0627}\u{0628} \u{0634}\u{062f}\u{0647}. \u{0627}\u{062f}\u{0627}\u{0645}\u{0647} \u{0645}\u{06cc}\u{062f}\u{0647}\u{06cc}\u{062f}\u{061f}'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('\u{0646}\u{0647}')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('\u{0628}\u{0644}\u{0647}')),
              ],
            ),
          ) ??
          false;
      if (!confirm) return;
      final count = await VoiceBridge.deleteMediaFiles(selected.toList());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                '\u{062d}\u{0630}\u{0641} \u{062a}\u{0623}\u{06cc}\u{06cc}\u{062f}\u{0634}\u{062f}\u{0647}: ' +
                    count.toString())));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Duplicate scan failed: ' + error.toString())));
      }
    }
  }

  Future<String> _handleStorageAnalysis({String? focus}) async {
    List<Map<String, dynamic>> files;
    try {
      files = await VoiceBridge.scanStorage();
    } catch (error) {
      return '\u{62a}\u{62d}\u{644}\u{6cc}\u{644} \u{62d}\u{627}\u{641}\u{638}\u{647} \u{627}\u{646}\u{62c}\u{627}\u{645} \u{646}\u{634}\u{62f}: $error';
    }
    if (files.isEmpty) return _handleSelectedFolderFiles();
    Map<String, int> storageStats = {};
    try {
      storageStats = await VoiceBridge.getStorageStats();
    } catch (_) {}
    const labels = {
      'videos': '\u{641}\u{6cc}\u{644}\u{645}\u{200c}\u{647}\u{627}',
      'photos': '\u{639}\u{6a9}\u{633}\u{200c}\u{647}\u{627}',
      'audio':
          '\u{635}\u{62f}\u{627} \u{648} \u{645}\u{648}\u{633}\u{6cc}\u{642}\u{6cc}',
      'downloads': '\u{62f}\u{627}\u{646}\u{644}\u{648}\u{62f}\u{647}\u{627}',
      'other':
          '\u{633}\u{627}\u{6cc}\u{631} \u{641}\u{627}\u{6cc}\u{644}\u{200c}\u{647}\u{627}',
    };
    final categories = <String, List<Map<String, dynamic>>>{};
    for (final file in files) {
      final key = file['category']?.toString() ?? 'other';
      categories.putIfAbsent(key, () => []).add(file);
    }
    final selected = <String>{};
    final selectedLargeUris = <String>{};
    final recommendations = StorageRecommendationEngine.analyze(files);
    final safeTemporary = recommendations
        .where((item) => item.reasonKey == 'temporary_file')
        .toList();
    selectedLargeUris.addAll(safeTemporary.map((item) => item.uri));
    final safeTemporaryUris = safeTemporary.map((item) => item.uri).toSet();
    final staleDownloads = recommendations
        .where((item) => item.reasonKey == 'stale_download')
        .toList();
    final staleUris = staleDownloads.map((item) => item.uri).toSet();
    final largeFiles = files
        .where((file) =>
            ((file['size'] as num?)?.toInt() ?? 0) >= 100 * 1024 * 1024 &&
            !staleUris.contains(file['uri']?.toString()) &&
            !safeTemporaryUris.contains(file['uri']?.toString()))
        .toList();
    final recommendationByUri = {
      for (final item in recommendations) item.uri: item
    };
    const recommendationLabels = {
      'temporary_file': '???? ???? ?? ????? ?????? ??????? ??????? ?????? ???',
      'stale_download':
          '\u{62f}\u{627}\u{646}\u{644}\u{648}\u{62f} \u{642}\u{62f}\u{6cc}\u{645}\u{6cc}\u{61b} \u{628}\u{6cc}\u{634} \u{627}\u{632} \u{6f1}\u{6f8}\u{6f0} \u{631}\u{648}\u{632} \u{627}\u{632} \u{622}\u{62e}\u{631}\u{6cc}\u{646} \u{62a}\u{63a}\u{6cc}\u{6cc}\u{631} \u{6af}\u{630}\u{634}\u{62a}\u{647}',
      'large_video':
          '\u{648}\u{6cc}\u{62f}\u{6cc}\u{648}\u{6cc} \u{62d}\u{62c}\u{6cc}\u{645}\u{61b} \u{645}\u{62d}\u{62a}\u{648}\u{627} \u{631}\u{627} \u{628}\u{631}\u{631}\u{633}\u{6cc} \u{6a9}\u{646}\u{6cc}\u{62f}',
      'large_download':
          '\u{62f}\u{627}\u{646}\u{644}\u{648}\u{62f} \u{62d}\u{62c}\u{6cc}\u{645}\u{61b} \u{646}\u{6cc}\u{627}\u{632} \u{641}\u{639}\u{644}\u{6cc} \u{631}\u{627} \u{628}\u{631}\u{631}\u{633}\u{6cc} \u{6a9}\u{646}\u{6cc}\u{62f}',
      'large_audio':
          '\u{641}\u{627}\u{6cc}\u{644} \u{635}\u{648}\u{62a}\u{6cc} \u{62d}\u{62c}\u{6cc}\u{645}\u{61b} \u{67e}\u{6cc}\u{634} \u{627}\u{632} \u{62a}\u{635}\u{645}\u{6cc}\u{645} \u{628}\u{631}\u{631}\u{633}\u{6cc} \u{6a9}\u{646}\u{6cc}\u{62f}',
      'large_other':
          '\u{641}\u{627}\u{6cc}\u{644} \u{62d}\u{62c}\u{6cc}\u{645}\u{61b} \u{6a9}\u{627}\u{631}\u{628}\u{631}\u{62f} \u{622}\u{646} \u{631}\u{627} \u{628}\u{631}\u{631}\u{633}\u{6cc} \u{6a9}\u{646}\u{6cc}\u{62f}',
    };
    if (focus != null && categories.containsKey(focus)) selected.add(focus);
    if (!mounted) {
      return '\u{639}\u{645}\u{644}\u{6cc}\u{627}\u{62a} \u{644}\u{63a}\u{648} \u{634}\u{62f}.';
    }
    final approved = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (context, refresh) {
              final totalBytes = files.fold<int>(0,
                  (sum, file) => sum + ((file['size'] as num?)?.toInt() ?? 0));
              final selectedFiles = files
                  .where((file) => selected
                      .contains(file['category']?.toString() ?? 'other'))
                  .toList();
              final selectedUrisForBytes = selectedFiles
                  .map((file) => file['uri'].toString())
                  .toSet()
                ..addAll(selectedLargeUris);
              final selectedBytes = files
                  .where((file) =>
                      selectedUrisForBytes.contains(file['uri'].toString()))
                  .fold<int>(
                      0,
                      (sum, file) =>
                          sum + ((file['size'] as num?)?.toInt() ?? 0));
              return AlertDialog(
                title: const Text(
                    '\u{6af}\u{632}\u{627}\u{631}\u{634} \u{628}\u{631}\u{631}\u{633}\u{6cc} \u{62d}\u{627}\u{641}\u{638}\u{647}'),
                content: SizedBox(
                  width: double.maxFinite,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            '\u{62a}\u{639}\u{62f}\u{627}\u{62f} \u{641}\u{627}\u{6cc}\u{644}\u{200c}\u{647}\u{627}\u{6cc} \u{642}\u{627}\u{628}\u{644} \u{628}\u{631}\u{631}\u{633}\u{6cc}: ${files.length}'),
                        Text(
                            'حجم رسانه‌های فهرست‌شده: ${_formatBytes(totalBytes)}'),
                        if (storageStats.isNotEmpty) ...[
                          Text(
                              'ظرفیت کل حافظه: ${_formatBytes(storageStats['totalBytes'] ?? 0)}'),
                          Text(
                              'فضای خالی: ${_formatBytes(storageStats['availableBytes'] ?? 0)}'),
                          Text(
                              'فضای استفاده‌شده: ${_formatBytes(storageStats['usedBytes'] ?? 0)}'),
                        ],
                        const SizedBox(height: 12),
                        if (recommendations.isNotEmpty) ...[
                          Text(
                              '\u{67e}\u{6cc}\u{634}\u{646}\u{647}\u{627}\u{62f}\u{647}\u{627}\u{6cc} \u{628}\u{631}\u{631}\u{633}\u{6cc}: ${recommendations.length} \u{645}\u{648}\u{631}\u{62f}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                          const Text(
                              'این موارد فقط پیشنهاد بازبینی هستند؛ هیچ فایلی بدون تأیید شما حذف نمی‌شود.'),
                          const SizedBox(height: 8),
                        ],
                        if (safeTemporary.isNotEmpty) ...[
                          const Text('فایل‌های موقت (اختیاری)',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                          ...safeTemporary.map((candidate) {
                            final uri = candidate.uri;
                            final modified =
                                (candidate.file['modifiedAtMillis'] as num)
                                    .toInt();
                            final ageDays = DateTime.now()
                                .difference(DateTime.fromMillisecondsSinceEpoch(
                                    modified))
                                .inDays;
                            return CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              value: selectedLargeUris.contains(uri),
                              title: Text(candidate.file['name']?.toString() ??
                                  'فایل موقت'),
                              subtitle: Text(
                                  'آخرین تغییر: $ageDays روز پیش · ' +
                                      _formatBytes(candidate.sizeBytes)),
                              onChanged: (value) => refresh(() {
                                if (value == true) {
                                  selectedLargeUris.add(uri);
                                } else {
                                  selectedLargeUris.remove(uri);
                                }
                              }),
                            );
                          }),
                          const Divider(),
                        ],
                        if (staleDownloads.isNotEmpty) ...[
                          Text(
                              '\u{62f}\u{627}\u{646}\u{644}\u{648}\u{62f}\u{647}\u{627}\u{6cc} \u{642}\u{62f}\u{6cc}\u{645}\u{6cc} (${staleDownloads.length})',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                          ...staleDownloads.map((candidate) {
                            final uri = candidate.uri;
                            final modified =
                                (candidate.file['modifiedAtMillis'] as num)
                                    .toInt();
                            final ageDays = DateTime.now()
                                .difference(DateTime.fromMillisecondsSinceEpoch(
                                    modified))
                                .inDays;
                            final size = _formatBytes(candidate.sizeBytes);
                            return CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              value: selectedLargeUris.contains(uri),
                              title: Text(
                                  candidate.file['name']?.toString() ?? 'File'),
                              subtitle: Text(
                                  '${recommendationLabels[candidate.reasonKey]} ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â¢ $ageDays \u{631}\u{648}\u{632} ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â¢ $size'),
                              onChanged: (value) => refresh(() {
                                if (value == true) {
                                  selectedLargeUris.add(uri);
                                } else {
                                  selectedLargeUris.remove(uri);
                                }
                              }),
                            );
                          }),
                          const Divider(),
                        ],
                        if (largeFiles.isNotEmpty) ...[
                          const Text('فایل‌های حجیم (۱۰۰ مگابایت یا بیشتر)',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                          ...largeFiles.map((file) {
                            final uri = file['uri'].toString();
                            final checked = selectedLargeUris.contains(uri) ||
                                selected.contains(
                                    file['category']?.toString() ?? 'other');
                            final recommendation = recommendationByUri[uri];
                            final sizeLabel = _formatBytes(
                                (file['size'] as num?)?.toInt() ?? 0);
                            final subtitle = recommendation == null
                                ? sizeLabel
                                : '${recommendationLabels[recommendation.reasonKey]} ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â¢ $sizeLabel';
                            return CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                value: checked,
                                title: Text(file['name']?.toString() ?? 'File'),
                                subtitle: Text(subtitle),
                                onChanged: (value) => refresh(() {
                                      if (value == true) {
                                        selectedLargeUris.add(uri);
                                      } else {
                                        selectedLargeUris.remove(uri);
                                      }
                                    }));
                          }),
                          const Divider(),
                        ],
                        const Text(
                            'محدودهٔ بررسی: فقط رسانه‌های مشترکِ فهرست‌شده نمایش داده می‌شوند.'),
                        ...categories.entries.map((entry) {
                          final bytes = entry.value.fold<int>(
                              0,
                              (sum, file) =>
                                  sum + ((file['size'] as num?)?.toInt() ?? 0));
                          final checked = selected.contains(entry.key);
                          return CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: checked,
                            title: Text(labels[entry.key] ?? entry.key),
                            subtitle: Text(_formatBytes(bytes)),
                            onChanged: (value) => refresh(() {
                              if (value == true) {
                                selected.add(entry.key);
                              } else {
                                selected.remove(entry.key);
                              }
                            }),
                          );
                        }),
                        const Divider(),
                        Text(
                            '\u{62d}\u{62c}\u{645} \u{627}\u{646}\u{62a}\u{62e}\u{627}\u{628}\u{200c}\u{634}\u{62f}\u{647}: ${_formatBytes(selectedBytes)}'),
                        const Text(
                            '\u{627}\u{646}\u{62f}\u{631}\u{648}\u{6cc}\u{62f} \u{67e}\u{6cc}\u{634} \u{627}\u{632} \u{62d}\u{630}\u{641}\u{60c} \u{67e}\u{646}\u{62c}\u{631}\u{647} \u{62a}\u{623}\u{6cc}\u{6cc}\u{62f} \u{62e}\u{648}\u{62f}\u{634} \u{631}\u{627} \u{646}\u{645}\u{627}\u{6cc}\u{634} \u{645}\u{6cc}\u{200c}\u{62f}\u{647}\u{62f}.'),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text(
                          '\u{627}\u{646}\u{635}\u{631}\u{627}\u{641}')),
                  TextButton(
                      onPressed: () {
                        Navigator.pop(dialogContext, false);
                        _reviewDuplicates();
                      },
                      child: const Text(
                          '\u{628}\u{631}\u{631}\u{633}\u{6cc} \u{62a}\u{6a9}\u{631}\u{627}\u{631}\u{6cc}')),
                  TextButton(
                      onPressed: () {
                        Navigator.pop(dialogContext, false);
                        _handleSelectedFolderFiles(chooseNewFolder: true)
                            .then((message) {
                          if (!mounted) return;
                          setState(() =>
                              _messages.add(_ChatMessage(message, false)));
                        });
                      },
                      child: const Text(
                          '\u{628}\u{631}\u{631}\u{633} \u{67e}\u{648}\u{634}\u{647} \u{62f}\u{627}\u{62f}\u{647}\u{647}\u{627}')),
                  FilledButton(
                    onPressed: selected.isEmpty && selectedLargeUris.isEmpty
                        ? null
                        : () => Navigator.pop(dialogContext, true),
                    child: const Text(
                        '\u{627}\u{62f}\u{627}\u{645}\u{647} \u{648} \u{62a}\u{623}\u{6cc}\u{6cc}\u{62f} \u{62d}\u{630}\u{641}'),
                  ),
                ],
              );
            },
          ),
        ) ??
        false;
    if (!approved) {
      return '\u{647}\u{6cc}\u{686} \u{641}\u{627}\u{6cc}\u{644}\u{6cc} \u{62d}\u{630}\u{641} \u{646}\u{634}\u{62f}.';
    }
    final selectedUris = files
        .where((file) =>
            selected.contains(file['category']?.toString() ?? 'other') ||
            selectedLargeUris.contains(file['uri'].toString()))
        .map((file) => file['uri'].toString())
        .toSet()
        .toList();
    try {
      final count = await VoiceBridge.deleteMediaFiles(selectedUris);
      return count == 0
          ? '\u{62d}\u{630}\u{641}\u{6cc} \u{627}\u{646}\u{62c}\u{627}\u{645} \u{646}\u{634}\u{62f}\u{61b} \u{645}\u{645}\u{6a9}\u{646} \u{627}\u{633}\u{62a} \u{62f}\u{631} \u{62a}\u{623}\u{6cc}\u{6cc}\u{62f} \u{627}\u{646}\u{62f}\u{631}\u{648}\u{6cc}\u{62f} \u{627}\u{646}\u{635}\u{631}\u{627}\u{641} \u{62f}\u{627}\u{62f}\u{647} \u{628}\u{627}\u{634}\u{6cc} \u{6cc}\u{627} \u{627}\u{6cc}\u{646} \u{641}\u{627}\u{6cc}\u{644}\u{200c}\u{647}\u{627} \u{627}\u{632} \u{645}\u{633}\u{6cc}\u{631} \u{627}\u{645}\u{646} \u{642}\u{627}\u{628}\u{644} \u{62d}\u{630}\u{641} \u{646}\u{628}\u{627}\u{634}\u{646}\u{62f}.'
          : '\u{62f}\u{631}\u{62e}\u{648}\u{627}\u{633}\u{62a} \u{62d}\u{630}\u{641} $count \u{641}\u{627}\u{6cc}\u{644} \u{62a}\u{623}\u{6cc}\u{6cc}\u{62f} \u{634}\u{62f}. \u{628}\u{631}\u{627}\u{6cc} \u{62f}\u{6cc}\u{62f}\u{646} \u{641}\u{636}\u{627}\u{6cc} \u{622}\u{632}\u{627}\u{62f}\u{634}\u{62f}\u{647}\u{60c} \u{62f}\u{648}\u{628}\u{627}\u{631}\u{647} \u{62a}\u{62d}\u{644}\u{6cc}\u{644} \u{62d}\u{627}\u{641}\u{638}\u{647} \u{631}\u{627} \u{627}\u{62c}\u{631}\u{627} \u{6a9}\u{646}.';
    } catch (error) {
      return '\u{627}\u{646}\u{62f}\u{631}\u{648}\u{6cc}\u{62f} \u{627}\u{62c}\u{627}\u{632}\u{647} \u{62d}\u{630}\u{641} \u{627}\u{6cc}\u{646} \u{641}\u{627}\u{6cc}\u{644}\u{200c}\u{647}\u{627} \u{631}\u{627} \u{646}\u{62f}\u{627}\u{62f}: $error';
    }
  }

  List<Map<String, dynamic>> _mergeSearchFiles(
    List<Map<String, dynamic>> indexed,
    List<Map<String, dynamic>> picked,
  ) {
    final merged = <String, Map<String, dynamic>>{};
    for (final file in indexed) {
      final uri = file['uri']?.toString();
      if (uri != null && uri.isNotEmpty) {
        merged[uri] = Map<String, dynamic>.from(file);
      }
    }
    for (final file in picked) {
      final uri = file['uri']?.toString();
      if (uri == null || uri.isEmpty || merged.containsKey(uri)) continue;
      final mime = (file['mime'] ?? '').toString().toLowerCase();
      final path = (file['path'] ?? '').toString();
      final category = path.toLowerCase().contains('download')
          ? 'downloads'
          : mime.startsWith('video/')
              ? 'videos'
              : mime.startsWith('image/')
                  ? 'photos'
                  : mime.startsWith('audio/')
                      ? 'audio'
                      : 'other';
      merged[uri] = {
        ...file,
        'category': category,
        'modifiedAtMillis': (file['modifiedAtMillis'] as num?)?.toInt() ?? 0,
      };
    }
    return merged.values.toList();
  }

  Future<String> _handleFileSearch(String query) async {
    List<Map<String, dynamic>> files;
    try {
      files = await VoiceBridge.scanStorage();
      files = _mergeSearchFiles(files, await VoiceBridge.listPickedFiles());
    } catch (error) {
      return 'جست‌وجوی فایل ناموفق بود: $error';
    }
    final engine = FileSearchEngine();
    final criteria = engine.parse(query);
    var matches = engine.filter(files, criteria);
    if (matches.isEmpty) {
      if (!mounted) return 'عملیات لغو شد.';
      final choose = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('جست‌وجو در پوشهٔ دیگری؟'),
          content:
              const Text('در حافظهٔ فهرست‌شده یا پوشهٔ قبلی موردی پیدا نشد.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('انصراف')),
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('انتخاب پوشه')),
          ],
        ),
      );
      if (choose == true) {
        try {
          final selected = await VoiceBridge.pickDownloadsFolder();
          if (selected != null) {
            files =
                _mergeSearchFiles(files, await VoiceBridge.listPickedFiles());
            matches = engine.filter(files, criteria);
          }
        } catch (error) {
          return 'جست‌وجوی پوشه ناموفق بود: $error';
        }
      }
    }
    if (matches.isEmpty) {
      return 'در مکان‌های قابل‌دسترسی فایلی مطابق جست‌وجو پیدا نشد.';
    }
    if (!mounted) return 'عملیات لغو شد.';
    var sortMode = 'largest';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) {
          final sorted = [...matches];
          sorted.sort((a, b) {
            final asize = (a['size'] as num?)?.toInt() ?? 0;
            final bsize = (b['size'] as num?)?.toInt() ?? 0;
            final adate = (a['modifiedAtMillis'] as num?)?.toInt() ?? 0;
            final bdate = (b['modifiedAtMillis'] as num?)?.toInt() ?? 0;
            final aname = (a['name'] ?? '').toString().toLowerCase();
            final bname = (b['name'] ?? '').toString().toLowerCase();
            switch (sortMode) {
              case 'smallest':
                return asize.compareTo(bsize);
              case 'name':
                return aname.compareTo(bname);
              case 'newest':
                return bdate.compareTo(adate);
              case 'oldest':
                if (adate <= 0) return 1;
                if (bdate <= 0) return -1;
                return adate.compareTo(bdate);
              default:
                return bsize.compareTo(asize);
            }
          });
          return AlertDialog(
            title: Text('نتایج جست‌وجو (${matches.length})'),
            content: SizedBox(
              width: double.maxFinite,
              height: 420,
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('عبارت جست‌وجو: $query',
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                  ),
                  DropdownButton<String>(
                    isExpanded: true,
                    value: sortMode,
                    items: const [
                      DropdownMenuItem(
                          value: 'largest', child: Text('بزرگ‌ترین ابتدا')),
                      DropdownMenuItem(
                          value: 'smallest', child: Text('کوچک‌ترین ابتدا')),
                      DropdownMenuItem(
                          value: 'name', child: Text('نام: الف تا ی')),
                      DropdownMenuItem(
                          value: 'newest', child: Text('جدیدترین ابتدا')),
                      DropdownMenuItem(
                          value: 'oldest', child: Text('قدیمی‌ترین ابتدا')),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      sortMode = value;
                      refresh(() {});
                    },
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                        'نمایش ${sorted.length > 100 ? 100 : sorted.length} مورد از ${matches.length} فایل'),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: sorted.length > 100 ? 100 : sorted.length,
                      itemBuilder: (context, index) {
                        final file = sorted[index];
                        final modified =
                            (file['modifiedAtMillis'] as num?)?.toInt() ?? 0;
                        final dateLabel = modified <= 0
                            ? 'تاریخ نامشخص'
                            : DateTime.fromMillisecondsSinceEpoch(modified)
                                .toLocal()
                                .toString()
                                .split('.')
                                .first;
                        return ListTile(
                          dense: true,
                          title:
                              Text(file['name']?.toString() ?? 'Unknown file'),
                          subtitle: Text(
                              '${_formatBytes((file['size'] as num?)?.toInt() ?? 0)} | $dateLabel'),
                          trailing: const Icon(Icons.info_outline),
                          onTap: () => _showFileDetails(file),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => _browseSelectedFolder(),
                child: const Text('مرور پوشه‌ها'),
              ),
              TextButton(
                onPressed: () async {
                  try {
                    if (await VoiceBridge.pickDownloadsFolder() == null) return;
                    final merged = _mergeSearchFiles(
                        files, await VoiceBridge.listPickedFiles());
                    final updated = engine.filter(merged, criteria);
                    if (updated.isEmpty) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text(
                                  'در این پوشه فایل مطابق جست‌وجو پیدا نشد.')),
                        );
                      }
                      return;
                    }
                    files = merged;
                    matches = updated;
                    refresh(() {});
                  } catch (error) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content: Text('جست‌وجوی پوشه ناموفق بود: $error')),
                      );
                    }
                  }
                },
                child: const Text('جست‌وجو در پوشهٔ دیگر'),
              ),
              TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Close')),
            ],
          );
        },
      ),
    );
    final shown = matches.length > 100 ? 100 : matches.length;
    return 'Displayed $shown matching files.';
  }

  Future<void> _browseSelectedFolder() async {
    List<Map<String, dynamic>> files;
    try {
      files = await VoiceBridge.listPickedFiles();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('نمایش محتوای پوشه ناموفق بود: $error')),
        );
      }
      return;
    }
    if (files.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'ابتدا یک پوشه انتخاب کنید که فایل‌های آن قابل‌دسترسی باشند.')),
        );
      }
      return;
    }
    final root = files
            .map((file) => (file['path'] ?? '')
                .toString()
                .split('/')
                .where((part) => part.isNotEmpty)
                .firstOrNull)
            .whereType<String>()
            .firstOrNull ??
        '';
    if (root.isEmpty) return;
    var currentPath = root;
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) {
          final folders = <String>{};
          final currentFiles = <Map<String, dynamic>>[];
          for (final file in files) {
            final path = (file['path'] ?? '').toString();
            if (!path.startsWith('$currentPath/')) continue;
            final remainder = path.substring(currentPath.length + 1);
            if (remainder.isEmpty) continue;
            final slash = remainder.indexOf('/');
            if (slash >= 0) {
              folders.add(remainder.substring(0, slash));
            } else {
              currentFiles.add(file);
            }
          }
          currentFiles.sort(
              (a, b) => (a['name'] ?? '').toString().toLowerCase().compareTo(
                    (b['name'] ?? '').toString().toLowerCase(),
                  ));
          final segments = currentPath.split('/');
          return AlertDialog(
            title: const Text('مرورگر پوشه‌ها'),
            content: SizedBox(
              width: double.maxFinite,
              height: 430,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 4,
                    children: [
                      for (var i = 0; i < segments.length; i++)
                        TextButton(
                          onPressed: () => refresh(() {
                            currentPath = segments.take(i + 1).join('/');
                          }),
                          child: Text(segments[i]),
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: currentPath == root
                            ? null
                            : () => refresh(() {
                                  final parts = currentPath.split('/');
                                  currentPath =
                                      parts.take(parts.length - 1).join('/');
                                }),
                        icon: const Icon(Icons.arrow_upward),
                        label: const Text('رفتن به پوشهٔ بالاتر'),
                      ),
                      const Spacer(),
                      Text(
                          '\${folders.length} folders Â· \${currentFiles.length} files'),
                    ],
                  ),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final folder in folders.toList()..sort())
                          ListTile(
                            dense: true,
                            leading: const Icon(Icons.folder_outlined),
                            title: Text(folder),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => refresh(() {
                              currentPath = '$currentPath/$folder';
                            }),
                          ),
                        for (final file in currentFiles)
                          ListTile(
                            dense: true,
                            leading:
                                const Icon(Icons.insert_drive_file_outlined),
                            title: Text(file['name']?.toString() ?? 'File'),
                            subtitle: Text(_formatBytes(
                                (file['size'] as num?)?.toInt() ?? 0)),
                            onTap: () {
                              Navigator.pop(dialogContext);
                              _showFileDetails(file);
                            },
                          ),
                        if (folders.isEmpty && currentFiles.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text('No accessible items in this folder.'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  try {
                    if (await VoiceBridge.pickDownloadsFolder() == null) return;
                    final updated = await VoiceBridge.listPickedFiles();
                    if (updated.isEmpty) return;
                    files = updated;
                    final firstPath = (files.first['path'] ?? '').toString();
                    final firstRoot = firstPath
                        .split('/')
                        .where((part) => part.isNotEmpty)
                        .firstOrNull;
                    if (firstRoot != null) currentPath = firstRoot;
                    refresh(() {});
                  } catch (error) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content: Text('انتخاب پوشه ناموفق بود: $error')),
                      );
                    }
                  }
                },
                child: const Text('انتخاب پوشهٔ دیگر'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showFileDetails(Map<String, dynamic> file) async {
    final modified = (file['modifiedAtMillis'] as num?)?.toInt() ?? 0;
    final date = modified <= 0
        ? '\u{62a}\u{627}\u{631}\u{6cc}\u{62e} \u{646}\u{627}\u{645}\u{634}\u{62e}\u{635}'
        : DateTime.fromMillisecondsSinceEpoch(modified)
            .toLocal()
            .toString()
            .split('.')
            .first;
    final uri = file['uri']?.toString() ?? '';
    final mime = file['mime']?.toString() ?? 'نامشخص';
    final path = file['path']?.toString() ?? '';
    final size = _formatBytes((file['size'] as num?)?.toInt() ?? 0);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(file['name']?.toString() ?? 'جزئیات فایل'),
        content: SingleChildScrollView(
          child: SelectableText(
              'حجم: $size\nنوع: $mime\nدسته‌بندی: ${file['category'] ?? 'نامشخص'}\nآخرین تغییر: $date\nمسیر: ${path.isEmpty ? 'در دسترس نیست' : path}'),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final opened = await VoiceBridge.openMediaFile(uri);
              if (!mounted || !dialogContext.mounted) return;
              Navigator.pop(dialogContext);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(opened
                      ? '\u{641}\u{627}\u{6cc}\u{644} \u{628}\u{627} \u{628}\u{631}\u{646}\u{627}\u{645}\u{647} \u{645}\u{646}\u{627}\u{633}\u{628} \u{628}\u{627}\u{632} \u{634}\u{62f}.'
                      : '\u{628}\u{631}\u{627}\u{6cc} \u{627}\u{6cc}\u{646} \u{646}\u{648}\u{639} \u{641}\u{627}\u{6cc}\u{644} \u{628}\u{631}\u{646}\u{627}\u{645}\u{647} \u{645}\u{646}\u{627}\u{633}\u{628} \u{6cc}\u{627}\u{641}\u{62a} \u{646}\u{634}\u{62f} \u{6cc}\u{627} \u{641}\u{627}\u{6cc}\u{644} \u{642}\u{627}\u{628}\u{644} \u{641}\u{62a}\u{62d} \u{646}\u{6cc}\u{633}\u{62a}.')));
            },
            child: const Text('باز کردن'),
          ),
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close')),
        ],
      ),
    );
  }

  void _onRemoteChanged() {
    if (!mounted) return;
    setState(() {});
  }

  bool _isWindowsRequest(String value) {
    final text = value.toLowerCase();
    const terms = [
      'ویندوز',
      'کامپیوتر',
      'دسکتاپ',
      'لپ تاپ',
      'لپ‌تاپ',
      'اریو',
      'ario',
      'powershell',
      'پاورشل',
      'درایو c',
      'درایو d',
      'رجیستری',
      'تسک منیجر',
      'نوار وظیفه',
    ];
    return terms.any(text.contains);
  }

  Future<void> _runPhoneAction(String action) async {
    switch (action) {
      case 'apps':
        await _showAppLauncher();
        break;
      case 'duplicates':
        await _runDuplicateButton();
        break;
      case 'search':
        await _openFileSearchPrompt();
        break;
      case 'folders':
        await _browseSelectedFolder();
        break;
      case 'storage':
        await _runStorageButton();
        break;
    }
  }

  Future<void> _discoverArio() async {
    if (_remoteBusy) return;
    setState(() => _remoteBusy = true);
    try {
      final found = await _remoteClient.discover();
      if (!mounted) return;
      setState(() => _discoveredArio = found);
      if (found.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'ARIO در شبکه محلی پیدا نشد. مطمئن شوید برنامه ویندوز باز است و هر دو دستگاه به یک شبکه وصل‌اند.')),
        );
      }
    } finally {
      if (mounted) setState(() => _remoteBusy = false);
    }
  }

  Future<void> _connectToArio(ArioEndpoint endpoint) async {
    if (_remoteBusy) return;
    String? pairingCode;
    final paired = await _remoteClient.hasSavedPairing;
    if (!mounted) return;
    if (!paired) {
      final controller = TextEditingController();
      pairingCode = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('جفت‌سازی با ARIO'),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'کد شش‌رقمی نمایش‌داده‌شده در ویندوز',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, controller.text.trim()),
              child: const Text('ارسال درخواست اتصال'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (pairingCode == null || pairingCode.length != 6) return;
    }

    if (!mounted) return;
    setState(() => _remoteBusy = true);
    try {
      await _remoteClient.connect(endpoint, pairingCode: pairingCode);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('اتصال امن به ${endpoint.deviceName} برقرار شد.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('اتصال برقرار نشد: $error')),
      );
    } finally {
      if (mounted) setState(() => _remoteBusy = false);
    }
  }

  Future<void> _disconnectArio() async {
    await _remoteClient.disconnect();
  }

  Future<void> _showAIProviderSettings() async {
    const ids = ['gemini', 'groq', 'openrouter'];
    const labels = {
      'gemini': 'Google Gemini',
      'groq': 'Groq',
      'openrouter': 'OpenRouter (مدل‌های رایگان)',
    };
    final controllers = <String, TextEditingController>{};
    for (final id in ids) {
      controllers[id] = TextEditingController(
        text: await _providerSecrets.read(id) ?? '',
      );
    }
    if (!mounted) {
      for (final controller in controllers.values) {
        controller.dispose();
      }
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('اتصال سرویس‌های هوش مصنوعی'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'کلید هر سرویس را وارد کن. کلیدها فقط در حافظه امن دستگاه ذخیره می‌شوند. حداقل یک سرویس لازم است؛ AV هنگام خطا به سرویس بعدی می‌رود.',
              ),
              const SizedBox(height: 12),
              for (final id in ids) ...[
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(labels[id]!,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                const SizedBox(height: 5),
                TextField(
                  controller: controllers[id],
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    hintText: 'کلید دسترسی (API Key)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () async {
              for (final id in ids) {
                await _providerSecrets.write(id, controllers[id]!.text);
              }
              _aiProviderManager.resetCooldowns();
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تنظیمات سرویس‌ها ذخیره شد.')),
                );
              }
            },
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );
    for (final controller in controllers.values) {
      controller.dispose();
    }
  }

  Future<void> _send([String? value]) async {
    final text = (value ?? _input.text).trim();
    if (text.isEmpty) return;
    final windowsRequest = _isWindowsRequest(text);
    final intent = windowsRequest
        ? const AVIntent(AVIntentKind.general)
        : await _intentRouter.classifyWithMemory(text, _skillCache);
    String? phoneAction;
    if (!windowsRequest) {
      switch (intent.kind) {
        case AVIntentKind.duplicateSearch:
          phoneAction = 'duplicates';
          break;
        case AVIntentKind.fileSearch:
          phoneAction = 'search';
          break;
        case AVIntentKind.largeFileSearch:
        case AVIntentKind.storageBrowse:
        case AVIntentKind.storageCleanup:
          phoneAction = 'storage';
          break;
        case AVIntentKind.launchApp:
        case AVIntentKind.general:
          break;
      }
    }
    String response;
    if (intent.kind == AVIntentKind.launchApp &&
        intent.appKey != null &&
        !windowsRequest) {
      final opened = await VoiceBridge.launchApp(intent.appKey!);
      final appName =
          intent.appKey == 'instagram' ? '??????????' : intent.appKey!;
      response = opened
          ? '?????? $appName ??? ??.'
          : '?????? $appName ??? ???? ???? ??? ?? ????? ???????? ???? ?????.';
    } else if (phoneAction != null) {
      response = '???????? ?? ??? ??? ???? ???? ??????.';
    } else if (!windowsRequest) {
      final aiResponse = await _aiProviderManager.generate(text);
      response = aiResponse?.text ?? _localCommandEngine.reply(text);
      if (aiResponse != null) {
        _status = 'پاسخ از سرویس ' + aiResponse.providerId + ' دریافت شد.';
      }
    } else if (!_remoteClient.isConnected) {
      response =
          '???? ????? ??? ??????? ??????? ????? ????? ARIO ?? ?? ??? ????? ?????? ??.';
    } else {
      try {
        final result = await _remoteClient.sendCommand(text);
        response = result.message;
        _status = result.success
            ? '??????? ?? ???? ARIO ???? ??.'
            : 'ARIO ??????? ??????? ?? ???? ???: ' + result.status;
      } catch (error) {
        response = '????? ??????? ?? ???? ARIO ?????? ???: $error';
        _status = _remoteClient.connectionMessage;
      }
    }
    if (!mounted) return;
    setState(() {
      _messages.add(_ChatMessage(text, true));
      _messages.add(_ChatMessage(response, false));
    });
    _input.clear();
    _lastVoiceText = '';
    if (phoneAction != null) await _runPhoneAction(phoneAction);
    if (_liveConversation && mounted) {
      // Live mode continuously captures user speech; assistant replies remain text.
      await _startListeningWhenReady();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _openFileSearchPrompt() async {
    final controller = TextEditingController();
    final query = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('جست‌وجوی فایل'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(
            hintText: 'مثلاً فایل‌های PDF بزرگ‌تر از ۲۰ مگابایت',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (value) => Navigator.pop(dialogContext, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('جست‌وجو'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (query != null && query.trim().isNotEmpty) {
      final response = await _handleFileSearch(query);
      if (!mounted) return;
      setState(() {
        _messages.add(_ChatMessage(query, true));
        _messages.add(_ChatMessage(response, false));
      });
    }
  }

  Future<void> _showAppLauncher() async {
    const apps = <(String, String, IconData)>[
      ('مرورگر Chrome', 'chrome', Icons.language),
      ('دوربین', 'camera', Icons.camera_alt_outlined),
      ('تنظیمات', 'settings', Icons.settings_outlined),
      ('تماس تلفنی', 'phone', Icons.call_outlined),
      ('پیام‌ها', 'messages', Icons.sms_outlined),
      ('نقشه‌ها', 'maps', Icons.map_outlined),
      ('تنظیم صدای فارسی', 'tts_settings', Icons.record_voice_over_outlined),
      ('آزمایش صدای فارسی', 'tts_test', Icons.volume_up_outlined),
      ('YouTube', 'youtube', Icons.play_circle_outline),
      ('WhatsApp', 'whatsapp', Icons.chat_outlined),
      ('Instagram', 'instagram', Icons.camera_alt_outlined),
    ];
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: const Color(0xFF0B1B36),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('برنامه‌های گوشی',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFE5F0FF))),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount:
                    MediaQuery.sizeOf(sheetContext).width < 360 ? 3 : 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: apps
                    .map((app) => InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () async {
                            if (app.$2 == 'tts_test') {
                              final messenger = ScaffoldMessenger.of(context);
                              Navigator.pop(sheetContext);
                              final status = await VoiceBridge.getTtsStatus();
                              final available = status['ready'] == true &&
                                  status['persianAvailable'] == true;
                              if (!available) {
                                await VoiceBridge.openTtsSettings();
                                if (!mounted) return;
                                messenger.showSnackBar(
                                  const SnackBar(
                                      content: Text(
                                          'صدای فارسی آماده نیست. زبان فارسی را در تنظیمات تبدیل متن به گفتار نصب کنید و دوباره برگردید.')),
                                );
                              } else {
                                setState(() {
                                  _speaking = true;
                                  _status = 'در حال پخش آزمایشی صدای فارسی...';
                                });
                                final spoken = await VoiceBridge.speak(
                                        '\u0633\u0644\u0627\u0645\u060c \u0627\u06cc\u0646 \u0622\u0632\u0645\u0627\u06cc\u0634 \u0635\u062f\u0627\u06cc \u0641\u0627\u0631\u0633\u06cc \u062f\u0633\u062a\u06cc\u0627\u0631 \u0622\u0648\u0627\u06cc \u0627\u0633\u062a.')
                                    .catchError((Object error) {
                                  if (mounted) {
                                    setState(() {
                                      _speaking = false;
                                      _status = 'خطا در پخش صدای فارسی: $error';
                                    });
                                  }
                                  return false;
                                });
                                if (!mounted) return;
                                if (!spoken) {
                                  setState(() {
                                    _speaking = false;
                                    _status = 'شروع پخش صدای فارسی ناموفق بود.';
                                  });
                                }
                                messenger.showSnackBar(SnackBar(
                                    content: Text(spoken
                                        ? 'آزمایش صدای فارسی شروع شد.'
                                        : 'پخش آزمایشی صدای فارسی شروع نشد.')));
                              }
                              return;
                            }
                            Navigator.pop(sheetContext);
                            final opened = await VoiceBridge.launchApp(app.$2);
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(opened
                                  ? '${app.$1} باز شد.'
                                  : 'باز کردن ${app.$1} ممکن نشد.'),
                            ));
                          },
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              CircleAvatar(
                                radius: 25,
                                backgroundColor: const Color(0xFF12366A),
                                foregroundColor: const Color(0xFFB8D5FF),
                                child: Icon(app.$3, size: 25),
                              ),
                              const SizedBox(height: 7),
                              Text(app.$1,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      fontSize: 11, color: Color(0xFFB8D5FF))),
                            ],
                          ),
                        ))
                    .toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showToolsPanel() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF07152D),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
          child: SizedBox(
            height: 360,
            child: GridView.count(
              crossAxisCount: 2,
              mainAxisSpacing: 9,
              crossAxisSpacing: 9,
              childAspectRatio: 2.25,
              children: [
                _FeatureActionCard(
                  icon: Icons.search_rounded,
                  title: 'جست‌وجوی فایل',
                  subtitle: 'نام، نوع و حجم فایل',
                  color: const Color(0xFF2D6FD0),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _openFileSearchPrompt();
                  },
                ),
                _FeatureActionCard(
                  icon: Icons.storage_rounded,
                  title: 'تحلیل حافظه',
                  subtitle: 'فضای اشغال‌شده گوشی',
                  color: const Color(0xFF377FE6),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _runStorageButton();
                  },
                ),
                _FeatureActionCard(
                  icon: Icons.cleaning_services_rounded,
                  title: 'پاک‌سازی حافظه',
                  subtitle: 'پیشنهادهای امن پاک‌سازی',
                  color: const Color(0xFF377FE6),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _runStorageButton();
                  },
                ),
                _FeatureActionCard(
                  icon: Icons.copy_all_rounded,
                  title: 'فایل‌های تکراری',
                  subtitle: 'بررسی و انتخاب موارد',
                  color: const Color(0xFF547CB5),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _runDuplicateButton();
                  },
                ),
                _FeatureActionCard(
                  icon: Icons.folder_open_rounded,
                  title: 'مرور پوشه‌ها',
                  subtitle: 'دیدن فایل‌های پوشه',
                  color: const Color(0xFF377FE6),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _browseSelectedFolder();
                  },
                ),
                _FeatureActionCard(
                  icon: Icons.apps_rounded,
                  title: 'برنامه‌های گوشی',
                  subtitle: 'باز کردن برنامه‌ها',
                  color: const Color(0xFF2D6FD0),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _showAppLauncher();
                  },
                ),
                _FeatureActionCard(
                  icon: Icons.mic_rounded,
                  title: 'فرمان صوتی',
                  subtitle: 'شروع و توقف ضبط',
                  color: const Color(0xFF3A78D5),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _toggleMic();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _runStorageButton() async {
    const request = 'فضای ذخیره‌سازی گوشی را بررسی کن و گزارش بده';
    final response = await _handleStorageAnalysis();
    if (!mounted) return;
    setState(() {
      _messages.add(const _ChatMessage(request, true));
      _messages.add(_ChatMessage(response, false));
    });
  }

  Future<void> _runDuplicateButton() async {
    await _reviewDuplicates();
  }

  @override
  void dispose() {
    _silenceTimer?.cancel();
    _subscription?.cancel();
    _remoteClient.removeListener(_onRemoteChanged);
    _remoteClient.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Row(children: [
            CircleAvatar(
              backgroundColor: Color(0xFF12366A),
              foregroundColor: Colors.white,
              child: Text('AV', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
            SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('AV Android',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              Text('دستیار هوشمند فارسی',
                  style: TextStyle(fontSize: 11, color: Color(0xFF8FB8F4))),
            ]),
          ]),
          actions: [
            if (Theme.of(context).platform == TargetPlatform.windows)
              IconButton(
                tooltip: 'شناخت معنایی پنجرهٔ فعال',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                onPressed: _inspectWindowsContext,
                icon: const Icon(Icons.document_scanner_outlined, size: 19),
              ),
            IconButton(
              tooltip: 'تنظیم سرویس‌های هوش مصنوعی',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              onPressed: _showAIProviderSettings,
              icon: const Icon(Icons.cloud_sync_rounded, size: 19),
            ),
            IconButton(
              tooltip: 'برنامه‌های گوشی',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              onPressed: _showAppLauncher,
              icon: const Icon(Icons.apps_rounded, size: 19),
            ),
            IconButton(
              tooltip: 'ابزارهای دستیار',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
              onPressed: _showToolsPanel,
              icon: const Icon(Icons.more_vert_rounded, size: 19),
            ),
          ],
        ),
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [Color(0xFF0A2144), Color(0xFF102F5C), Color(0xFF081A33)],
            ),
          ),
          child: Stack(children: [
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _AVDotWavePainter()),
              ),
            ),
            Column(children: [
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B1D3A),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: const Color(0xFF1768D9)),
                ),
                child: Row(children: [
                  Icon(
                      _listening
                          ? Icons.graphic_eq
                          : Icons.waving_hand_outlined,
                      color: const Color(0xFF48A4FF)),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(_status,
                        style: const TextStyle(
                            fontSize: 12, color: Color(0xFFC1D8FA))),
                  ),
                  if (_ready)
                    const Icon(Icons.check_circle,
                        color: Color(0xFF4D9AFF), size: 18)
                  else if (_loading)
                    const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2)),
                ]),
              ),
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B1B36),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: const Color(0xFF1768D9)),
                ),
                child: Column(
                  children: [
                    Row(children: [
                      Icon(
                        _remoteClient.isConnected
                            ? Icons.desktop_windows_rounded
                            : Icons.desktop_access_disabled_rounded,
                        color: _remoteClient.isConnected
                            ? const Color(0xFF48A4FF)
                            : const Color(0xFF789099),
                        size: 19,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _remoteClient.connectionMessage,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFC1D8FA),
                          ),
                        ),
                      ),
                      if (_remoteClient.isConnected)
                        TextButton(
                          onPressed: _disconnectArio,
                          child: const Text('قطع اتصال'),
                        )
                      else
                        TextButton.icon(
                          onPressed: _remoteBusy ? null : _discoverArio,
                          icon: _remoteBusy
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.search, size: 16),
                          label: const Text('پیدا کردن ARIO'),
                        ),
                    ]),
                    if (_discoveredArio.isNotEmpty)
                      ..._discoveredArio.map((endpoint) => ListTile(
                            dense: true,
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 4),
                            title: Text(endpoint.deviceName,
                                style: const TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w700)),
                            subtitle: Text(
                              '${endpoint.address}:${endpoint.port}  •  WSS/TLS',
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(fontSize: 10),
                            ),
                            trailing: TextButton(
                              onPressed: _remoteBusy
                                  ? null
                                  : () => _connectToArio(endpoint),
                              child: const Text('اتصال'),
                            ),
                          )),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 5),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text('گفت‌وگو',
                          style: TextStyle(
                              color: Color(0xFFE5F0FF),
                              fontSize: 15,
                              fontWeight: FontWeight.w800)),
                    ),
                    if (_liveConversation)
                      Text(
                          _speaking
                              ? 'در حال پخش پاسخ...'
                              : 'مکالمهٔ زنده فعال',
                          style: const TextStyle(
                              color: Color(0xFF9FC4FF), fontSize: 11)),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
                  itemCount: _messages.length,
                  itemBuilder: (context, index) {
                    final message = _messages[index];
                    final user = message.fromUser;
                    return Align(
                      alignment:
                          user ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * 0.84,
                        ),
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: user
                              ? const Color(0xFF12366A)
                              : const Color(0xFF0B1B36),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: user
                                ? const Color(0xFF2860A8)
                                : const Color(0xFF183C70),
                          ),
                        ),
                        child: Text(message.text,
                            style: const TextStyle(
                                height: 1.6, color: Color(0xFFE4F0FF))),
                      ),
                    );
                  },
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 7, 12, 10),
                  child: Row(children: [
                    IconButton(
                      tooltip: 'توقف پخش صدا',
                      onPressed: _speaking ? _stopSpeech : null,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.stop_circle_outlined),
                    ),
                    IconButton.filled(
                      tooltip: _listening ? 'پایان ضبط صدا' : 'شروع فرمان صوتی',
                      onPressed: _toggleMic,
                      style: IconButton.styleFrom(
                        backgroundColor: _listening
                            ? const Color(0xFFD94B4B)
                            : const Color(0xFF087BFF),
                        foregroundColor: Colors.white,
                        elevation: 8,
                        shadowColor: const Color(0xFF168BFF),
                        shape: const CircleBorder(),
                        minimumSize: const Size(56, 56),
                      ),
                      icon: Icon(
                          _listening ? Icons.stop_rounded : Icons.mic_rounded),
                    ),
                    const SizedBox(width: 5),
                    IconButton.filled(
                      tooltip: _liveConversation
                          ? 'پایان گفت‌وگوی زنده'
                          : 'شروع گفت‌وگوی زنده',
                      onPressed: _toggleLiveConversation,
                      style: IconButton.styleFrom(
                        backgroundColor: _liveConversation
                            ? const Color(0xFF164C9D)
                            : const Color(0xFF12366A),
                        foregroundColor: _liveConversation
                            ? Colors.white
                            : const Color(0xFF9FC4FF),
                        minimumSize: const Size(44, 50),
                      ),
                      icon: Icon(
                        _liveConversation
                            ? Icons.graphic_eq_rounded
                            : Icons.headset_mic_rounded,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: TextField(
                        controller: _input,
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.right,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        style: const TextStyle(color: Color(0xFFE5F0FF)),
                        decoration: InputDecoration(
                          hintText: 'پیامت رو بنویس...',
                          hintStyle: const TextStyle(color: Color(0xFF8FB8F4)),
                          filled: true,
                          fillColor: const Color(0xFF0B1B36),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide:
                                const BorderSide(color: Color(0xFF1B5DB8)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide:
                                const BorderSide(color: Color(0xFF1B5DB8)),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 13),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: 'ارسال پیام',
                      onPressed: _send,
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFF075FE8),
                        minimumSize: const Size(50, 50),
                      ),
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ]),
                ),
              ),
            ]),
          ]),
        ),
      );
}

class _AVDotWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    for (var row = 0; row < 13; row++) {
      for (var column = 0; column < 23; column++) {
        final t = column / 22;
        final x = size.width * (0.54 + t * 0.43);
        final y = size.height * (0.02 + row * 0.018) +
            math.sin(t * math.pi * 2.2 + row * 0.16) * 13;
        final radius = 0.7 + (1 - t) * 1.25;
        paint.color =
            const Color(0xFF168BFF).withValues(alpha: 0.08 + (1 - t) * 0.28);
        canvas.drawCircle(Offset(x, y), radius, paint);
      }
    }
    for (var row = 0; row < 10; row++) {
      for (var column = 0; column < 22; column++) {
        final t = column / 21;
        final x = size.width * (0.01 + t * 0.36);
        final y = size.height * (0.90 + row * 0.012) -
            math.sin(t * math.pi * 2.0 + row * 0.12) * 9;
        paint.color =
            const Color(0xFF168BFF).withValues(alpha: 0.07 + t * 0.22);
        canvas.drawCircle(Offset(x, y), 0.8 + t * 1.1, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AVDotWavePainter oldDelegate) => false;
}

class _FeatureActionCard extends StatelessWidget {
  const _FeatureActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0xFF0B1B36),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF1B5DB8)),
            ),
            child: Row(children: [
              CircleAvatar(
                radius: 21,
                backgroundColor: color.withValues(alpha: 0.12),
                foregroundColor: color,
                child: Icon(icon, size: 22),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Color(0xFFE5F0FF),
                            fontSize: 12,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Color(0xFF71868D), fontSize: 10)),
                  ],
                ),
              ),
              Icon(Icons.chevron_left_rounded, color: color, size: 19),
            ]),
          ),
        ),
      );
}

class _ChatMessage {
  const _ChatMessage(this.text, this.fromUser);
  final String text;
  final bool fromUser;
}
