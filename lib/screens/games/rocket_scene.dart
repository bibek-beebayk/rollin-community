/// The animated sky behind Rollin Rocket. Everything is drawn from the values
/// passed in, so it only animates while the screen keeps rebuilding it.
library;

import 'dart:math' as math;
import 'package:flutter/material.dart';

enum RocketPhase { idle, countdown, flying, crashed, won }

/// How long the crash and cash-out effects play, in seconds.
const rocketEffectSeconds = 2.2;

/// Where the rocket is on its journey, as shown to the player.
String flightStage(double multiplier) {
  if (multiplier >= 10) return 'Deep space';
  if (multiplier >= 5) return 'Orbit';
  if (multiplier >= 2) return 'Stratosphere';
  if (multiplier >= 1.5) return 'Above the clouds';
  return 'Liftoff';
}

class RocketScene extends CustomPainter {
  final RocketPhase phase;

  /// The current multiplier, or the final one once the round is over.
  final double multiplier;

  /// Seconds since launch (frozen when the round ends).
  final double flightSeconds;

  /// A clock that runs while anything is moving.
  final double time;

  /// Seconds since the crash or cash-out.
  final double effectAge;

  /// Turns off shaking for people who asked for less motion.
  final bool calm;

  const RocketScene({
    required this.phase,
    required this.multiplier,
    required this.flightSeconds,
    required this.time,
    required this.effectAge,
    this.calm = false,
  });

  /// 0 on the ground, 1 once far out in space.
  double get _altitude =>
      (math.log(math.max(1, multiplier)) / math.log(12)).clamp(0.0, 1.0);

  /// A repeatable "random" number from 0 to 1.
  static double _noise(int seed) {
    final x = math.sin(seed * 12.9898 + 4.1414) * 43758.5453;
    return x - x.floorToDouble();
  }

  bool get _launched => phase != RocketPhase.idle &&
      phase != RocketPhase.countdown;

  Offset _rocketPosition(Size size) {
    final pad = Offset(size.width * 0.5, size.height - 62);
    if (!_launched) return pad;
    // Rises off the pad, then hovers while the world rushes past.
    final rise = Curves.easeInOut
        .transform((flightSeconds / 4).clamp(0.0, 1.0).toDouble());
    final hover = Offset(size.width * 0.64, size.height * 0.56);
    final wobble = phase == RocketPhase.flying
        ? Offset(math.sin(time * 2.3) * 5, math.cos(time * 3.1) * 4)
        : Offset.zero;
    return Offset.lerp(pad, hover, rise)! + wobble;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    _shake(canvas);

    final travel = _launched ? math.pow(flightSeconds, 1.7).toDouble() : 0.0;
    final speed = phase == RocketPhase.flying
        ? math.min(1.0, flightSeconds / 9)
        : 0.0;

    _sky(canvas, size);
    _stars(canvas, size, travel, speed);
    _planets(canvas, size);
    _clouds(canvas, size, travel);
    _ground(canvas, size, travel);
    _speedLines(canvas, size, speed);

    final rocket = _rocketPosition(size);
    if (_launched) _trail(canvas, size, rocket);
    switch (phase) {
      case RocketPhase.crashed:
        _explosion(canvas, size, rocket);
      case RocketPhase.won:
        // The pilot banks the win and flies on out of sight.
        final away = Curves.easeIn
            .transform((effectAge / 0.9).clamp(0.0, 1.0).toDouble());
        _rocket(canvas, rocket + Offset(away * size.width * 0.6, -away * size.height),
            tilt: 0.55, thrust: 1);
        _coins(canvas, size, rocket);
      case RocketPhase.flying:
        _exhaust(canvas, rocket);
        _rocket(canvas, rocket,
            tilt: 0.55 * (flightSeconds / 3).clamp(0.0, 1.0),
            thrust: 0.6 + speed);
      case RocketPhase.countdown:
        _padSmoke(canvas, rocket);
        _rocket(canvas, rocket, tilt: 0, thrust: 0.2);
      case RocketPhase.idle:
        _rocket(canvas, rocket, tilt: 0, thrust: 0);
    }
    canvas.restore();
  }

  void _shake(Canvas canvas) {
    if (calm) return;
    var strength = 0.0;
    if (phase == RocketPhase.flying) {
      // A kick at lift-off, then rumbling that grows with the altitude.
      strength = math.max(0, 1 - flightSeconds) * 5 + _altitude * 2.5;
    } else if (phase == RocketPhase.crashed) {
      strength = math.max(0, 1 - effectAge / 0.6) * 12;
    }
    if (strength > 0) {
      canvas.translate(
          math.sin(time * 71) * strength, math.cos(time * 93) * strength);
    }
  }

