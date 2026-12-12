/// The two Plinko boards and the ball's flight. Classic is a triangle of pegs;
/// Free Drop is a straight-sided field where the player aims the ball. The
/// server picks the slot; this only animates each ball into it.
library;

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

// Horizontal positions are in slot widths from the middle of the board.

/// How far from the middle a Free Drop ball can be released.
const freeDropReach = 3.3;

/// Pegs in each Free Drop row.
const _freeDropPegs = 8;

double _slotWidth(double boardWidth, int rows) => boardWidth / (rows + 1.4);

/// The Free Drop position (-1 to 1) under a touch at [x] pixels.
double dropPositionAt(double x, double boardWidth, int rows) =>
    ((x - boardWidth / 2) / (freeDropReach * _slotWidth(boardWidth, rows)))
        .clamp(-1.0, 1.0);

/// The Classic ball: where it starts, then after each row of pegs, ending on
/// the centre of [slot].
List<double> plinkoPath({
  required int rows,
  required int slot,
  math.Random? random,
}) {
  // Landing in slot k takes k bounces to the right and the rest to the left.
  final steps = [for (var i = 0; i < rows; i++) i < slot ? 0.5 : -0.5]
    ..shuffle(random);
  var x = 0.0;
  return [0, for (final step in steps) x += step];
}

/// The Free Drop ball: from the release point, knocked about by the pegs while
/// drifting to the centre of [slot].
List<double> freeDropPath({
  required int rows,
  required int slot,
  required double drop,
  math.Random? random,
}) {
  final rng = random ?? math.Random();
  final start = drop.clamp(-1.0, 1.0) * freeDropReach;
  final end = slot - rows / 2;
  final wall = rows / 2 + 0.2;
  return [
    start,
    for (var row = 1; row < rows; row++)
      (start +
              (end - start) * row / rows +
              (rng.nextBool() ? 1 : -1) * (0.25 + rng.nextDouble() * 0.35))
          .clamp(-wall, wall),
    end,
  ];
}

/// Seconds a slot stays lit, and a payout floats, after a ball lands.
const _litSeconds = 1.2;

/// How long a ball takes to reach the first peg and the slot, in bounces.
const _longFall = 1.4;
const _bounceSeconds = 0.21;

/// One ball on its way down.
class PlinkoBall {
  final List<double> path;

  /// The scene's clock when it was released.
  final double born;

  /// Pegs it has touched so far.
  int touched = 0;

  PlinkoBall(this.path, this.born);

  /// How far it has got: the whole part counts the pegs passed.
  double stage(double clock) {
    final rows = path.length - 1;
    var units = (clock - born) / _bounceSeconds;
    if (units < _longFall) return math.max(0, units) / _longFall;
    units -= _longFall;
    if (units < rows - 1) return 1 + units;
    return math.min(rows + 1, rows + (units - (rows - 1)) / _longFall);
  }

  bool arrived(double clock) => stage(clock) >= path.length;
}

/// What's moving on the board.
class PlinkoScene {
  /// Seconds the board has been animating.
  double clock = 0;
  final balls = <PlinkoBall>[];

  /// Balls tapped for but not yet placed by the server.
  int waiting = 0;

  /// When each peg, by row and position, and each slot was last hit.
  final pegHits = <(int, double), double>{};
  final slotHits = <int, double>{};

  /// Payouts rising from the slots.
  final floats = <({int slot, String text, bool won, double born})>[];

  bool get still =>
      balls.isEmpty &&
      waiting == 0 &&
      floats.isEmpty &&
      slotHits.values.every((at) => clock - at > _litSeconds);

  void land(int slot, String text, {required bool won}) {
    slotHits[slot] = clock;
    floats.add((slot: slot, text: text, won: won, born: clock));
  }

  /// Forgets effects that have finished.
  void tidy() {
    floats.removeWhere((f) => clock - f.born > _litSeconds);
    pegHits.removeWhere((_, at) => clock - at > 0.4);
  }

  void clear() {
    balls.clear();
    floats.clear();
    pegHits.clear();
    slotHits.clear();
  }
}

