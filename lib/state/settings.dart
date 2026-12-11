import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../backend/demo_backend.dart';
import '../backend/jarvis_backend.dart';
import '../backend/websocket_backend.dart';

/// Réglages de l'application, gardés entre deux lancements.
///
/// Arguments de ligne de commande (prioritaires, non enregistrés) :
/// - `--demo` : force le mode démo ;
/// - `--backend=ws://hote:port/chemin` : se connecte à ce backend.
class AppSettings {
  AppSettings({required this.demoMode, required this.backendUrl});

  static const defaultBackendUrl = 'ws://127.0.0.1:8765';
  static const _kDemo = 'demo_mode';
  static const _kUrl = 'backend_url';

  bool demoMode;
  String backendUrl;

  static Future<AppSettings> load(List<String> args) async {
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings(
      // Tant qu'aucun backend n'est configuré, on démarre en démo pour que
      // l'orbe soit vivant dès le premier lancement.
      demoMode: prefs.getBool(_kDemo) ?? true,
      backendUrl: prefs.getString(_kUrl) ?? defaultBackendUrl,
    );
    for (final arg in args) {
      if (arg == '--demo') settings.demoMode = true;
      if (arg.startsWith('--backend=')) {
        final url = arg.substring('--backend='.length);
        final problem = validateUrl(url);
        if (problem != null) {
          debugPrint('[jarvis] --backend ignoré ($url) : $problem');
          continue;
        }
        settings
          ..backendUrl = url
          ..demoMode = false;
      }
    }
    return settings;
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kDemo, demoMode);
    await prefs.setString(_kUrl, backendUrl);
  }

  /// Vérifie une adresse de backend. Renvoie un message d'erreur, ou `null`.
  static String? validateUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !(uri.scheme == 'ws' || uri.scheme == 'wss')) {
      return 'L’adresse doit commencer par ws:// ou wss://';
    }
    if (uri.host.isEmpty) return 'Il manque l’hôte (ex. 127.0.0.1).';
    return null;
  }

  JarvisBackend createBackend({String appVersion = '1.0.0'}) {
    if (demoMode || validateUrl(backendUrl) != null) {
      // Une adresse invalide ne peut venir que d'un fichier de réglages
      // modifié à la main : on le signale et on reste en démo (badge visible).
      if (!demoMode) debugPrint('[jarvis] adresse backend invalide : $backendUrl');
      demoMode = true;
      return DemoBackend();
    }
    return WebSocketBackend(Uri.parse(backendUrl.trim()), appVersion: appVersion);
  }
}
