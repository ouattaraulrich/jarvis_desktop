import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../backend/protocol.dart';

/// Apparence visée de l'orbe pour un état donné. L'orbe glisse en douceur
/// d'une apparence à l'autre.
class OrbLook {
  const OrbLook({
    required this.radius,
    required this.speed,
    required this.palette,
    this.glow = 0.4,
    this.ripple = 0,
    this.arc = 0,
    this.levelGain = 0,
    this.breath = 0.04,
  });

  final double radius;
  final double speed;
  final List<Color> palette; // 4 couleurs
  final double glow;
  final double ripple; // ondes autour (écoute)
  final double arc; // arc qui tourne (réflexion / exécution)
  final double levelGain; // combien le son gonfle l'orbe
  final double breath; // respiration au repos

  // Magenta, cyan, bleu, vert d'eau : les rubans de la sphère.
  static const _siri = [
    Color(0xFFE04BF5),
    Color(0xFF1FD6FF),
    Color(0xFF4F5BFF),
    Color(0xFF3CF0B4),
  ];

  static OrbLook of({
    required AssistantStatus status,
    required bool connected,
    required bool confirming,
    required bool hovered,
  }) {
    if (!connected) {
      return const OrbLook(
        radius: 28,
        speed: 0.25,
        glow: 0.12,
        palette: [
          Color(0xFF6B7280),
          Color(0xFF3F4654),
          Color(0xFF8A93A3),
          Color(0xFF4B5262),
        ],
      );
    }
    if (confirming) {
      return const OrbLook(
        radius: 38,
        speed: 0.9,
        glow: 0.7,
        breath: 0.07,
        palette: [
          Color(0xFFFFB648),
          Color(0xFFFF7A45),
          Color(0xFFFFD36B),
          Color(0xFFE84BF0),
        ],
      );
    }
    switch (status) {
      case AssistantStatus.idle:
        return OrbLook(
          radius: hovered ? 34 : 30,
          speed: hovered ? 0.8 : 0.5,
          glow: hovered ? 0.55 : 0.35,
          palette: _siri,
        );
      case AssistantStatus.listening:
        return const OrbLook(
          radius: 42,
          speed: 1.3,
          glow: 0.65,
          ripple: 1,
          levelGain: 10,
          breath: 0.02,
          palette: _siri,
        );
      case AssistantStatus.thinking:
        return const OrbLook(
          radius: 38,
          speed: 2.6,
          glow: 0.5,
          arc: 1,
          palette: [
            Color(0xFF6A7BFF),
            Color(0xFF35E0FF),
            Color(0xFF9B6BFF),
            Color(0xFF4A9BFF),
          ],
        );
      case AssistantStatus.executing:
        return const OrbLook(
          radius: 38,
          speed: 1.9,
          glow: 0.5,
          arc: 1,
          palette: [
            Color(0xFF2EF2C2),
            Color(0xFF35E0FF),
            Color(0xFF3A6BFF),
            Color(0xFF7CFFB2),
          ],
        );
      case AssistantStatus.speaking:
        return const OrbLook(
          radius: 40,
          speed: 1.5,
          glow: 0.6,
          levelGain: 10,
          breath: 0.02,
          palette: [
            Color(0xFFFF5FA2),
            Color(0xFFE84BF0),
            Color(0xFF35E0FF),
            Color(0xFF8B5CFF),
          ],
        );
      case AssistantStatus.error:
        return const OrbLook(
          radius: 34,
          speed: 0.8,
          glow: 0.55,
          palette: [
            Color(0xFFFF4D5E),
            Color(0xFFFF8A3D),
            Color(0xFFB0306A),
            Color(0xFFFF5F7A),
          ],
        );
    }
  }
}

/// Valeurs réellement dessinées, qui rattrapent [OrbLook] image par image.
class _OrbState extends ChangeNotifier {
  double t = 0;
  double radius = 30;
  double speed = 0.5;
  double glow = 0.35;
  double ripple = 0;
  double arc = 0;
  double level = 0;
  double levelGain = 0;
  double breath = 0.04;
  double rippleT = 0;
  List<Color> palette = List.of(OrbLook._siri);

  void tick() => notifyListeners();
}

/// L'orbe de Jarvis. Ne réagit pas lui-même aux clics : c'est le parent qui
/// s'en charge, pour pouvoir gérer clic, clic droit et survol ensemble.
class JarvisOrb extends StatefulWidget {
  const JarvisOrb({
    super.key,
    required this.look,
    required this.level,
    this.size = 190,
  });