/// Where the pegs of a row sit.
List<double> _pegRow(int row, {required bool freeDrop}) {
  // Classic widens row by row. Free Drop rows are all the same width, each
  // shifted a little against the one above.
  final count = freeDrop ? _freeDropPegs : row + 1;
  final shift = !freeDrop ? 0.0 : (row.isOdd ? 0.25 : -0.25);
  return [for (var i = 0; i < count; i++) i - (count - 1) / 2 + shift];
}

/// The peg in [row] a ball heading for [x] bounces off.
double pegUnder(double x, int row, {required bool freeDrop}) =>
    _pegRow(row, freeDrop: freeDrop)
        .reduce((a, b) => (a - x).abs() <= (b - x).abs() ? a : b);

class PlinkoPainter extends CustomPainter {
  final PlinkoScene scene;
  final bool freeDrop;
  final int rows;
  final List<double> multipliers;

  /// Where the next ball waits before being dropped, -1 to 1.
  final double drop;

  PlinkoPainter({
    required this.scene,
    required this.freeDrop,
    required this.rows,
    required this.multipliers,
    required this.drop,
    super.repaint,
  });

  static const _top = 34.0;
  static const _binHeight = 30.0;
  static const _launchY = 14.0;
  static const _ballRadius = 8.0;

  @override
  void paint(Canvas canvas, Size size) {
    final clock = scene.clock;
    final slotWidth = _slotWidth(size.width, rows);
    final middle = size.width / 2;
    final rowHeight = (size.height - _top - _binHeight - 20) / rows;
    double pegY(int row) => _top + row * rowHeight + rowHeight / 2;
    double screenX(double x) => middle + x * slotWidth;
    final color = freeDrop ? Colors.cyanAccent : Colors.redAccent;

    for (var row = 0; row < rows; row++) {
      for (final x in _pegRow(row, freeDrop: freeDrop)) {
        final at = Offset(screenX(x), pegY(row));
        final hit = scene.pegHits[(row, x)];
        final glow =
            hit == null ? 0.0 : (1 - (clock - hit) / 0.35).clamp(0.0, 1.0);
        if (glow > 0) {
          canvas.drawCircle(at, 4 + 9 * (1 - glow),
              Paint()..color = color.withValues(alpha: 0.45 * glow));
        }
        canvas.drawCircle(at, 3.5 + 1.5 * glow,
            Paint()..color = Color.lerp(Colors.white70, color, glow)!);
      }
    }

    if (freeDrop) {
      final wall = Paint()
        ..color = AppTheme.primaryLight.withValues(alpha: 0.5)
        ..strokeWidth = 2;
      for (final side in [-1, 1]) {
        final x = middle + side * (rows + 1) / 2 * slotWidth;
        canvas.drawLine(Offset(x, _top), Offset(x, size.height - 30), wall);
      }
    }

    final binY = size.height - _binHeight;
    for (var i = 0; i < multipliers.length; i++) {
      final center = screenX(i - rows / 2);
      final value = multipliers[i];
      final slotColor = value >= 5
          ? Colors.pinkAccent
          : value >= 1
              ? AppTheme.accent
              : Colors.blueGrey;
      final since = clock - (scene.slotHits[i] ?? -10);
      final lit = since < _litSeconds;
      // The slot gives under the ball and springs back.
      final dip = since < 0.3 ? math.sin(since / 0.3 * math.pi) * 6 : 0.0;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(center - slotWidth / 2 + 1.5, binY + dip, slotWidth - 3,
            _binHeight),
        const Radius.circular(6),
      );
      canvas.drawRRect(
          rect, Paint()..color = slotColor.withValues(alpha: lit ? 1 : 0.35));
      _text(
        canvas,
        value >= 10 ? value.toStringAsFixed(0) : '$value',
        Offset(center, binY + dip + _binHeight / 2),
        size: 10,
        color: lit ? Colors.black : Colors.white,
      );
    }

