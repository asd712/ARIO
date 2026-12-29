import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class ArioEndpoint {
  const ArioEndpoint({
    required this.address,
    required this.port,
    required this.fingerprint,
    required this.deviceId,
    required this.deviceName,
    required this.path,
  });

  final String address;
  final int port;
  final String fingerprint;
  final String deviceId;
  final String deviceName;
  final String path;

  factory ArioEndpoint.fromDiscovery(
      Map<String, dynamic> json, String sourceAddress) {
    return ArioEndpoint(
      address: sourceAddress,
      port: (json['tcpPort'] as num).toInt(),
      fingerprint: (json['tlsSha256'] ?? '')
          .toString()
          .replaceAll(':', '')
          .toUpperCase(),
      deviceId: (json['deviceId'] ?? '').toString(),
      deviceName: (json['deviceName'] ?? 'ARIO').toString(),
      path: (json['path'] ?? '/ario/v1').toString(),
    );
  }
}

class ArioCommandResult {
  const ArioCommandResult({
    required this.success,
    required this.status,
    required this.message,
  });

  final bool success;
  final String status;
  final String message;
}

class ArioRemoteClient extends ChangeNotifier {
  static const int discoveryPort = 45870;
  static const String discoveryRequest = 'ARIO_DISCOVER_V1';
  static const String protocolName = 'ario.remote.v1';

  static const _storage = FlutterSecureStorage();
  static const _deviceIdStorageKey = 'ario.remote.deviceId';
  static const _deviceKeyStorageKey = 'ario.remote.deviceKey';
  static const _endpointStorageKey = 'ario.remote.lastEndpoint';

  final Map<String, Completer<ArioCommandResult>> _pendingCommands = {};
  final Random _random = Random.secure();

  RawDatagramSocket? _discoverySocket;
  WebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  Timer? _reconnectTimer;
  Completer<void>? _connectionCompleter;
  ArioEndpoint? _endpoint;
  String? _deviceId;
  String? _deviceName;
  List<int>? _deviceKey;
  bool _keepAlive = false;
  bool _paired = false;
  bool _authenticated = false;
  bool _discovering = false;
  int _reconnectAttempts = 0;
  String _connectionMessage = 'اتصال به ARIO برقرار نیست.';
  Map<String, dynamic> _status = {};

  bool get isConnected =>
      _authenticated && _socket?.readyState == WebSocket.open;
  bool get isDiscovering => _discovering;
  String get connectionMessage => _connectionMessage;
  Map<String, dynamic> get status => Map.unmodifiable(_status);
  ArioEndpoint? get endpoint => _endpoint;

  Future<bool> get hasSavedPairing async =>
      await _storage.read(key: _deviceKeyStorageKey) != null;

  Future<void> autoReconnect() async {
    final savedText = await _storage.read(key: _endpointStorageKey);
    if (savedText == null) return;
    try {
      final savedJson = jsonDecode(savedText) as Map<String, dynamic>;
      final saved = ArioEndpoint(
        address: savedJson['address'].toString(),
        port: (savedJson['port'] as num).toInt(),
        fingerprint: savedJson['fingerprint'].toString(),
        deviceId: savedJson['deviceId'].toString(),
        deviceName: savedJson['deviceName'].toString(),
        path: savedJson['path'].toString(),
      );
      final discovered = await discover();
      final current = discovered
          .where((item) => item.deviceId == saved.deviceId)
          .firstOrNull;
      await connect(current ?? saved);
    } catch (error) {
      _connectionMessage = 'اتصال مجدد خودکار ناموفق بود: $error';
      notifyListeners();
    }
  }

