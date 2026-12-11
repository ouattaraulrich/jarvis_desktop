import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_desktop/backend/protocol.dart';

void main() {
  group('BackendEvent.fromJson', () {
    test('status', () {
      final e = BackendEvent.fromJson({'type': 'status', 'state': 'thinking', 'detail': 'x'});
      expect(e, isA<StatusEvent>());
      expect((e! as StatusEvent).status, AssistantStatus.thinking);
      expect((e as StatusEvent).detail, 'x');
    });

    test('état inconnu ou type inconnu → ignoré', () {
      expect(BackendEvent.fromJson({'type': 'status', 'state': 'dancing'}), isNull);
      expect(BackendEvent.fromJson({'type': 'something_new'}), isNull);
      expect(BackendEvent.fromJson({}), isNull);
    });

    test('audio_level borné entre 0 et 1', () {
      final e = BackendEvent.fromJson({'type': 'audio_level', 'level': 3, 'source': 'tts'})
          as AudioLevelEvent;
      expect(e.level, 1.0);
      expect(e.source, AudioSource.tts);
      expect(BackendEvent.fromJson({'type': 'audio_level', 'level': 'fort'}), isNull);
    });

    test('transcript, réponse, activité', () {
      final t = BackendEvent.fromJson({'type': 'transcript', 'text': 'salut', 'final': true})
          as TranscriptEvent;
      expect(t.isFinal, isTrue);
      final d = BackendEvent.fromJson({'type': 'response_delta', 'id': 'r1', 'text': 'Bon'})
          as ResponseDeltaEvent;
      expect(d.id, 'r1');
      final done = BackendEvent.fromJson({'type': 'response_done', 'id': 'r1'}) as ResponseDoneEvent;
      expect(done.text, isNull);
      final a = BackendEvent.fromJson({
        'type': 'activity',
        'id': 'a',
        'label': 'Ouverture',
        'state': 'done',
      }) as ActivityEvent;
      expect(a.state, ActivityState.done);
    });

    test('confirmation_request', () {
      final e = BackendEvent.fromJson({
        'type': 'confirmation_request',
        'id': 'c1',
        'title': 'Supprimer ?',
        'message': 'm',
        'risk': 'critical',
        'details': 'd',
        'timeout_s': 30,
      }) as ConfirmationRequestEvent;
      expect(e.request.risk, RiskLevel.critical);
      expect(e.request.timeout, const Duration(seconds: 30));
      // Sans titre : invalide.
      expect(BackendEvent.fromJson({'type': 'confirmation_request', 'id': 'c1'}), isNull);
    });
  });

  test('commandes → JSON', () {
    expect(const StartListeningCommand().toJson(), {'type': 'start_listening'});
    expect(const TextInputCommand('bonjour').toJson(), {'type': 'text_input', 'text': 'bonjour'});
    expect(
      const ConfirmationResponseCommand(id: 'c1', approved: false).toJson(),
      {'type': 'confirmation_response', 'id': 'c1', 'approved': false},
    );
    expect(const HelloCommand(appVersion: '1.0.0').toJson()['protocol'], protocolVersion);
  });
}
