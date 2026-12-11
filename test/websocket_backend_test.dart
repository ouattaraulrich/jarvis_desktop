import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_desktop/backend/protocol.dart';
import 'package:jarvis_desktop/backend/websocket_backend.dart';

/// Vrai serveur WebSocket local, pour tester le transport de bout en bout.
void main() {
  late HttpServer server;
  late List<WebSocket> sockets;

  /// Attend la prochaine connexion reçue par le serveur.
  Future<WebSocket> nextSocket(int index) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (sockets.length <= index) {
      if (DateTime.now().isAfter(deadline)) throw TimeoutException('pas de connexion');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return sockets[index];
  }

  setUp(() async {
    sockets = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async => sockets.add(await WebSocketTransformer.upgrade(req)));
  });

  tearDown(() => server.close(force: true));

  test('hello, événements entrants, commandes sortantes', () async {
    final backend = WebSocketBackend(Uri.parse('ws://127.0.0.1:${server.port}'));
    final events = <BackendEvent>[];
    backend.events.listen(events.add);
    await backend.start();

    final socket = await nextSocket(0);
    final fromClient = StreamIterator(socket);
    expect(await fromClient.moveNext(), isTrue);
    final hello = jsonDecode(fromClient.current as String) as Map;
    expect(hello['type'], 'hello');
    expect(hello['protocol'], protocolVersion);

    socket
      ..add(jsonEncode({'type': 'status', 'state': 'listening'}))
      ..add('pas du json')
      ..add(jsonEncode({'type': 'type_futur'}))
      ..add(jsonEncode({'type': 'transcript', 'text': 'salut', 'final': true}));
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(events.first, isA<ConnectionEvent>());
    expect((events.first as ConnectionEvent).connected, isTrue);
    expect(events.whereType<StatusEvent>().single.status, AssistantStatus.listening);
    expect(events.whereType<TranscriptEvent>().single.text, 'salut');

    expect(backend.send(const TextInputCommand('bonjour')), isTrue);
    expect(await fromClient.moveNext(), isTrue);
    expect(jsonDecode(fromClient.current as String), {'type': 'text_input', 'text': 'bonjour'});

    await socket.close();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final last = events.whereType<ConnectionEvent>().last;
    expect(last.connected, isFalse);
    expect(backend.send(const InterruptCommand()), isFalse);

    // Reconnexion automatique (premier essai après 1 s).
    final again = await nextSocket(1);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(events.whereType<ConnectionEvent>().last.connected, isTrue);
    await again.close();
    await backend.dispose();
  });

  test('backend absent : déconnecté, sans exception', () async {
    final port = server.port;
    await server.close(force: true);
    final backend = WebSocketBackend(Uri.parse('ws://127.0.0.1:$port'));
    final events = <BackendEvent>[];
    backend.events.listen(events.add);
    await backend.start();
    // Sous Windows, un refus de connexion peut prendre ~2 s.
    final deadline = DateTime.now().add(const Duration(seconds: 6));
    while (events.isEmpty && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(events.whereType<ConnectionEvent>().first.connected, isFalse);
    expect(backend.isConnected, isFalse);
    await backend.dispose();
    // Recrée un serveur pour le tearDown.
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  });
}
