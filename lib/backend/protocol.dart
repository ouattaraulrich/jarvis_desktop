// Contrat entre l'interface (ce projet) et le backend de Jarvis.
//
// Le backend envoie des [BackendEvent] (ce qui se passe : j'écoute, je
// réfléchis, voici la réponse...). L'interface envoie des [ClientCommand]
// (l'utilisateur a cliqué sur l'orbe, a écrit un message...).
//
// Le format JSON de chaque message est décrit dans docs/PROTOCOLE.md.

/// Version du protocole envoyée dans le message `hello`.
const int protocolVersion = 1;

/// Ce que fait l'assistant en ce moment. Pilote l'animation de l'orbe.
enum AssistantStatus {
  idle,
  listening,
  thinking,
  executing,
  speaking,
  error;

  static AssistantStatus? fromName(Object? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }
}

/// Niveau de risque d'une action qui demande une confirmation.
enum RiskLevel {
  low,
  medium,
  high,
  critical;

  static RiskLevel fromName(Object? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return RiskLevel.medium;
  }
}

/// État d'une étape affichée sous la réponse (ex. « Ouverture de VS Code »).
enum ActivityState {
  running,
  done,
  failed;

  static ActivityState fromName(Object? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return ActivityState.running;
  }
}

/// Source du niveau sonore : le micro (l'utilisateur parle) ou la voix de
/// Jarvis.
enum AudioSource { mic, tts }

/// Une action sensible que le backend veut faire valider par l'utilisateur.
class ConfirmationRequest {
  const ConfirmationRequest({
    required this.id,
    required this.title,
    required this.message,
    required this.risk,
    this.details,
    this.timeout,
  });

  final String id;
  final String title;
  final String message;
  final RiskLevel risk;
  final String? details;
  final Duration? timeout;
}

// ---------------------------------------------------------------------------
// Backend → interface
// ---------------------------------------------------------------------------

sealed class BackendEvent {
  const BackendEvent();

  /// Lit un message JSON du backend. Renvoie `null` pour un type inconnu ou un
  /// message invalide : l'interface l'ignore au lieu de planter, ce qui permet
  /// au backend d'ajouter de nouveaux types sans casser les anciennes versions.
  static BackendEvent? fromJson(Map<String, Object?> json) {
    String? str(String key) {
      final value = json[key];
      return value is String ? value : null;
    }

    switch (json['type']) {
      case 'hello':
        return BackendHelloEvent(name: str('name'), version: str('version'));
      case 'status':
        final status = AssistantStatus.fromName(json['state']);
        if (status == null) return null;
        return StatusEvent(status, detail: str('detail'));
      case 'audio_level':
        final level = json['level'];
        if (level is! num) return null;
        return AudioLevelEvent(
          level.toDouble().clamp(0.0, 1.0),
          source: json['source'] == 'tts' ? AudioSource.tts : AudioSource.mic,
        );
      case 'transcript':
        final text = str('text');
        if (text == null) return null;
        return TranscriptEvent(text, isFinal: json['final'] == true);
      case 'response_delta':
        final text = str('text');
        if (text == null) return null;
        return ResponseDeltaEvent(id: str('id') ?? 'response', text: text);
      case 'response_done':
        return ResponseDoneEvent(id: str('id') ?? 'response', text: str('text'));
      case 'activity':
        final id = str('id');
        final label = str('label');
        if (id == null || label == null) return null;
        return ActivityEvent(
          id: id,
          label: label,
          state: ActivityState.fromName(json['state']),
        );
      case 'confirmation_request':
        final id = str('id');
        final title = str('title');
        if (id == null || title == null) return null;
        final timeout = json['timeout_s'];
        return ConfirmationRequestEvent(
          ConfirmationRequest(
            id: id,
            title: title,
            message: str('message') ?? '',
            risk: RiskLevel.fromName(json['risk']),
            details: str('details'),
            timeout: timeout is num && timeout > 0
                ? Duration(milliseconds: (timeout * 1000).round())
                : null,
          ),
        );
      case 'confirmation_cancelled':
        final id = str('id');
        if (id == null) return null;
        return ConfirmationCancelledEvent(id);
      case 'error':
        return ErrorEvent(str('message') ?? 'Erreur inconnue du backend.');
      default:
        return null;
    }
  }
}