  void _sky(Canvas canvas, Size size) {
    // Evening sky near the ground, deep purple higher up, then black.
    const tops = [Color(0xFF2B1B66), Color(0xFF1A0B45), Color(0xFF05030F)];
    const bottoms = [Color(0xFFD9577A), Color(0xFF4A1D8F), Color(0xFF1A0B3D)];
    Color blend(List<Color> colors) => _altitude < 0.5
        ? Color.lerp(colors[0], colors[1], _altitude * 2)!
        : Color.lerp(colors[1], colors[2], (_altitude - 0.5) * 2)!;
    final rect = (Offset.zero & size).inflate(16);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [blend(tops), blend(bottoms)],
        ).createShader(rect),
    );
  }

  void _stars(Canvas canvas, Size size, double travel, double speed) {
    final visibility = 0.25 + 0.75 * _altitude;
    for (var i = 0; i < 70; i++) {
      final depth = 0.3 + _noise(i + 200) * 0.7;
      final y = (_noise(i) * size.height + travel * 9 * depth) % size.height;
      // Stars drift left as the rocket heads right.
      final x = (_noise(i + 100) * size.width - travel * 3 * depth) % size.width;
      final twinkle = 0.6 + 0.4 * math.sin(time * 3 + i);
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: visibility * depth * twinkle)
        ..strokeWidth = 1 + depth
        ..strokeCap = StrokeCap.round;
      final streak = speed * speed * 34 * depth;
      canvas.drawLine(Offset(x, y), Offset(x - streak * 0.4, y + streak + 0.1), paint);
    }
  }

  void _planets(Canvas canvas, Size size) {
    void planet(double from, Offset at, double radius, List<Color> colors,
        {bool ring = false}) {
      final shown = ((multiplier - from) / from).clamp(0.0, 1.0).toDouble();
      if (shown <= 0) return;
      final centre = at + Offset(0, (1 - shown) * -90);
      final rect = Rect.fromCircle(center: centre, radius: radius);
      canvas.drawCircle(
          centre,
          radius,
          Paint()
            ..shader = RadialGradient(
              center: const Alignment(-0.4, -0.4),
              colors: colors,
            ).createShader(rect));
      if (ring) {
        canvas.save();
        canvas.translate(centre.dx, centre.dy);
        canvas.rotate(-0.4);
        canvas.drawOval(
            Rect.fromCenter(
                center: Offset.zero,
                width: radius * 3.4,
                height: radius * 0.9),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3
              ..color = const Color(0x99F5C542));
        canvas.restore();
      }
    }

    planet(3, Offset(size.width * 0.14, size.height * 0.36), 20,
        const [Color(0xFFF4F1FF), Color(0xFF8D86B0)]);
    planet(7, Offset(size.width * 0.86, size.height * 0.2), 24,
        const [Color(0xFFFFB36B), Color(0xFF9B3B2F)],
        ring: true);
    planet(15, Offset(size.width * 0.18, size.height * 0.82), 34,
        const [Color(0xFF7DD3FC), Color(0xFF1E3A8A)]);
  }

  void _clouds(Canvas canvas, Size size, double travel) {
    final fade = (1 - _altitude * 2.2).clamp(0.0, 1.0).toDouble();
    if (fade <= 0) return;
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.1 * fade);
    for (var i = 0; i < 6; i++) {
      final span = size.height + 80;
      final y = (_noise(i + 300) * span + travel * 22) % span - 40;
      final x = (_noise(i + 400) * size.width - travel * 8) % (size.width + 80) - 40;
      final r = 16 + _noise(i + 500) * 16;
      // One shape, so the overlaps don't show.
      final cloud = Path()
        ..fillType = PathFillType.nonZero
        ..addOval(Rect.fromCircle(center: Offset(x, y), radius: r))
        ..addOval(Rect.fromCircle(center: Offset(x + r, y + 4), radius: r * 0.8))
        ..addOval(Rect.fromCircle(center: Offset(x - r, y + 6), radius: r * 0.7));
      canvas.drawPath(cloud, paint);
    }
  }

  void _ground(Canvas canvas, Size size, double travel) {
    final drop = travel * 30;
    if (drop > 140) return;
    final base = size.height - 26 + drop;
    canvas.drawOval(
        Rect.fromLTWH(-size.width * 0.3, base, size.width * 1.6, 120),
        Paint()..color = const Color(0xFF150A2E));
    final pad = Paint()..color = const Color(0xFF4B3A7A);
    final x = size.width * 0.5;
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(x - 34, base - 6, 68, 10), const Radius.circular(3)),
        pad);
    // The launch tower.
    canvas.drawRect(Rect.fromLTWH(x - 46, base - 72, 6, 74), pad);
    for (var i = 0; i < 4; i++) {
      canvas.drawRect(Rect.fromLTWH(x - 40, base - 66 + i * 18, 14, 3), pad);
    }
    final blink = math.sin(time * 6) > 0 ? 1.0 : 0.25;
    canvas.drawCircle(Offset(x - 43, base - 74), 3,
        Paint()..color = Colors.redAccent.withValues(alpha: blink));
  }

  void _speedLines(Canvas canvas, Size size, double speed) {
    if (speed < 0.25) return;
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: (speed - 0.25) * 0.35)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 14; i++) {
      final length = 24 + _noise(i + 600) * 50;
      final span = size.height + length;
      final y =
          (_noise(i + 700) * span + time * (500 + 300 * _noise(i))) % span;
      final x = _noise(i + 800) * size.width;
      canvas.drawLine(Offset(x, y - length), Offset(x - length * 0.35, y), paint);
    }
  }

  /// The climb so far, drawn as a glowing curve from the launch pad.
  void _trail(Canvas canvas, Size size, Offset rocket) {
    final start = Offset(0, size.height - 30);
    final control = Offset(rocket.dx * 0.62, start.dy);
    final line = Path()
      ..moveTo(start.dx, start.dy)
      ..quadraticBezierTo(control.dx, control.dy, rocket.dx, rocket.dy);
    final area = Path.from(line)
      ..lineTo(rocket.dx, size.height)
      ..lineTo(0, size.height)
      ..close();
    final color = switch (phase) {
      RocketPhase.crashed => const Color(0xFFFF5470),
      RocketPhase.won => const Color(0xFF4ADE80),
      _ => const Color(0xFFF5C542),
    };
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.28), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.12)
      ..strokeWidth = 13;
    canvas.drawPath(line, stroke);
    canvas.drawPath(
        line,
        stroke
          ..color = color.withValues(alpha: 0.28)
          ..strokeWidth = 7);
    canvas.drawPath(
        line,
        stroke
          ..color = color
          ..strokeWidth = 3);
  }

  void _exhaust(Canvas canvas, Offset rocket) {
    final angle = 0.55 * (flightSeconds / 3).clamp(0.0, 1.0);
    final back = Offset(-math.sin(angle), math.cos(angle));
    for (var i = 0; i < 26; i++) {
      final life = (time * 1.6 + _noise(i + 900)) % 1;
      final side = Offset(back.dy, -back.dx) * ((_noise(i + 950) - 0.5) * 30 * life);
      final at = rocket + back * (34 + life * 90) + side;
      final color = Color.lerp(const Color(0xFFFFB347),
          const Color(0xFFB9A7E8), math.min(1, life * 2))!;
      canvas.drawCircle(at, 2 + life * 9,
          Paint()..color = color.withValues(alpha: (1 - life) * 0.5));
    }
  }

  void _padSmoke(Canvas canvas, Offset rocket) {
    for (var i = 0; i < 22; i++) {
      final life = (time * 0.8 + _noise(i + 1000)) % 1;
      final side = i.isEven ? 1 : -1;
      final at = rocket +
          Offset(side * (8 + life * 90 * _noise(i + 1100)),
              34 - life * 14 * _noise(i + 1200));
      canvas.drawCircle(
          at,
          4 + life * 14,
          Paint()
            ..color =
                const Color(0xFFCFC3F2).withValues(alpha: (1 - life) * 0.35));
    }
  }

  /// A soft round light. Much cheaper than a blur.
  void _glow(Canvas canvas, Offset at, double radius, Color color) {
    canvas.drawCircle(
        at,
        radius,
        Paint()
          ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: at, radius: radius)));
  }

  /// A rocket drawn nose-up, tilted clockwise by [tilt] radians.
  void _rocket(Canvas canvas, Offset at,
      {required double tilt, required double thrust}) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(tilt);

    if (thrust > 0) {
      final flicker = 1 + 0.18 * math.sin(time * 47) + 0.1 * math.sin(time * 83);
      final length = (16 + 34 * thrust) * flicker;
      void flame(double width, double reach, Color color) {
        canvas.drawPath(
          Path()
            ..moveTo(-width, 24)
            ..quadraticBezierTo(-width * 0.8, 24 + reach * 0.6, 0, 24 + reach)
            ..quadraticBezierTo(width * 0.8, 24 + reach * 0.6, width, 24)
            ..close(),
          Paint()..color = color,
        );
      }

      _glow(canvas, const Offset(0, 30), 26 + thrust * 12,
          const Color(0x88FF8A3D));
      flame(10, length, const Color(0xFFFF7A2F));
      flame(6, length * 0.68, const Color(0xFFFFD34D));
      flame(3, length * 0.4, Colors.white);
    }

    final fin = Paint()..color = const Color(0xFF8B3DFF);
    for (final side in const [-1.0, 1.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(side * 11, 4)
          ..lineTo(side * 24, 28)
          ..lineTo(side * 10, 22)
          ..close(),
        fin,
      );
    }
    final body = Path()
      ..moveTo(0, -36)
      ..cubicTo(17, -20, 17, 8, 11, 24)
      ..lineTo(-11, 24)
      ..cubicTo(-17, 8, -17, -20, 0, -36)
      ..close();
    canvas.drawPath(
        body,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFFFFFFFF), Color(0xFFE4DDF7), Color(0xFF9C8FC4)],
          ).createShader(const Rect.fromLTWH(-13, -36, 26, 60)));
    canvas.save();
    canvas.clipPath(body);
    canvas.drawRect(const Rect.fromLTWH(-20, -40, 40, 18),
        Paint()..color = const Color(0xFFF5C542));
    canvas.restore();
    canvas.drawCircle(const Offset(0, -8), 7.5, Paint()..color = const Color(0xFFF5C542));
    canvas.drawCircle(const Offset(0, -8), 5.5, Paint()..color = const Color(0xFF38BDF8));
    canvas.drawCircle(const Offset(-2, -10), 1.8, Paint()..color = Colors.white);
    canvas.drawRect(const Rect.fromLTWH(-7, 24, 14, 4),
        Paint()..color = const Color(0xFF4B3A7A));
    canvas.restore();
  }

  void _explosion(Canvas canvas, Size size, Offset at) {
    final t = (effectAge / rocketEffectSeconds).clamp(0.0, 1.0).toDouble();
    final burst = Curves.easeOutCubic.transform(t);
    // A white flash over the whole sky.
    if (effectAge < 0.35) {
      canvas.drawRect((Offset.zero & size).inflate(16),
          Paint()..color = Colors.white.withValues(alpha: (1 - effectAge / 0.35) * 0.7));
    }
    canvas.drawCircle(
        at,
        20 + burst * 130,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8 * (1 - t) + 1
          ..color = const Color(0xFFFF9A4D).withValues(alpha: 1 - t));
    _glow(canvas, at, 42 + burst * 56,
        const Color(0xFFFF5B2E).withValues(alpha: 1 - t));
    const colors = [
      Color(0xFFFFD34D),
      Color(0xFFFF7A2F),
      Color(0xFFE4DDF7),
      Color(0xFF8B3DFF)
    ];
    for (var i = 0; i < 46; i++) {
      final angle = _noise(i + 1300) * math.pi * 2;
      final distance = burst * (40 + _noise(i + 1400) * 150);
      final p = at +
          Offset(math.cos(angle), math.sin(angle)) * distance +
          Offset(0, t * t * 90);
      canvas.drawCircle(p, (2 + _noise(i + 1500) * 4) * (1 - t * 0.7),
          Paint()..color = colors[i % colors.length].withValues(alpha: 1 - t));
    }
  }

  void _coins(Canvas canvas, Size size, Offset from) {
    final t = (effectAge / rocketEffectSeconds).clamp(0.0, 1.0).toDouble();
    for (var i = 0; i < 34; i++) {
      final angle = -math.pi / 2 + (_noise(i + 1600) - 0.5) * 2.4;
      final power = 90 + _noise(i + 1700) * 190;
      final p = from +
          Offset(math.cos(angle), math.sin(angle)) * (power * t * 1.4) +
          Offset(0, 260 * t * t);
      // Squashed back and forth so the coins look like they spin.
      final width = 4 + 8 * math.cos(effectAge * 12 + i).abs();
      final alpha = (1.6 - t * 1.6).clamp(0.0, 1.0).toDouble();
      canvas.drawOval(Rect.fromCenter(center: p, width: width, height: 12),
          Paint()..color = const Color(0xFFF5C542).withValues(alpha: alpha));
      canvas.drawOval(
          Rect.fromCenter(center: p, width: width * 0.45, height: 6),
          Paint()..color = const Color(0xFFFFEFA8).withValues(alpha: alpha));
    }
  }

  @override
  bool shouldRepaint(RocketScene old) =>
      old.phase != phase ||
      old.time != time ||
      old.multiplier != multiplier ||
      old.effectAge != effectAge;
}
