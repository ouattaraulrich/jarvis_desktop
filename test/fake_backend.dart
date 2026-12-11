import 'dart:async';

import 'package:jarvis_desktop/backend/jarvis_backend.dart';
import 'package:jarvis_desktop/backend/protocol.dart';

/// Backend de test : on pousse des événements à la main et on lit les
/// commandes reçues.
class FakeBackend implements JarvisBackend {
  FakeBackend({this.connectOnStart = true});

  final bool connectOnStart;
  final controller = StreamController<BackendEvent>.broadcast();
  final sent = <ClientCommand>[];
  bool connected = false;
  bool disposed = false;

  @override
  Stream<BackendEvent> get events => controller.stream;

  @override
  bool get isDemo => false;

  @override
  String get description => 'fake://test';

  @override
  Future<void> start() async {
    if (connectOnStart) emit(const ConnectionEvent(connected: true));
  }

  void emit(BackendEvent event) {
    if (event is ConnectionEvent) connected = event.connected;
    controller.add(event);
  }

  @override
  bool send(ClientCommand command) {
    if (!connected) return false;
    sent.add(command);
    return true;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await controller.close();
  }
}
