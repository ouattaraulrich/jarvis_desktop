import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_desktop/backend/protocol.dart';
import 'package:jarvis_desktop/state/assistant_controller.dart';

import 'fake_backend.dart';

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeBackend backend;
  late AssistantController c;

  setUp(() async {
    backend = FakeBackend();
    c = AssistantController(backend);
    await c.start();
    await settle();
  });

  tearDown(() => c.dispose());

  test('clic sur l’orbe : écouter, puis finir, puis interrompre', () async {
    expect(c.connected, isTrue);
    c.toggleListening();
    expect(backend.sent.last, isA<StartListeningCommand>());

    backend.emit(const StatusEvent(AssistantStatus.listening));
    await settle();
    c.toggleListening();
    expect(backend.sent.last, isA<StopListeningCommand>());

    backend.emit(const StatusEvent(AssistantStatus.speaking));
    await settle();
    c.toggleListening();
    expect(backend.sent.last, isA<InterruptCommand>());
  });

  test('transcription puis réponse en morceaux', () async {
    backend.emit(const TranscriptEvent('ouvre', isFinal: false));
    await settle();
    expect(c.partialTranscript, 'ouvre');

    backend.emit(const TranscriptEvent('ouvre VS Code', isFinal: true));
    backend.emit(const ResponseDeltaEvent(id: 'r1', text: 'C’est'));
    backend.emit(const ResponseDeltaEvent(id: 'r1', text: ' fait.'));
    await settle();
    expect(c.partialTranscript, isEmpty);
    expect(c.messages.map((m) => m.text), ['ouvre VS Code', 'C’est fait.']);
    expect(c.messages.last.complete, isFalse);

    backend.emit(const ResponseDoneEvent(id: 'r1'));
    await settle();
    expect(c.messages.last.complete, isTrue);
  });

  test('étapes mises à jour par identifiant', () async {
    backend.emit(const ActivityEvent(id: 'a', label: 'Ouverture', state: ActivityState.running));
    backend.emit(const ActivityEvent(id: 'a', label: 'Ouverture', state: ActivityState.done));
    await settle();
    expect(c.activities, hasLength(1));
    expect(c.activities.single.state, ActivityState.done);
  });

  test('confirmation : la réponse part au backend', () async {
    backend.emit(
      const ConfirmationRequestEvent(
        ConfirmationRequest(id: 'c1', title: 'Supprimer ?', message: '', risk: RiskLevel.high),
      ),
    );
    await settle();
    expect(c.confirmation?.id, 'c1');
    c.answerConfirmation(false);
    final sent = backend.sent.last as ConfirmationResponseCommand;
    expect((sent.id, sent.approved), ('c1', false));
    expect(c.confirmation, isNull);
  });

  test('backend déconnecté : message d’erreur, rien n’est envoyé', () async {
    backend.emit(const ConnectionEvent(connected: false, reason: 'refusé'));
    await settle();
    c.sendText('bonjour');
    expect(backend.sent, isEmpty);
    expect(c.lastError, contains('pas connecté'));
    expect(c.messages, isEmpty);
  });

  test('texte tapé : ajouté à la conversation et envoyé', () async {
    c.sendText('  quelle heure est-il ?  ');
    expect((backend.sent.last as TextInputCommand).text, 'quelle heure est-il ?');
    expect(c.messages.single.role, MessageRole.user);
  });

  test('orbe seul : une carte seulement pour une autorisation ou les réglages', () async {
    backend.emit(const StatusEvent(AssistantStatus.speaking));
    backend.emit(const TranscriptEvent('ouvre', isFinal: false));
    await settle();
    expect(c.panelVisible, isFalse);

    backend.emit(
      const ConfirmationRequestEvent(
        ConfirmationRequest(id: 'c1', title: 'Supprimer ?', message: '', risk: RiskLevel.high),
      ),
    );
    await settle();
    expect(c.panelVisible, isTrue);
    c.answerConfirmation(true);
    expect(c.panelVisible, isFalse);

    c.openSettings();
    expect(c.panelVisible, isTrue);
    c.closeSettings();
    expect(c.panelVisible, isFalse);
  });
}
