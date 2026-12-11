import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'jarvis_backend.dart';
import 'protocol.dart';

/// Backend joint par WebSocket : un message JSON par trame texte.
///
/// Se reconnecte tout seul (1 s, 2 s, 4 s... jusqu'à 10 s) si le backend
/// n'est pas encore lancé ou s'il redémarre.
class WebSocketBackend implements JarvisBackend {
  WebSocketBackend(
    this.uri, {
    this.appVersion = '1.0.0',
    this.maxRetryDelay = const Duration(seconds: 10),
  });

  final Uri uri;
  final String appVersion;
  final Duration maxRetryDelay;

  final _events = StreamController<BackendEvent>.broadcast();
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _retryTimer;
  int _attempt = 0;
  bool _connected = false;
  bool _disposed = false;

  @override
  Stream<BackendEvent> get events => _events.stream;

  @override
  bool get isDemo => false;

  @override
  String get description => uri.toString();

  bool get isConnected => _connected;

  @override
  Future<void> start() => _connect();

  Future<void> _connect() async {
    if (_disposed) return;
    _retryTimer = null;
    final channel = WebSocketChannel.connect(uri);
    _channel = channel;
    try {
      await channel.ready;
    } catch (e) {
      if (_disposed || _channel != channel) return;
      _channel = null;
      _emit(ConnectionEvent(connected: false, reason: 'Connexion impossible : $e'));
      _scheduleRetry();
      return;
    }
    if (_disposed || _channel != channel) {
      await channel.sink.close();
      return;
    }

    _attempt = 0;
    _connected = true;
    _emit(const ConnectionEvent(connected: true));
    _sub = channel.stream.listen(
      _onMessage,
      onError: (Object e) => _onClosed(channel, 'Erreur : $e'),
      onDone: () => _onClosed(channel, 'Connexion fermée par le backend.'),
      cancelOnError: true,
    );
    send(HelloCommand(appVersion: appVersion));
  }

  void _onMessage(dynamic data) {
    if (data is! String) return;
    try {
      final decoded = jsonDecode(data);
      if (decoded is! Map<String, Object?>) return;
      final event = BackendEvent.fromJson(decoded);
      if (event != null) {
        _emit(event);
      } else {
        debugPrint('[jarvis] message ignoré : $data');
      }
    } on FormatException {
      debugPrint('[jarvis] JSON invalide ignoré : $data');
    }
  }

  void _onClosed(WebSocketChannel channel, String reason) {
    if (_channel != channel) return;
    _channel = null;
    _sub = null;
    _connected = false;
    if (_disposed) return;
    _emit(ConnectionEvent(connected: false, reason: reason));
    _scheduleRetry();
  }

  void _scheduleRetry() {
    if (_disposed || _retryTimer != null) return;
    final seconds = 1 << _attempt.clamp(0, 4);
    _attempt++;
    var delay = Duration(seconds: seconds);
    if (delay > maxRetryDelay) delay = maxRetryDelay;
    _retryTimer = Timer(delay, _connect);
  }

  @override
  bool send(ClientCommand command) {
    final channel = _channel;
    if (!_connected || channel == null) return false;
    channel.sink.add(jsonEncode(command.toJson()));
    return true;
  }

  void _emit(BackendEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _retryTimer?.cancel();
    await _sub?.cancel();
    await _channel?.sink.close();
    _channel = null;
    _connected = false;
    await _events.close();
  }
}
