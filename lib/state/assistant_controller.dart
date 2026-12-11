import 'dart:async';

import 'package:flutter/foundation.dart';

import '../backend/jarvis_backend.dart';
import '../backend/protocol.dart';

enum MessageRole { user, assistant, system }

class ChatMessage {
  ChatMessage({
    required this.id,
    required this.role,
    required this.text,
    this.complete = true,
  });

  final String id;
  final MessageRole role;
  String text;
  bool complete;
}

class Activity {
  Activity({required this.id, required this.label, required this.state});
  final String id;
  String label;
  ActivityState state;
}

/// Tout l'état affiché par l'interface, construit à partir des événements du
/// backend. Les widgets ne parlent jamais directement au backend : ils
/// appellent les méthodes de cette classe.
class AssistantController extends ChangeNotifier {
  AssistantController(JarvisBackend backend) : _backend = backend;

  JarvisBackend _backend;
  StreamSubscription<BackendEvent>? _sub;

  static const maxMessages = 30;

  AssistantStatus status = AssistantStatus.idle;
  String? statusDetail;
  bool connected = false;
  String? connectionProblem;
  String? backendName;

  /// Niveau sonore 0..1 (micro ou voix). À part pour ne pas reconstruire
  /// toute l'interface 20 fois par seconde : seul l'orbe l'écoute.
  final ValueNotifier<double> audioLevel = ValueNotifier(0);

  final List<ChatMessage> messages = [];
  String partialTranscript = '';
  final List<Activity> activities = [];
  ConfirmationRequest? confirmation;
  String? lastError;

  /// Réglages ouverts (clic droit sur l'orbe).
  bool settingsOpen = false;
  int _msgSeq = 0;

  JarvisBackend get backend => _backend;
  bool get isDemo => _backend.isDemo;
  bool get isBusy =>
      status == AssistantStatus.thinking ||
      status == AssistantStatus.executing ||
      status == AssistantStatus.speaking;

  /// Au-dessus de l'orbe, on n'affiche une carte que pour les réglages ou
  /// quand Jarvis demande une autorisation. Le reste du temps : l'orbe seul.
  bool get panelVisible => settingsOpen || confirmation != null;

  Future<void> start() async {
    _sub = _backend.events.listen(_onEvent);
    await _backend.start();
  }

  /// Remplace le backend (changement de réglages) sans redémarrer l'appli.
  Future<void> swapBackend(JarvisBackend next) async {
    await _sub?.cancel();
    final old = _backend;
    _backend = next;
    connected = false;
    connectionProblem = null;
    backendName = null;
    status = AssistantStatus.idle;
    statusDetail = null;
    confirmation = null;
    partialTranscript = '';
    audioLevel.value = 0;
    notifyListeners();
    await old.dispose();
    await start();
  }

  // --- Événements du backend ---------------------------------------------

