import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import 'backend/protocol.dart';
import 'state/assistant_controller.dart';
import 'state/settings.dart';
import 'ui/orb.dart';
import 'ui/panel.dart';
import 'ui/theme.dart';
import 'window/overlay_window.dart';

const appVersion = '1.0.0';

/// Diagnostic (`--opaque`) : fond gris uni au lieu de transparent, pour
/// pouvoir capturer la fenêtre sans montrer ce qu'il y a derrière.
bool debugOpaqueBackground = false;

class JarvisApp extends StatelessWidget {
  const JarvisApp({super.key, required this.settings, this.overlay});

  final AppSettings settings;

  /// `null` dans les tests : pas de vraie fenêtre Windows.
  final OverlayWindow? overlay;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Jarvis',
      debugShowCheckedModeBanner: false,
      theme: buildJarvisTheme(),
      color: Colors.transparent,
      home: JarvisShell(settings: settings, overlay: overlay),
    );
  }
}

class JarvisShell extends StatefulWidget {
  const JarvisShell({super.key, required this.settings, this.overlay});

  final AppSettings settings;
  final OverlayWindow? overlay;

  @override
  State<JarvisShell> createState() => _JarvisShellState();
}

class _JarvisShellState extends State<JarvisShell> implements ShellActions {
  late final AssistantController _c;
  final _orbKey = GlobalKey();
  final _panelKey = GlobalKey();
  Timer? _pollTimer;
  Timer? _placeTimer;
  bool _polling = false;
  bool _orbHovered = false;
  bool _hidden = false;

  OverlayWindow? get _overlay => widget.overlay;

  @override
  AppSettings get settings => widget.settings;

