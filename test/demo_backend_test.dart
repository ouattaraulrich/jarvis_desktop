import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_desktop/backend/demo_backend.dart';
import 'package:jarvis_desktop/backend/protocol.dart';

void main() {
  test('scénario vocal complet', () async {
    final demo = DemoBackend(speed: 40);
    final events = <BackendEvent>[];
    demo.events.listen(events.add);
    await demo.start();
    demo.send(const StartListeningCommand());
    await Future<void>.delayed(const Duration(seconds: 2));

    final statuses = events.whereType<StatusEvent>().map((e) => e.status).toList();
    expect(statuses, [
      AssistantStatus.idle,
      AssistantStatus.listening,
      AssistantStatus.thinking,
      AssistantStatus.executing,
      AssistantStatus.speaking,
      AssistantStatus.idle,
    ]);
    expect(events.whereType<TranscriptEvent>().last.isFinal, isTrue);
    expect(events.whereType<ResponseDoneEvent>(), hasLength(1));
    await demo.dispose();
  });

  test('suppression : demande de confirmation, refus respecté', () async {
    final demo = DemoBackend(speed: 40);
    final events = <BackendEvent>[];
    demo.events.listen(events.add);
    await demo.start();
    demo.send(const TextInputCommand('supprime brouillon.txt'));
    await Future<void>.delayed(const Duration(milliseconds: 200));

    final request = events.whereType<ConfirmationRequestEvent>().single.request;
    demo.send(ConfirmationResponseCommand(id: request.id, approved: false));
    await Future<void>.delayed(const Duration(seconds: 1));
    final text = events.whereType<ResponseDeltaEvent>().map((e) => e.text).join();
    expect(text, contains('je ne touche à rien'));
    expect(events.whereType<ActivityEvent>(), isEmpty);
    await demo.dispose();
  });

  test('interruption : retour immédiat au repos', () async {
    final demo = DemoBackend(speed: 2);
    final events = <BackendEvent>[];
    demo.events.listen(events.add);
    await demo.start();
    demo.send(const StartListeningCommand());
    await Future<void>.delayed(const Duration(milliseconds: 50));
    demo.send(const InterruptCommand());
    await Future<void>.delayed(const Duration(seconds: 3));
    expect(events.whereType<StatusEvent>().last.status, AssistantStatus.idle);
    expect(events.whereType<ResponseDeltaEvent>(), isEmpty);
    await demo.dispose();
  });
}
