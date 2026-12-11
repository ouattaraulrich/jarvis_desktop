import 'protocol.dart';

/// Point de branchement du backend.
///
/// L'interface ne connaît que cette classe. Deux implémentations existent :
/// - [WebSocketBackend] : le vrai backend, joint par WebSocket (protocole
///   décrit dans docs/PROTOCOLE.md) ;
/// - [DemoBackend] : un scénario scripté, uniquement pour voir l'interface
///   bouger tant qu'aucun backend n'existe. L'interface affiche alors un
///   badge « DÉMO ».
///
/// Pour un autre transport (gRPC, HTTP + SSE, FFI...), il suffit d'écrire une
/// nouvelle classe qui implémente celle-ci.
abstract interface class JarvisBackend {
  /// Flux des événements envoyés par le backend.
  Stream<BackendEvent> get events;

  /// `true` pour le mode démo (aucun vrai assistant derrière).
  bool get isDemo;

  /// Texte court pour les paramètres, ex. « ws://127.0.0.1:8765 ».
  String get description;

  /// Démarre la connexion. Ne lève pas d'exception : les échecs arrivent sous
  /// forme de [ConnectionEvent] / [ErrorEvent].
  Future<void> start();

  /// Envoie une commande. Renvoie `false` si elle n'a pas pu partir
  /// (backend non connecté).
  bool send(ClientCommand command);

  Future<void> dispose();
}
