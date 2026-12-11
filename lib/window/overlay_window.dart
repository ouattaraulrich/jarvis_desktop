import 'package:material_ui/material_ui.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

/// Fenêtre transparente, sans bord, toujours au premier plan, posée en bas au
/// centre de l'écran principal, juste au-dessus de la barre des tâches.
///
/// Sa taille ne change jamais (pas de saccade). Là où rien n'est dessiné, elle
/// laisse passer les clics vers les fenêtres du dessous : l'application
/// surveille le curseur et ne rend la fenêtre cliquable que lorsqu'il est sur
/// l'orbe ou sur le panneau. (Même technique que l'île dynamique.)
class OverlayWindow {
  static const size = Size(520, 640);

  /// 1.0 si screen_retriever donne des pixels logiques, sinon le facteur
  /// d'échelle de l'écran (125 %, 150 %...).
  double _unit = 1;
  Rect? _bounds;
  Rect? _workArea;
  bool _ignoring = true;

  Rect? get bounds => _bounds;

  Future<void> setup() async {
    await windowManager.setAsFrameless();
    await windowManager.setHasShadow(false);
    await windowManager.setIgnoreMouseEvents(true);
    _ignoring = true;
    await _calibrate();
    await place();
  }

  Future<void> _calibrate() async {
    try {
      final display = await screenRetriever.getPrimaryDisplay();
      final view = WidgetsBinding.instance.platformDispatcher.views.first;
      final physicalW = view.display.size.width;
      final dpr = view.devicePixelRatio;
      final w = display.size.width;
      _unit = (w - physicalW).abs() < (w - physicalW / dpr).abs() ? dpr : 1.0;
    } catch (e) {
      debugPrint('[jarvis] calibration de l’écran impossible : $e');
    }
  }

  /// Place la fenêtre en bas au centre de la zone utile (sans la barre des
  /// tâches). Renvoie `true` si la position a changé.
  Future<bool> place() async {
    try {
      final display = await screenRetriever.getPrimaryDisplay();
      final origin = (display.visiblePosition ?? Offset.zero) / _unit;
      final area = (display.visibleSize ?? display.size) / _unit;
      final work = origin & area;
      if (work == _workArea && _bounds != null) return false;
      _workArea = work;
      final left = work.left + (work.width - size.width) / 2;
      final top = work.bottom - size.height;
      _bounds = Rect.fromLTWH(left, top, size.width, size.height);
      await windowManager.setBounds(_bounds);
      return true;
    } catch (e) {
      debugPrint('[jarvis] placement de la fenêtre impossible : $e');
      _bounds = await windowManager.getBounds();
      return false;
    }
  }

  /// Position du curseur dans la fenêtre (pixels logiques), ou `null`.
  Future<Offset?> cursorInWindow() async {
    final b = _bounds;
    if (b == null) return null;
    final raw = await screenRetriever.getCursorScreenPoint();
    return raw / _unit - b.topLeft;
  }

  /// Rend la fenêtre cliquable (`true`) ou transparente aux clics (`false`).
  Future<void> setInteractive(bool interactive) async {
    final ignore = !interactive;
    if (ignore == _ignoring) return;
    _ignoring = ignore;
    await windowManager.setIgnoreMouseEvents(ignore);
  }

  bool get isInteractive => !_ignoring;
}
