import 'dart:async';
import 'dart:math';

import 'jarvis_backend.dart';
import 'protocol.dart';

/// Faux backend scripté, pour voir l'interface fonctionner sans backend.
///
/// Il n'écoute PAS le micro, ne comprend rien et n'exécute aucune action : il
/// rejoue un petit scénario (écoute → réflexion → étapes → réponse parlée) en
/// envoyant exactement les mêmes événements qu'un vrai backend. L'interface
/// affiche un badge « DÉMO » tant qu'il est actif.
class DemoBackend implements JarvisBackend {
  DemoBackend({Random? random, this.speed = 1.0}) : _random = random ?? Random();

  /// Accélère le scénario (utile pour les tests). 1.0 = vitesse normale.
  final double speed;
  final Random _random;
  final _events = StreamController<BackendEvent>.broadcast();

  /// Incrémenté à chaque nouvelle demande ou interruption : les scénarios en
  /// cours vérifient ce numéro et s'arrêtent s'il a changé.
  int _run = 0;
  int _phraseIndex = 0;
  int _responseCount = 0;
  Timer? _levelTimer;
  AudioSource _levelSource = AudioSource.mic;
  bool _listening = false;
  Completer<void>? _stopListening;
  Completer<bool>? _confirmation;
  String? _confirmationId;
  bool _disposed = false;

  static const _phrases = [
    'Ouvre Visual Studio Code et lance mon projet Flutter',
    'Quelle est la météo de demain ?',
    'Supprime le fichier brouillon.txt du bureau',
  ];

  @override
  Stream<BackendEvent> get events => _events.stream;

  @override
  bool get isDemo => true;

  @override
  String get description => 'Mode démo (aucun backend)';

  @override
  Future<void> start() async {
    // Laisse le temps à l'interface de s'abonner au flux.
    await Future<void>.delayed(Duration.zero);
    _emit(const ConnectionEvent(connected: true));
    _emit(const BackendHelloEvent(name: 'Démo', version: '1.0.0'));
    _emit(const StatusEvent(AssistantStatus.idle));
  }

  @override
  bool send(ClientCommand command) {
    if (_disposed) return false;
    switch (command) {
      case HelloCommand():
        break;
      case StartListeningCommand():
        unawaited(_listen());
      case StopListeningCommand():
        _stopListening?.complete();
        _stopListening = null;
      case TextInputCommand(:final text):
        final run = ++_run;
        _cancelPending();
        unawaited(_answer(text, run));
      case InterruptCommand():
        _run++;
        _cancelPending();
        _stopLevels();
        _emit(const StatusEvent(AssistantStatus.idle));
      case ConfirmationResponseCommand(:final id, :final approved):
        if (id == _confirmationId) {
          _confirmation?.complete(approved);
          _confirmation = null;
          _confirmationId = null;
        }
    }
    return true;
  }

  // --- Scénario -----------------------------------------------------------

  Future<void> _listen() async {
    final run = ++_run;
    _cancelPending();
    _listening = true;
    final stop = _stopListening = Completer<void>();
    _emit(const StatusEvent(AssistantStatus.listening, detail: 'Je vous écoute…'));
    _startLevels(AudioSource.mic);

    await _wait(700);
    final phrase = _phrases[_phraseIndex++ % _phrases.length];
    final words = phrase.split(' ');
    var said = '';
    for (var i = 0; i < words.length; i++) {
      if (run != _run || stop.isCompleted) break;
      said = words.sublist(0, i + 1).join(' ');
      _emit(TranscriptEvent(said, isFinal: false));
      await _wait(230 + _random.nextInt(140));
    }
    if (run != _run) return;
    _stopLevels();
    _listening = false;
    _stopListening = null;
    if (said.isEmpty) {
      _emit(const StatusEvent(AssistantStatus.idle));
      return;
    }
    _emit(TranscriptEvent(said, isFinal: true));
    await _answer(said, run);
  }

