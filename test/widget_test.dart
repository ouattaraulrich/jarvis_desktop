import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_desktop/app.dart';
import 'package:jarvis_desktop/backend/jarvis_backend.dart';
import 'package:jarvis_desktop/backend/protocol.dart';
import 'package:jarvis_desktop/state/settings.dart';
import 'package:jarvis_desktop/ui/orb.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_backend.dart';

class _TestSettings extends AppSettings {
  _TestSettings(this.backend) : super(demoMode: false, backendUrl: 'ws://test');
  final FakeBackend backend;
  @override
  JarvisBackend createBackend({String appVersion = '1.0.0'}) => backend;
}

void main() {
  testWidgets('orbe seul, carte uniquement pour une autorisation', (tester) async {
    final backend = FakeBackend();
    await tester.binding.setSurfaceSize(const Size(520, 640));
    await tester.pumpWidget(JarvisApp(settings: _TestSettings(backend)));
    await tester.pump();

    expect(find.byType(JarvisOrb), findsOneWidget);
    expect(find.text('Écrire à Jarvis…'), findsNothing);

    await tester.tap(find.byType(JarvisOrb));
    expect(backend.sent.last, isA<StartListeningCommand>());

    backend.emit(const StatusEvent(AssistantStatus.listening));
    backend.emit(const TranscriptEvent('ouvre le dossier', isFinal: false));
    await tester.pump(const Duration(milliseconds: 400));
    // Pendant l'écoute : rien d'autre que l'orbe.
    expect(find.text('ouvre le dossier'), findsNothing);
    expect(find.text('Autoriser'), findsNothing);

    backend.emit(
      const ConfirmationRequestEvent(
        ConfirmationRequest(
          id: 'c1',
          title: 'Supprimer le dossier ?',
          message: 'Il sera mis à la corbeille.',
          risk: RiskLevel.high,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Supprimer le dossier ?'), findsOneWidget);
    await tester.tap(find.text('Autoriser'));
    final sent = backend.sent.last as ConfirmationResponseCommand;
    expect(sent.approved, isTrue);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Supprimer le dossier ?'), findsNothing);

    // Démontage propre (arrête l'animation de l'orbe et les minuteries).
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