    if (scene.balls.isEmpty || freeDrop) {
      final reach = freeDropReach * slotWidth;
      final start = Offset(middle + (freeDrop ? drop * reach : 0), _launchY);
      if (freeDrop) {
        // The rail the ball can be dragged along.
        final rail = Paint()
          ..color = Colors.white30
          ..strokeWidth = 1.5;
        for (var x = middle - reach; x < middle + reach; x += 9) {
          canvas.drawLine(Offset(x, _launchY), Offset(x + 4, _launchY), rail);
        }
        canvas.drawCircle(
            start,
            13,
            Paint()
              ..color = Colors.cyanAccent
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5);
      }
      if (scene.waiting == 0) _ball(canvas, start, color);
    }
    if (scene.waiting > 0) {
      final x =
          freeDrop ? screenX(drop.clamp(-1.0, 1.0) * freeDropReach) : middle;
      final pulse = 0.5 + 0.5 * math.sin(clock * 14);
      canvas.drawCircle(Offset(x, _launchY), 10 + 4 * pulse,
          Paint()..color = color.withValues(alpha: 0.35 * (1 - pulse)));
      _ball(canvas, Offset(x, _launchY - 2 * pulse), color);
    }

    for (final ball in scene.balls) {
      final flight = ball.path;
      // Where the ball touches: the release point, a peg in each row, the slot.
      final points = [
        Offset(screenX(flight.first), _launchY),
        for (var row = 0; row < rows && row < flight.length - 1; row++)
          Offset(screenX(pegUnder(flight[row], row, freeDrop: freeDrop)),
              pegY(row) - _ballRadius - 3),
        Offset(screenX(flight.last), binY - _ballRadius),
      ];
      Offset at(double stage) {
        final i = math.min(stage.floor(), points.length - 2);
        final t = (stage - i).clamp(0.0, 1.0);
        final from = points[i], to = points[i + 1];
        // Speeds up as it falls, after a hop off the peg it just hit.
        return Offset(
          from.dx + (to.dx - from.dx) * t,
          from.dy +
              (to.dy - from.dy) * t * t -
              math.sin(t * math.pi) * (i == 0 ? 0 : rowHeight * 0.45),
        );
      }

      final stage = ball.stage(clock);
      for (var i = 5; i > 0; i--) {
        final earlier = ball.stage(clock - i * 0.02);
        if (earlier <= 0) continue;
        canvas.drawCircle(at(earlier), _ballRadius * (1 - i * 0.11),
            Paint()..color = color.withValues(alpha: 0.28 - i * 0.04));
      }
      // Flattened for a moment on each bounce.
      final sinceHit = stage - stage.floor();
      final squash = stage >= 1 && sinceHit < 0.18 ? 1 - sinceHit / 0.18 : 0.0;
      _ball(canvas, at(stage), color, squash: squash);
    }

    for (final float in scene.floats) {
      final t = ((clock - float.born) / _litSeconds).clamp(0.0, 1.0);
      _text(
        canvas,
        float.text,
        Offset(
            screenX(float.slot - rows / 2)
                .clamp(24.0, math.max(24.0, size.width - 24)),
            binY - 14 - 34 * Curves.easeOut.transform(t)),
        size: 14,
        color: (float.won ? Colors.greenAccent : Colors.white70)
            .withValues(alpha: (2 - 2 * t).clamp(0.0, 1.0)),
      );
    }
  }

  void _ball(Canvas canvas, Offset at, Color color, {double squash = 0}) {
    final oval = Rect.fromCenter(
        center: at,
        width: _ballRadius * 2 * (1 + 0.3 * squash),
        height: _ballRadius * 2 * (1 - 0.3 * squash));
    canvas.drawOval(
        oval,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.35, -0.4),
            colors: [Colors.white, color],
          ).createShader(oval));
  }

  void _text(Canvas canvas, String text, Offset center,
      {required double size, required Color color}) {
    final label = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
            fontSize: size, fontWeight: FontWeight.bold, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, center - Offset(label.width / 2, label.height / 2));
  }

  @override
  bool shouldRepaint(PlinkoPainter old) => true;
}