/// Émis par le transport (pas par le backend) quand la connexion change.
final class ConnectionEvent extends BackendEvent {
  const ConnectionEvent({required this.connected, this.reason});
  final bool connected;
  final String? reason;
}

final class BackendHelloEvent extends BackendEvent {
  const BackendHelloEvent({this.name, this.version});
  final String? name;
  final String? version;
}

final class StatusEvent extends BackendEvent {
  const StatusEvent(this.status, {this.detail});
  final AssistantStatus status;
  final String? detail;
}

final class AudioLevelEvent extends BackendEvent {
  const AudioLevelEvent(this.level, {this.source = AudioSource.mic});
  final double level;
  final AudioSource source;
}

final class TranscriptEvent extends BackendEvent {
  const TranscriptEvent(this.text, {required this.isFinal});
  final String text;
  final bool isFinal;
}

final class ResponseDeltaEvent extends BackendEvent {
  const ResponseDeltaEvent({required this.id, required this.text});
  final String id;
  final String text;
}

final class ResponseDoneEvent extends BackendEvent {
  const ResponseDoneEvent({required this.id, this.text});
  final String id;

  /// Texte complet facultatif : s'il est fourni, il remplace les morceaux reçus.
  final String? text;
}

final class ActivityEvent extends BackendEvent {
  const ActivityEvent({
    required this.id,
    required this.label,
    required this.state,
  });
  final String id;
  final String label;
  final ActivityState state;
}

final class ConfirmationRequestEvent extends BackendEvent {
  const ConfirmationRequestEvent(this.request);
  final ConfirmationRequest request;
}

final class ConfirmationCancelledEvent extends BackendEvent {
  const ConfirmationCancelledEvent(this.id);
  final String id;
}

final class ErrorEvent extends BackendEvent {
  const ErrorEvent(this.message);
  final String message;
}

// ---------------------------------------------------------------------------
// Interface → backend
// ---------------------------------------------------------------------------

sealed class ClientCommand {
  const ClientCommand();
  Map<String, Object?> toJson();
}

final class HelloCommand extends ClientCommand {
  const HelloCommand({required this.appVersion});
  final String appVersion;

  @override
  Map<String, Object?> toJson() => {
    'type': 'hello',
    'client': 'jarvis_desktop',
    'version': appVersion,
    'protocol': protocolVersion,
  };
}

/// L'utilisateur a cliqué sur l'orbe (ou Ctrl+Alt+J) : commencer à écouter.
final class StartListeningCommand extends ClientCommand {
  const StartListeningCommand();
  @override
  Map<String, Object?> toJson() => {'type': 'start_listening'};
}

/// L'utilisateur a recliqué pendant l'écoute : il a fini de parler.
final class StopListeningCommand extends ClientCommand {
  const StopListeningCommand();
  @override
  Map<String, Object?> toJson() => {'type': 'stop_listening'};
}

/// Message tapé au clavier.
final class TextInputCommand extends ClientCommand {
  const TextInputCommand(this.text);
  final String text;
  @override
  Map<String, Object?> toJson() => {'type': 'text_input', 'text': text};
}

/// Arrêter immédiatement ce que fait Jarvis (parole, réflexion, action).
final class InterruptCommand extends ClientCommand {
  const InterruptCommand();
  @override
  Map<String, Object?> toJson() => {'type': 'interrupt'};
}

final class ConfirmationResponseCommand extends ClientCommand {
  const ConfirmationResponseCommand({required this.id, required this.approved});
  final String id;
  final bool approved;
  @override
  Map<String, Object?> toJson() => {
    'type': 'confirmation_response',
    'id': id,
    'approved': approved,
  };
}