  Future<List<ArioEndpoint>> discover(
      {Duration timeout = const Duration(seconds: 4)}) async {
    if (_discovering) return const [];
    _discovering = true;
    _connectionMessage = 'در حال جست‌وجوی ARIO در شبکه محلی…';
    notifyListeners();

    final found = <String, ArioEndpoint>{};
    RawDatagramSocket? socket;
    Timer? timer;
    try {
      socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        0,
        reuseAddress: true,
      );
      _discoverySocket = socket;
      socket.broadcastEnabled = true;

      final done = Completer<void>();
      timer = Timer(timeout, () {
        if (!done.isCompleted) done.complete();
      });

      socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = socket!.receive();
        if (datagram == null) return;
        try {
          final decoded = jsonDecode(utf8.decode(datagram.data));
          if (decoded is! Map<String, dynamic> ||
              decoded['service'] != 'ario.remote' ||
              decoded['protocol'] != protocolName ||
              decoded['version'] != 1) {
            return;
          }
          final endpoint =
              ArioEndpoint.fromDiscovery(decoded, datagram.address.address);
          if (endpoint.fingerprint.length != 64 ||
              endpoint.port < 1 ||
              endpoint.port > 65535) {
            return;
          }
          found[endpoint.deviceId] = endpoint;
        } catch (_) {}
      });

      socket.send(
        utf8.encode(discoveryRequest),
        InternetAddress('255.255.255.255'),
        discoveryPort,
      );
      await done.future;
    } catch (error) {
      _connectionMessage = 'جست‌وجوی شبکه ناموفق بود: $error';
    } finally {
      timer?.cancel();
      socket?.close();
      _discoverySocket = null;
      _discovering = false;
      if (found.isEmpty && _connectionMessage.startsWith('در حال جست‌وجو')) {
        _connectionMessage = 'ARIO در شبکه محلی پیدا نشد.';
      } else if (found.isNotEmpty) {
        _connectionMessage = 'تعداد ${found.length} نمونه ARIO پیدا شد.';
      }
      notifyListeners();
    }
    return found.values.toList(growable: false);
  }

  Future<void> connect(ArioEndpoint endpoint, {String? pairingCode}) async {
    _validateEndpoint(endpoint);
    _endpoint = endpoint;
    await _storage.write(
        key: _endpointStorageKey,
        value: jsonEncode({
          'address': endpoint.address,
          'port': endpoint.port,
          'fingerprint': endpoint.fingerprint,
          'deviceId': endpoint.deviceId,
          'deviceName': endpoint.deviceName,
          'path': endpoint.path,
        }));
    _keepAlive = true;
    _reconnectAttempts = 0;
    _reconnectTimer?.cancel();

    if (pairingCode != null && pairingCode.trim().isNotEmpty) {
      _clearDeviceKey();
      _deviceId = await _loadOrCreateDeviceId();
      _deviceName = 'AV Android';
      _deviceKey = _randomBytes(32);
      _paired = false;
    } else {
      _clearDeviceKey();
      _deviceId = await _storage.read(key: _deviceIdStorageKey);
      final encodedKey = await _storage.read(key: _deviceKeyStorageKey);
      if (_deviceId == null || encodedKey == null) {
        throw StateError(
            'این گوشی هنوز با ARIO جفت نشده است؛ کد جفت‌سازی لازم است.');
      }
      _deviceName = 'AV Android';
      _deviceKey = base64Decode(encodedKey);
      if (_deviceKey!.length != 32) {
        throw StateError(
            'کلید ذخیره‌شده معتبر نیست؛ جفت‌سازی دوباره لازم است.');
      }
      _paired = true;
    }

    await _openSocket(pairingCode: pairingCode?.trim());
  }

  Future<void> _openSocket({String? pairingCode}) async {
    final endpoint = _endpoint;
    final deviceId = _deviceId;
    final key = _deviceKey;
    if (endpoint == null || deviceId == null || key == null) {
      throw StateError('اطلاعات اتصال ARIO کامل نیست.');
    }

    _validateEndpoint(endpoint);
    _authenticated = false;
    _connectionMessage = 'در حال برقراری ارتباط امن با ${endpoint.deviceName}…';
    notifyListeners();

    final httpClient = HttpClient();
    httpClient.badCertificateCallback = (certificate, host, port) {
      final actual = sha256.convert(certificate.der).toString().toUpperCase();
      return host == endpoint.address &&
          port == endpoint.port &&
          actual == endpoint.fingerprint;
    };

    try {
      final socket = await WebSocket.connect(
        'wss://${endpoint.address}:${endpoint.port}${endpoint.path}',
        customClient: httpClient,
      ).timeout(const Duration(seconds: 12));
      httpClient.close(force: false);
      socket.pingInterval = const Duration(seconds: 15);
      _socket = socket;
      _subscription = socket.listen(
        (message) => unawaited(_handleMessage(message)),
        onError: (Object error) => _handleSocketEnd(error),
        onDone: () => _handleSocketEnd(null),
        cancelOnError: true,
      );

      _connectionCompleter = Completer<void>();
      if (pairingCode != null) {
        socket.add(jsonEncode({
          'type': 'pair.request',
          'deviceId': deviceId,
          'deviceName': _deviceName,
          'pairingCode': pairingCode,
          'clientKey': base64Encode(key),
        }));
      } else {
        socket.add(jsonEncode({
          'type': 'auth.start',
          'deviceId': deviceId,
        }));
      }

      await _connectionCompleter!.future.timeout(const Duration(seconds: 30));
      _reconnectAttempts = 0;
      _connectionMessage = 'اتصال امن به ARIO برقرار است.';
      notifyListeners();
    } catch (error) {
      httpClient.close(force: true);
      if (pairingCode != null && !_paired) _clearDeviceKey();
      _authenticated = false;
      _connectionMessage = 'اتصال به ARIO ناموفق بود: $error';
      notifyListeners();
      if (_keepAlive && _paired && _deviceKey != null && pairingCode == null) {
        _scheduleReconnect();
      }
      rethrow;
    }
  }

  Future<void> _handleMessage(dynamic raw) async {
    if (raw is! String || raw.length > 65536) {
      await _socket?.close(
          WebSocketStatus.messageTooBig, 'message too large or invalid');
      return;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      final type = decoded['type']?.toString();

      if (type == 'auth.challenge') {
        final deviceId = decoded['deviceId'].toString();
        final challenge = decoded['challenge']?.toString() ?? '';
        if (deviceId != _deviceId ||
            challenge.length < 16 ||
            challenge.length > 256 ||
            _deviceKey == null) {
          await _socket?.close(WebSocketStatus.protocolError,
              'invalid authentication challenge');
          return;
        }
        final issuedAt = DateTime.now().toUtc().millisecondsSinceEpoch;
        final signature = _sign(
          _deviceKey!,
          '$deviceId\n$challenge\n$issuedAt',
        );
        _socket?.add(jsonEncode({
          'type': 'auth.proof',
          'deviceId': deviceId,
          'issuedAt': issuedAt,
          'signature': signature,
        }));
        return;
      }

      if (type == 'pair.accepted') {
        await _storage.write(key: _deviceIdStorageKey, value: _deviceId);
        await _storage.write(
            key: _deviceKeyStorageKey, value: base64Encode(_deviceKey!));
        _paired = true;
        _authenticated = true;
        _connectionMessage = 'گوشی با موفقیت با ARIO جفت شد.';
        _completeConnection();
        notifyListeners();
        return;
      }

      if (type == 'auth.accepted') {
        _authenticated = true;
        _connectionMessage = 'اتصال امن به ARIO برقرار است.';
        _completeConnection();
        notifyListeners();
        return;
      }

      if (type == 'status') {
        _status = decoded;
        notifyListeners();
        return;
      }

      if (type == 'command.result') {
        final requestId = decoded['requestId']?.toString();
        final completer =
            requestId == null ? null : _pendingCommands.remove(requestId);
        if (completer != null && !completer.isCompleted) {
          completer.complete(ArioCommandResult(
            success: decoded['success'] == true,
            status: decoded['status']?.toString() ?? 'UNKNOWN',
            message: decoded['message']?.toString() ?? '',
          ));
        }
        return;
      }

      if (type == 'error' || type == 'pair.denied') {
        final error = StateError(
          '${decoded['code'] ?? 'REMOTE_ERROR'}: ${decoded['message'] ?? 'درخواست رد شد.'}',
        );
        if (_connectionCompleter != null &&
            !_connectionCompleter!.isCompleted) {
          _connectionCompleter!.completeError(error);
        }
        _connectionMessage = error.message;
        notifyListeners();
      }
    } catch (error) {
      _connectionMessage = 'پیام دریافتی از ARIO قابل پردازش نیست: $error';
      notifyListeners();
    }
  }

  Future<ArioCommandResult> sendCommand(String text) async {
    if (!isConnected ||
        _socket == null ||
        _deviceKey == null ||
        _deviceId == null) {
      throw StateError('اتصال امن به ARIO برقرار نیست.');
    }
    final trimmed = text.trim();
    if (trimmed.isEmpty || trimmed.length > 1200) {
      throw ArgumentError('متن فرمان خالی یا بیش از حد طولانی است.');
    }

    if (_pendingCommands.length >= 32) {
      throw StateError('Too many pending commands.');
    }
    final requestId = _randomHex(16);
    final nonce = _randomHex(24);
    final issuedAt = DateTime.now().toUtc().millisecondsSinceEpoch;
    final expiresAt = issuedAt + 45000;
    final canonical =
        '$_deviceId\n$requestId\n$trimmed\n$issuedAt\n$expiresAt\n$nonce';
    final completer = Completer<ArioCommandResult>();
    _pendingCommands[requestId] = completer;

    _socket!.add(jsonEncode({
      'type': 'command.execute',
      'requestId': requestId,
      'text': trimmed,
      'issuedAt': issuedAt,
      'expiresAt': expiresAt,
      'nonce': nonce,
      'signature': _sign(_deviceKey!, canonical),
    }));

    try {
      return await completer.future.timeout(const Duration(seconds: 60));
    } finally {
      _pendingCommands.remove(requestId);
    }
  }

  void requestStatus() {
    if (isConnected) _socket?.add(jsonEncode({'type': 'status.get'}));
  }

  Future<void> disconnect() async {
    _keepAlive = false;
    _reconnectTimer?.cancel();
    _authenticated = false;
    await _subscription?.cancel();
    _subscription = null;
    final socket = _socket;
    _socket = null;
    if (socket != null) {
      try {
        await socket.close(WebSocketStatus.normalClosure, 'user disconnected');
      } catch (_) {}
    }
    _connectionMessage = 'اتصال به ARIO قطع شد.';
    _clearDeviceKey();
    notifyListeners();
  }

  void _handleSocketEnd(Object? error) {
    _authenticated = false;
    _socket = null;
    _subscription = null;
    _connectionMessage = error == null
        ? 'ارتباط با ARIO قطع شد؛ تلاش برای اتصال مجدد…'
        : 'ارتباط شبکه قطع شد؛ تلاش برای اتصال مجدد…';
    for (final entry in _pendingCommands.values) {
      if (!entry.isCompleted) {
        entry.complete(const ArioCommandResult(
          success: false,
          status: 'CONNECTION_LOST',
          message: 'ارتباط هنگام اجرای فرمان قطع شد.',
        ));
      }
    }
    _pendingCommands.clear();
    if (_connectionCompleter != null && !_connectionCompleter!.isCompleted) {
      _connectionCompleter!.completeError(StateError(_connectionMessage));
    }
    notifyListeners();
    if (_keepAlive && _paired && _deviceKey != null) _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!_keepAlive || _reconnectTimer?.isActive == true) return;
    final seconds = min(30, 1 << min(_reconnectAttempts, 4));
    _reconnectAttempts++;
    _reconnectTimer = Timer(Duration(seconds: seconds), () async {
      if (!_keepAlive || _deviceKey == null) return;
      try {
        final knownDeviceId = _endpoint?.deviceId;
        final candidates = await discover(timeout: const Duration(seconds: 2));
        if (knownDeviceId != null) {
          final updated = candidates
              .where((candidate) => candidate.deviceId == knownDeviceId)
              .firstOrNull;
          if (updated != null) {
            _endpoint = updated;
            await _storage.write(
                key: _endpointStorageKey,
                value: jsonEncode({
                  'address': updated.address,
                  'port': updated.port,
                  'fingerprint': updated.fingerprint,
                  'deviceId': updated.deviceId,
                  'deviceName': updated.deviceName,
                  'path': updated.path,
                }));
          }
        }
        await _openSocket();
      } catch (_) {
        _scheduleReconnect();
      }
    });
  }

  void _completeConnection() {
    if (_connectionCompleter != null && !_connectionCompleter!.isCompleted) {
      _connectionCompleter!.complete();
    }
  }

  Future<String> _loadOrCreateDeviceId() async {
    final existing = await _storage.read(key: _deviceIdStorageKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final created = _randomHex(16);
    await _storage.write(key: _deviceIdStorageKey, value: created);
    return created;
  }

  void _validateEndpoint(ArioEndpoint endpoint) {
    final parsedAddress = InternetAddress.tryParse(endpoint.address);
    final validFingerprint =
        RegExp(r'^[A-Fa-f0-9]{64}$').hasMatch(endpoint.fingerprint);
    final invalidDeviceId = endpoint.deviceId.isEmpty ||
        endpoint.deviceId.length > 128 ||
        endpoint.deviceId.codeUnits.any((unit) => unit < 32 || unit == 127);
    if (parsedAddress == null ||
        endpoint.port < 1 ||
        endpoint.port > 65535 ||
        !validFingerprint ||
        endpoint.path != '/ario/v1' ||
        invalidDeviceId) {
      throw ArgumentError('Invalid or unsafe ARIO endpoint.');
    }
  }

  void _clearDeviceKey() {
    final key = _deviceKey;
    if (key != null) {
      for (var index = 0; index < key.length; index++) {
        key[index] = 0;
      }
    }
    _deviceKey = null;
  }

  List<int> _randomBytes(int length) =>
      List<int>.generate(length, (_) => _random.nextInt(256), growable: false);

  String _randomHex(int bytes) => _randomBytes(bytes)
      .map((value) => value.toRadixString(16).padLeft(2, '0'))
      .join();

  String _sign(List<int> key, String payload) =>
      base64Encode(Hmac(sha256, key).convert(utf8.encode(payload)).bytes);

  @override
  void dispose() {
    _keepAlive = false;
    _reconnectTimer?.cancel();
    _discoverySocket?.close();
    unawaited(_subscription?.cancel());
    unawaited(_socket?.close());
    _clearDeviceKey();
    super.dispose();
  }
}