  final OrbLook look;
  final ValueListenable<double> level;
  final double size;

  @override
  State<JarvisOrb> createState() => _JarvisOrbState();
}

class _JarvisOrbState extends State<JarvisOrb>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _state = _OrbState();
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  void _onTick(Duration elapsed) {
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = elapsed;
    final look = widget.look;
    final s = _state;

    // Rattrapage exponentiel : rapide mais sans à-coups.
    double approach(double from, double to, double rate) =>
        from + (to - from) * (1 - exp(-rate * dt));

    s.speed = approach(s.speed, look.speed, 3);
    s.t += dt * s.speed;
    s.rippleT += dt;
    s.radius = approach(s.radius, look.radius, 7);
    s.glow = approach(s.glow, look.glow, 4);
    s.ripple = approach(s.ripple, look.ripple, 4);
    s.arc = approach(s.arc, look.arc, 4);
    s.levelGain = approach(s.levelGain, look.levelGain, 4);
    s.breath = approach(s.breath, look.breath, 3);
    // Le son monte vite et redescend plus lentement, comme un vumètre.
    final target = widget.level.value;
    s.level = approach(s.level, target, target > s.level ? 18 : 6);
    for (var i = 0; i < s.palette.length; i++) {
      s.palette[i] = Color.lerp(
        s.palette[i],
        look.palette[i],
        1 - exp(-4 * dt),
      )!;
    }
    s.tick();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: _OrbPainter(_state),
      ),
    );
  }
}

class _OrbPainter extends CustomPainter {
  _OrbPainter(this.s) : super(repaint: s);

  final _OrbState s;