  Future<void> _answer(String request, int run) async {
    _emit(const StatusEvent(AssistantStatus.thinking, detail: 'Je réfléchis…'));
    await _wait(1100);
    if (run != _run) return;

    final lower = request.toLowerCase();
    if (lower.contains('supprim') || lower.contains('efface')) {
      final approved = await _confirm(
        run,
        ConfirmationRequest(
          id: 'demo-${DateTime.now().microsecondsSinceEpoch}',
          title: 'Mettre « brouillon.txt » à la corbeille ?',
          message:
              'Jarvis veut déplacer ce fichier vers la corbeille. '
              '(Démo : aucun fichier ne sera touché.)',
          risk: RiskLevel.high,
          details: r'C:\Users\Vous\Desktop\brouillon.txt',
          timeout: const Duration(seconds: 60),
        ),
      );
      if (run != _run) return;
      if (approved != true) {
        await _speak(
          run,
          'Très bien, je ne touche à rien. Le fichier reste à sa place.',
        );
        return;
      }
      await _step(run, 'Déplacement vers la corbeille', fails: false);
      if (run != _run) return;
      await _speak(
        run,
        'C’est fait (en démo seulement : aucun fichier n’a réellement été '
        'supprimé).',
      );
      return;
    }

    _emit(const StatusEvent(AssistantStatus.executing, detail: 'J’exécute…'));
    await _step(run, 'Analyse de la demande');
    if (run != _run) return;
    await _step(run, 'Préparation de la réponse');
    if (run != _run) return;
    await _speak(
      run,
      'Mode démo : aucun backend n’est branché, je n’ai donc rien exécuté. '
      'Quand le vrai backend sera connecté, je traiterai « $request » et je '
      'vous répondrai ici, à voix haute.',
    );
  }

  Future<void> _step(int run, String label, {bool fails = false}) async {
    final id = 'step-${DateTime.now().microsecondsSinceEpoch}';
    _emit(ActivityEvent(id: id, label: label, state: ActivityState.running));
    await _wait(900 + _random.nextInt(500));
    if (run != _run) return;
    _emit(
      ActivityEvent(
        id: id,
        label: label,
        state: fails ? ActivityState.failed : ActivityState.done,
      ),
    );
  }

  Future<void> _speak(int run, String text) async {
    final id = 'demo-response-${_responseCount++}';
    _emit(const StatusEvent(AssistantStatus.speaking));
    _startLevels(AudioSource.tts);
    final words = text.split(' ');
    for (var i = 0; i < words.length; i++) {
      if (run != _run) return;
      _emit(ResponseDeltaEvent(id: id, text: i == 0 ? words[i] : ' ${words[i]}'));
      await _wait(110 + _random.nextInt(90));
    }
    if (run != _run) return;
    _emit(ResponseDoneEvent(id: id));
    await _wait(500);
    if (run != _run) return;
    _stopLevels();
    _emit(const StatusEvent(AssistantStatus.idle));
  }

  Future<bool?> _confirm(int run, ConfirmationRequest request) async {
    final completer = _confirmation = Completer<bool>();
    _confirmationId = request.id;
    _emit(ConfirmationRequestEvent(request));
    final timeout = request.timeout ?? const Duration(seconds: 60);
    final approved = await completer.future.timeout(
      timeout,
      onTimeout: () {
        _emit(ConfirmationCancelledEvent(request.id));
        return false;
      },
    );
    return run == _run ? approved : null;
  }

  void _cancelPending() {
    final id = _confirmationId;
    if (id != null) {
      _emit(ConfirmationCancelledEvent(id));
      _confirmation?.complete(false);
    }
    _confirmation = null;
    _confirmationId = null;
    _stopListening = null;
    _listening = false;
  }

  // --- Niveau sonore simulé (anime l'orbe) --------------------------------

  void _startLevels(AudioSource source) {
    _levelTimer?.cancel();
    _levelSource = source;
    var phase = 0.0;
    _levelTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      phase += 0.35 + _random.nextDouble() * 0.2;
      // Enveloppe « syllabique » : des bosses irrégulières, jamais tout à fait
      // à zéro pendant qu'on parle.
      final syllable = (sin(phase) * 0.5 + 0.5);
      final level = (0.12 + syllable * 0.55 + _random.nextDouble() * 0.25)
          .clamp(0.0, 1.0);
      final quiet = _levelSource == AudioSource.mic && !_listening;
      _emit(AudioLevelEvent(quiet ? 0 : level, source: _levelSource));
    });
  }

  void _stopLevels() {
    _levelTimer?.cancel();
    _levelTimer = null;
    _emit(AudioLevelEvent(0, source: _levelSource));
  }

  Future<void> _wait(int ms) =>
      Future<void>.delayed(Duration(milliseconds: (ms / speed).round()));

  void _emit(BackendEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _run++;
    _levelTimer?.cancel();
    await _events.close();
  }
}
