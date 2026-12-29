import 'dart:async';
import 'package:flutter/material.dart';
import 'services/local_command_engine.dart';
import 'services/voice_bridge.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AVCoreApp());
}

class AVCoreApp extends StatelessWidget {
  const AVCoreApp({super.key});

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF9B8CFF);
    return MaterialApp(
      title: 'AV',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
          fontFamily: 'AVArabic',
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF10111A),
        colorScheme: ColorScheme.fromSeed(seedColor: accent, brightness: Brightness.dark, surface: const Color(0xFF1B1D2B)),
      ),
      home: const Directionality(textDirection: TextDirection.rtl, child: AVAssistantHome()),
    );
  }
}

class AVAssistantHome extends StatefulWidget {
  const AVAssistantHome({super.key});
  @override
  State<AVAssistantHome> createState() => _AVAssistantHomeState();
}

class _AVAssistantHomeState extends State<AVAssistantHome> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _engine = LocalCommandEngine();
  final List<_ChatMessage> _messages = [
    const _ChatMessage(text: 'سلام! من AV هستم. می‌توانی پیام بنویسی یا با میکروفن فرمان بدهی. پردازش فرمان‌های پایه روی خود دستگاه انجام می‌شود.', fromUser: false),
  ];
  StreamSubscription<Map<String, dynamic>>? _voiceSubscription;
  bool _listening = false;
  bool _offlineVoiceAvailable = false;
  String _status = 'در حال بررسی قابلیت تشخیص گفتار آفلاین...';

  @override
  void initState() {
    super.initState();
    _voiceSubscription = VoiceBridge.events.listen(_onVoiceEvent, onError: (_) => _setStatus('ارتباط صوتی با سیستم برقرار نشد.'));
    _checkVoice();
  }

  Future<void> _checkVoice() async {
    try {
      setState(() => _status = 'در حال آماده‌سازی مدل فارسی آفلاین...');
      await VoiceBridge.initialize();
      final available = await VoiceBridge.canListenOffline();
      if (!mounted) return;
      setState(() {
        _offlineVoiceAvailable = available;
        _status = available ? 'مدل فارسی آفلاین آماده است' : 'مدل فارسی در حال بارگذاری است...';
      });
    } catch (_) {
      _setStatus('بارگذاری مدل گفتار فارسی ناموفق بود.');
    }
  }

  void _onVoiceEvent(Map<String, dynamic> event) {
    if (!mounted) return;
    final type = event['type']?.toString();
    if (type == 'model_loading') {
      setState(() { _offlineVoiceAvailable = false; _status = 'در حال آماده‌سازی مدل فارسی آفلاین...'; });
    } else if (type == 'model_ready') {
      setState(() { _offlineVoiceAvailable = true; _status = 'مدل فارسی آفلاین آماده است'; });
    } else if (type == 'listening') {
      setState(() { _listening = true; _status = 'در حال شنیدن...'; });
    } else if (type == 'partial') {
      final text = event['text']?.toString() ?? '';
      if (text.isNotEmpty) _input.text = text;
    } else if (type == 'result') {
      final text = event['text']?.toString() ?? '';
      setState(() { _listening = false; _status = 'گفتار دریافت شد'; });
      if (text.isNotEmpty) { _input.text = text; _send(text); }
    } else if (type == 'error') {
      setState(() { _listening = false; _status = event['message']?.toString() ?? 'خطا در تشخیص گفتار'; });
    } else if (type == 'ended') {
      setState(() { _listening = false; _status = 'آماده دریافت فرمان'; });
    }
  }

  void _setStatus(String value) { if (mounted) setState(() => _status = value); }

  Future<void> _toggleMic() async {
    if (_listening) { await VoiceBridge.stopListening(); return; }
    if (!_offlineVoiceAvailable) {
      _setStatus('تشخیص گفتار آفلاین سیستم آماده نیست؛ فعلاً از ورودی متن استفاده کن.');
      return;
    }
    try { await VoiceBridge.startListening(); }
    catch (_) { _setStatus('شروع میکروفن ناموفق بود. مجوز میکروفن را بررسی کن.'); }
  }

  void _send([String? value]) {
    final text = (value ?? _input.text).trim();
    if (text.isEmpty) return;
    setState(() {
      _messages.add(_ChatMessage(text: text, fromUser: true));
      _messages.add(_ChatMessage(text: _engine.reply(text), fromUser: false));
    });
    _input.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  @override
  void dispose() {
    _voiceSubscription?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF171827),
        title: const Row(children: [
          CircleAvatar(backgroundColor: Color(0xFF6558D8), child: Text('AV', style: TextStyle(fontWeight: FontWeight.w900))),
          SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('دستیار AV', style: TextStyle(fontWeight: FontWeight.w800)),
            Text('دستیار فارسی آفلاین', style: TextStyle(fontSize: 11, color: Colors.white60)),
          ]),
        ]),
      ),
      body: Column(children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(14, 12, 14, 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFF202139), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF49436F))),
          child: Row(children: [
            Icon(_listening ? Icons.graphic_eq : Icons.shield_outlined, color: const Color(0xFFB7AAFF)),
            const SizedBox(width: 9),
            Expanded(child: Text(_status, style: const TextStyle(fontSize: 12))),
            if (_offlineVoiceAvailable) const Icon(Icons.check_circle, color: Color(0xFF65C9B5), size: 18),
          ]),
        ),
        Expanded(child: ListView.builder(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
          itemCount: _messages.length,
          itemBuilder: (context, index) {
            final message = _messages[index];
            return Align(
              alignment: message.fromUser ? Alignment.centerLeft : Alignment.centerRight,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 310),
                margin: const EdgeInsets.symmetric(vertical: 5),
                padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                decoration: BoxDecoration(color: message.fromUser ? const Color(0xFF39345F) : const Color(0xFF202333), borderRadius: BorderRadius.circular(17)),
                child: Text(message.text, style: const TextStyle(height: 1.65)),
              ),
            );
          },
        )),
        SafeArea(top: false, child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Row(children: [
            IconButton.filled(
              onPressed: _toggleMic,
              style: IconButton.styleFrom(backgroundColor: _listening ? Colors.redAccent : const Color(0xFF6558D8), minimumSize: const Size(50, 50)),
              icon: Icon(_listening ? Icons.stop_rounded : Icons.mic_rounded),
            ),
            const SizedBox(width: 8),
            Expanded(child: TextField(
              controller: _input,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(hintText: 'پیامت را بنویس...', filled: true, fillColor: const Color(0xFF202333), border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13)),
            )),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _send,
              style: IconButton.styleFrom(backgroundColor: const Color(0xFF268F80), minimumSize: const Size(50, 50)),
              icon: const Icon(Icons.send_rounded),
            ),
          ]),
        )),
      ]),
    );
  }
}

class _ChatMessage {
  const _ChatMessage({required this.text, required this.fromUser});
  final String text;
  final bool fromUser;
}