  void _onEvent(BackendEvent event) {
    switch (event) {
      case ConnectionEvent(:final connected, :final reason):
        this.connected = connected;
        connectionProblem = connected ? null : reason;
        if (!connected) {
          status = AssistantStatus.idle;
          statusDetail = null;
          confirmation = null;
          partialTranscript = '';
          audioLevel.value = 0;
          for (final a in activities) {
            if (a.state == ActivityState.running) a.state = ActivityState.failed;
          }
        }
      case BackendHelloEvent(:final name):
        backendName = name;
      case StatusEvent(status: final s, :final detail):
        status = s;
        statusDetail = detail;
        if (s == AssistantStatus.error) {
          lastError = detail ?? 'Une erreur est survenue.';
        } else if (s == AssistantStatus.listening) {
          lastError = null;
        }
        if (s == AssistantStatus.idle) {
          audioLevel.value = 0;
          partialTranscript = '';
        }
      case AudioLevelEvent(:final level):
        audioLevel.value = level;
        return; // pas de notifyListeners : seul l'orbe écoute ce niveau
      case TranscriptEvent(:final text, :final isFinal):
        if (isFinal) {
          partialTranscript = '';
          if (text.trim().isNotEmpty) {
            _startRequest();
            _addMessage(MessageRole.user, text.trim());
          }
        } else {
          partialTranscript = text;
        }
      case ResponseDeltaEvent(:final id, :final text):
        final msg = _assistantMessage(id);
        msg
          ..text += text
          ..complete = false;
      case ResponseDoneEvent(:final id, :final text):
        final msg = _assistantMessage(id);
        if (text != null) msg.text = text;
        msg.complete = true;
      case ActivityEvent(:final id, :final label, :final state):
        final existing = activities.where((a) => a.id == id).firstOrNull;
        if (existing != null) {
          existing
            ..label = label
            ..state = state;
        } else {
          activities.add(Activity(id: id, label: label, state: state));
        }
      case ConfirmationRequestEvent(:final request):
        confirmation = request;
        settingsOpen = false;
      case ConfirmationCancelledEvent(:final id):
        if (confirmation?.id == id) confirmation = null;
      case ErrorEvent(:final message):
        lastError = message;
    }
    notifyListeners();
  }

  ChatMessage _assistantMessage(String id) {
    final existing = messages
        .where((m) => m.id == id && m.role == MessageRole.assistant)
        .firstOrNull;
    if (existing != null) return existing;
    final msg = ChatMessage(id: id, role: MessageRole.assistant, text: '', complete: false);
    messages.add(msg);
    _trim();
    return msg;
  }

  void _addMessage(MessageRole role, String text) {
    messages.add(ChatMessage(id: 'local-${_msgSeq++}', role: role, text: text));
    _trim();
  }

  void _trim() {
    while (messages.length > maxMessages) {
      messages.removeAt(0);
    }
  }

  /// Une nouvelle demande commence : on vide les étapes de la précédente.
  void _startRequest() {
    activities.clear();
    lastError = null;
  }

  // --- Actions de l'utilisateur ------------------------------------------

  /// Clic sur l'orbe / Ctrl+Alt+J. Selon l'état : écouter, finir d'écouter,
  /// ou interrompre Jarvis.
  void toggleListening() {
    if (!connected) {
      _reportNotConnected();
      return;
    }
    switch (status) {
      case AssistantStatus.listening:
        _send(const StopListeningCommand());
      case AssistantStatus.thinking:
      case AssistantStatus.executing:
      case AssistantStatus.speaking:
        _send(const InterruptCommand());
      case AssistantStatus.idle:
      case AssistantStatus.error:
        settingsOpen = false;
        _startRequest();
        _send(const StartListeningCommand());
    }
    notifyListeners();
  }

  void interrupt() {
    if (!connected) return;
    _send(const InterruptCommand());
    // Retour visuel immédiat ; le backend confirmera avec un `status`.
    audioLevel.value = 0;
    notifyListeners();
  }

  void sendText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    if (!connected) {
      _reportNotConnected();
      return;
    }
    _startRequest();
    _addMessage(MessageRole.user, trimmed);
    _send(TextInputCommand(trimmed));
    notifyListeners();
  }

  void answerConfirmation(bool approved) {
    final request = confirmation;
    if (request == null) return;
    confirmation = null;
    _send(ConfirmationResponseCommand(id: request.id, approved: approved));
    notifyListeners();
  }

  void _send(ClientCommand command) {
    if (!_backend.send(command)) _reportNotConnected();
  }

  void _reportNotConnected() {
    lastError =
        'Le backend n’est pas connecté (${_backend.description}). '
        'Vérifiez qu’il est lancé, ou passez en mode démo dans les réglages.';
    notifyListeners();
  }

  // --- Réglages ------------------------------------------------------------

  void openSettings() {
    settingsOpen = true;
    notifyListeners();
  }

  void closeSettings() {
    settingsOpen = false;
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    unawaited(_backend.dispose());
    audioLevel.dispose();
    super.dispose();
  }
}