  @override
  void initState() {
    super.initState();
    _c = AssistantController(settings.createBackend(appVersion: appVersion));
    _c.addListener(_onControllerChanged);
    unawaited(_c.start());

    if (_overlay != null) {
      // Le curseur est surveillé ~25 fois par seconde pour savoir si la
      // fenêtre doit capter les clics (sur l'orbe / le panneau) ou non.
      _pollTimer = Timer.periodic(const Duration(milliseconds: 40), (_) => _pollCursor());
      // Barre des tâches déplacée, résolution changée : on se replace.
      _placeTimer = Timer.periodic(const Duration(seconds: 3), (_) => _overlay!.place());
      unawaited(_registerHotkeys());
      if (Platform.isWindows) {
        launchAtStartup.setup(appName: 'Jarvis', appPath: Platform.resolvedExecutable);
      }
    }
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  // --- Clics traversants -----------------------------------------------------

  Rect? _rectOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _pollCursor() async {
    final overlay = _overlay;
    if (overlay == null || _polling || _hidden) return;
    _polling = true;
    try {
      final p = await overlay.cursorInWindow();
      if (p == null || !mounted) return;
      final orb = _rectOf(_orbKey);
      final orbHit = orb != null && (p - orb.center).distance <= 58;
      final panel = _c.panelVisible ? _rectOf(_panelKey)?.inflate(4) : null;
      final panelHit = panel != null && panel.contains(p);
      await overlay.setInteractive(orbHit || panelHit);
      if (orbHit != _orbHovered && mounted) setState(() => _orbHovered = orbHit);
    } catch (_) {
      // Lecture du curseur impossible à cet instant : on réessaiera.
    } finally {
      _polling = false;
    }
  }

  // --- Raccourcis globaux ------------------------------------------------------

  Future<void> _registerHotkeys() async {
    Future<void> reg(PhysicalKeyboardKey key, VoidCallback action) async {
      try {
        await hotKeyManager.register(
          HotKey(
            key: key,
            modifiers: [HotKeyModifier.control, HotKeyModifier.alt],
            scope: HotKeyScope.system,
          ),
          keyDownHandler: (_) => action(),
        );
      } catch (e) {
        debugPrint('[jarvis] raccourci indisponible ($key) : $e');
      }
    }

    await hotKeyManager.unregisterAll();
    await reg(PhysicalKeyboardKey.keyJ, () async {
      await _ensureShown();
      _c.toggleListening();
    });
    await reg(PhysicalKeyboardKey.keyK, _c.interrupt);
  }

  Future<void> _ensureShown() async {
    if (!_hidden) return;
    _hidden = false;
    await windowManager.show();
    await windowManager.setAlwaysOnTop(true);
  }

  // --- Interactions avec l'orbe -------------------------------------------------

  void _onOrbTap() => _c.toggleListening();

  void _onOrbSecondaryTap() =>
      _c.settingsOpen ? _c.closeSettings() : _c.openSettings();

  void _onEscape() {
    if (_c.confirmation != null) {
      _c.answerConfirmation(false);
      return;
    }
    _c.closeSettings();
  }

  // --- ShellActions (réglages) --------------------------------------------------

  @override
  Future<String?> applyBackend({required bool demo, required String url}) async {
    final trimmed = url.trim();
    if (!demo) {
      final problem = AppSettings.validateUrl(trimmed);
      if (problem != null) return problem;
    }
    settings
      ..demoMode = demo
      ..backendUrl = trimmed.isEmpty ? AppSettings.defaultBackendUrl : trimmed;
    await settings.save();
    await _c.swapBackend(settings.createBackend(appVersion: appVersion));
    return null;
  }

  @override
  Future<bool> isLaunchAtStartupEnabled() async {
    if (_overlay == null) return false;
    try {
      return await launchAtStartup.isEnabled();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> setLaunchAtStartup(bool enabled) async {
    if (_overlay == null) return;
    try {
      enabled ? await launchAtStartup.enable() : await launchAtStartup.disable();
    } catch (e) {
      debugPrint('[jarvis] démarrage automatique : $e');
    }
  }

  @override
  Future<void> hideOrb() async {
    _c.closeSettings();
    _hidden = true;
    await windowManager.hide();
  }

  @override
  Future<void> quit() async {
    _pollTimer?.cancel();
    await hotKeyManager.unregisterAll();
    await _c.backend.dispose();
    await windowManager.destroy();
    exit(0);
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _placeTimer?.cancel();
    _c.removeListener(_onControllerChanged);
    _c.dispose();
    super.dispose();
  }

  // --- Affichage ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final look = OrbLook.of(
      status: _c.status,
      connected: _c.connected,
      confirming: _c.confirmation != null,
      hovered: _orbHovered,
    );
    final showHint = _orbHovered && !_c.panelVisible && _c.status == AssistantStatus.idle;

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _onEscape},
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: debugOpaqueBackground ? const Color(0xFF2A2E38) : Colors.transparent,
          body: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              // Panneau au-dessus de l'orbe.
              Positioned(
                bottom: 178,
                left: 0,
                right: 0,
                child: Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    reverseDuration: const Duration(milliseconds: 180),
                    switchInCurve: Curves.easeOutBack,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: ScaleTransition(
                        scale: Tween(begin: 0.92, end: 1.0).animate(anim),
                        alignment: Alignment.bottomCenter,
                        child: child,
                      ),
                    ),
                    child: _c.panelVisible
                        ? KeyedSubtree(
                            key: _panelKey,
                            child: JarvisPanel(controller: _c, actions: this),
                          )
                        : const SizedBox.shrink(key: ValueKey('no-panel')),
                  ),
                ),
              ),
              // Petite bulle d'aide au survol de l'orbe.
              Positioned(
                bottom: 172,
                child: AnimatedOpacity(
                  opacity: showHint ? 1 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: _HoverHint(demo: _c.isDemo),
                ),
              ),
              // L'orbe.
              Positioned(
                bottom: 12,
                child: GestureDetector(
                  key: _orbKey,
                  behavior: HitTestBehavior.opaque,
                  onTap: _onOrbTap,
                  onSecondaryTap: _onOrbSecondaryTap,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Semantics(
                      button: true,
                      label: 'Jarvis — cliquer pour parler',
                      child: JarvisOrb(look: look, level: _c.audioLevel, size: 190),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Aide au survol de l'orbe : du texte seul, sans fond derrière.
class _HoverHint extends StatelessWidget {
  const _HoverHint({required this.demo});
  final bool demo;

  @override
  Widget build(BuildContext context) {
    return Text(
      '${demo ? 'Mode démo · ' : ''}Cliquer pour parler · clic droit : réglages',
      style: const TextStyle(
        color: Color(0xEEFFFFFF),
        fontSize: 12,
        fontWeight: FontWeight.w500,
        shadows: [
          Shadow(color: Color(0xCC000000), blurRadius: 6),
          Shadow(color: Color(0x99000000), blurRadius: 2),
        ],
      ),
    );
  }
}