  /// Un ruban : un secteur de disque dont les bords s'enroulent autour du
  /// centre (spirale), étroit au cœur et large au bord.
  static Path _ribbon(double length, double width, double swirl) {
    const steps = 14;
    final path = Path()..moveTo(0, 0);
    // Bord d'attaque, du centre vers l'extérieur.
    for (var k = 1; k <= steps; k++) {
      final f = k / steps;
      final a = -width / 2 + swirl * f * f;
      path.lineTo(cos(a) * length * f, sin(a) * length * f);
    }
    // Bord extérieur arrondi.
    path.arcTo(
      Rect.fromCircle(center: Offset.zero, radius: length),
      -width / 2 + swirl,
      width,
      false,
    );
    // Bord de fuite, de l'extérieur vers le centre.
    for (var k = steps; k >= 0; k--) {
      final f = k / steps;
      final a = width / 2 + swirl * f * f * 0.85;
      path.lineTo(cos(a) * length * f, sin(a) * length * f);
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final t = s.t;
    final breathing = 1 + s.breath * sin(t * 2.2);
    final r = (s.radius + s.level * s.levelGain) * breathing;
    final pal = s.palette;
    Color mix(int i) => i < 4 ? pal[i] : Color.lerp(pal[i % 4], pal[(i + 1) % 4], 0.5)!;

    // 1. Ondes discrètes pendant l'écoute.
    if (s.ripple > 0.01) {
      for (var i = 0; i < 3; i++) {
        final phase = ((s.rippleT * 0.55) + i / 3) % 1.0;
        final alpha = (1 - phase) * 0.35 * s.ripple * (0.5 + s.level);
        canvas.drawCircle(
          c,
          r * (1.04 + phase * 0.55),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = mix(i).withValues(alpha: alpha.clamp(0, 1)),
        );
      }
    }

    // 2. Halo violet autour de la sphère.
    canvas.drawCircle(
      c,
      r * 1.15,
      Paint()
        ..color = Color.lerp(const Color(0xFF6A3DFF), pal[0], 0.35)!.withValues(
          alpha: (s.glow * (0.6 + s.level * 0.5)).clamp(0, 1),
        )
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.5),
    );

    // 3. Corps de la sphère : verre sombre, un peu plus clair sur les bords
    // (réfraction).
    final sphere = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, 0.15),
          colors: [Color(0xFF1D1858), Color(0xFF16114A), Color(0xFF3A2E8C)],
          stops: [0, 0.72, 1],
        ).createShader(sphere),
    );

    // 4. Rubans lumineux qui tournent dans des plans différents.
    canvas.save();
    canvas.clipPath(Path()..addOval(sphere.deflate(r * 0.02)));
    canvas.saveLayer(sphere, Paint());
    const ribbons = 5;
    for (var i = 0; i < ribbons; i++) {
      final dir = i.isEven ? 1.0 : -0.7;
      final spin = i * 2 * pi / ribbons + t * dir * (0.5 + 0.1 * i);
      final plane = i * 1.1 + t * 0.19 * (i.isEven ? 1 : -1);
      // Inclinaison 3D : le ruban s'aplatit quand son plan tourne.
      final tilt = 0.4 + 0.6 * (0.5 + 0.5 * sin(t * 0.43 + i * 1.7));
      final length = r * (0.94 + 0.06 * sin(t * 0.9 + i) + 0.06 * s.level);
      final width = 1.45 + 0.35 * sin(t * 0.6 + i * 2.1) + 0.35 * s.level;
      final swirl = 0.55 + 0.25 * sin(t * 0.5 + i);
      final color = mix(i);

      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(plane);
      canvas.scale(1, tilt);
      canvas.rotate(spin);
      final bounds = Rect.fromCircle(center: Offset.zero, radius: length);
      // Bord d'attaque net et lumineux, qui s'efface vers l'arrière du ruban.
      canvas.drawPath(
        _ribbon(length, width, swirl),
        Paint()
          // `plus` (et pas `screen` + flou) : rendu identique avec le moteur
          // GPU de Windows, où l'autre combinaison n'affichait rien.
          ..blendMode = BlendMode.plus
          ..isAntiAlias = true
          ..shader = SweepGradient(
            endAngle: width + swirl,
            colors: [
              Color.lerp(color, Colors.white, 0.22)!.withValues(alpha: 1),
              color.withValues(alpha: 0.82),
              color.withValues(alpha: 0.25),
              color.withValues(alpha: 0),
            ],
            stops: const [0, 0.12, 0.55, 1],
            transform: GradientRotation(-width / 2),
          ).createShader(bounds),
      );
      canvas.restore();
    }

    // 5. Cœur éclatant au centre.
    final core = r * (0.46 + 0.12 * s.level);
    canvas.drawCircle(
      c,
      core * 1.3,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = RadialGradient(
          colors: [pal[1].withValues(alpha: 0.35), pal[1].withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: c, radius: core * 1.3)),
    );
    canvas.drawCircle(
      c,
      core,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.95),
            Colors.white.withValues(alpha: 0.35),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0, 0.22, 1],
        ).createShader(Rect.fromCircle(center: c, radius: core)),
    );
    canvas.restore(); // saveLayer

    // 6. Ombre douce vers le bord, pour le volume.
    canvas.drawRect(
      sphere,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.transparent,
            Colors.transparent,
            const Color(0xFF0A0820).withValues(alpha: 0.55),
          ],
          stops: const [0, 0.7, 1],
        ).createShader(sphere),
    );
    canvas.restore(); // clip

    // 7. Liseré de verre : lumineux et rosé en haut, bleuté en bas.
    final rimShader = SweepGradient(
      colors: [
        const Color(0xFF7FA8FF).withValues(alpha: 0.55), // droite
        const Color(0xFF5B6CFF).withValues(alpha: 0.75), // bas
        const Color(0xFF7C5CFF).withValues(alpha: 0.45), // gauche
        const Color(0xFFFF9BF0).withValues(alpha: 0.95), // haut
        const Color(0xFF7FA8FF).withValues(alpha: 0.55),
      ],
      stops: const [0, 0.25, 0.5, 0.75, 1],
    ).createShader(sphere);
    canvas.drawCircle(
      c,
      r - r * 0.04,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.08
        ..shader = rimShader
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.04),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..shader = rimShader,
    );

    // 8. Reflet léger en haut.
    final highlight = Rect.fromCenter(
      center: c + Offset(0, -r * 0.62),
      width: r * 1.1,
      height: r * 0.42,
    );
    canvas.drawOval(
      highlight,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.16),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(highlight),
    );

    // 9. Arc qui tourne pendant la réflexion / l'exécution.
    if (s.arc > 0.01) {
      final arcRect = Rect.fromCircle(center: c, radius: r + 6);
      final start = t * 2.2;
      canvas.drawArc(
        arcRect,
        start,
        pi * 0.7,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            colors: [
              pal[1].withValues(alpha: 0),
              pal[1].withValues(alpha: 0.85 * s.arc),
            ],
            transform: GradientRotation(start),
            endAngle: pi * 0.7,
          ).createShader(arcRect),
      );
    }
  }

  @override
  bool shouldRepaint(_OrbPainter oldDelegate) => oldDelegate.s != s;
}
