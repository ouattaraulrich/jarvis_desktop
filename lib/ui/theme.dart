import 'package:material_ui/material_ui.dart';

import '../backend/protocol.dart';

abstract final class JarvisColors {
  static const panel = Color(0xF20C0F1C);
  static const panelBorder = Color(0x1FFFFFFF);
  static const text = Color(0xF2FFFFFF);
  static const textDim = Color(0x99FFFFFF);
  static const textFaint = Color(0x66FFFFFF);
  static const bubble = Color(0x1FFFFFFF);
  static const field = Color(0x14FFFFFF);
  static const cyan = Color(0xFF35E0FF);
  static const blue = Color(0xFF3A6BFF);
  static const magenta = Color(0xFFE84BF0);
  static const violet = Color(0xFF8B5CFF);
  static const success = Color(0xFF3DDC97);
  static const danger = Color(0xFFFF4D5E);
  static const warning = Color(0xFFFFB648);

  static Color risk(RiskLevel risk) => switch (risk) {
    RiskLevel.low => cyan,
    RiskLevel.medium => warning,
    RiskLevel.high => const Color(0xFFFF7A45),
    RiskLevel.critical => danger,
  };

  static Color status(AssistantStatus status, {required bool connected}) {
    if (!connected) return const Color(0xFF8A93A3);
    return switch (status) {
      AssistantStatus.idle => cyan,
      AssistantStatus.listening => magenta,
      AssistantStatus.thinking => violet,
      AssistantStatus.executing => success,
      AssistantStatus.speaking => const Color(0xFFFF5FA2),
      AssistantStatus.error => danger,
    };
  }
}

ThemeData buildJarvisTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: JarvisColors.violet,
      brightness: Brightness.dark,
    ),
    fontFamily: 'Segoe UI',
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: Colors.transparent,
  );
  return base.copyWith(
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: JarvisColors.cyan,
      selectionColor: Color(0x5535E0FF),
    ),
    tooltipTheme: const TooltipThemeData(
      decoration: BoxDecoration(
        color: Color(0xF0141828),
        borderRadius: BorderRadius.all(Radius.circular(8)),
      ),
      textStyle: TextStyle(color: JarvisColors.text, fontSize: 12),
    ),
  );
}
