/// The two Plinko boards and the ball's flight. Classic is a triangle of pegs;
/// Free Drop is a straight-sided field where the player aims the ball. The
/// server picks the slot; this only animates the ball into it.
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

class PlinkoPainter extends CustomPainter {
  final bool freeDrop;
  final int rows;
  final List<double> multipliers;
  final List<double>? path;

  /// How far along [path] the ball is, 0 to 1.
  final double progress;

  /// Where the ball waits before being dropped, -1 to 1.
  final double drop;
  final int? landed;

  PlinkoPainter({
    required this.freeDrop,
    required this.rows,
    required this.multipliers,
    required this.path,
    required this.progress,
    required this.drop,
    required this.landed,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final slotWidth = _slotWidth(size.width, rows);
    final middle = size.width / 2;
    const top = 34.0;
    const binHeight = 30.0;
    final rowHeight = (size.height - top - binHeight - 20) / rows;
    double rowY(num row) => top + row * rowHeight;

    final peg = Paint()..color = Colors.white70;
    for (var row = 0; row < rows; row++) {
      // Classic widens row by row. Free Drop rows are all the same width,
      // each shifted a little against the one above.
      final count = freeDrop ? _freeDropPegs : row + 2;
      final shift = !freeDrop
          ? 0.0
          : row.isOdd
              ? 0.25
              : -0.25;
      for (var i = 0; i < count; i++) {
        final x = middle + (i - (count - 1) / 2 + shift) * slotWidth;
        canvas.drawCircle(Offset(x, rowY(row) + rowHeight / 2), 3.5, peg);
      }
    }

    if (freeDrop) {
      final wall = Paint()
        ..color = AppTheme.primaryLight.withValues(alpha: 0.5)
        ..strokeWidth = 2;
      for (final side in [-1, 1]) {
        final x = middle + side * (rows + 1) / 2 * slotWidth;
        canvas.drawLine(Offset(x, top), Offset(x, size.height - 30), wall);
      }
    }

    final binY = size.height - binHeight;
    for (var i = 0; i < multipliers.length; i++) {
      final center = middle + (i - rows / 2) * slotWidth;
      final value = multipliers[i];
      final color = value >= 5
          ? Colors.pinkAccent
          : value >= 1
              ? AppTheme.accent
              : Colors.blueGrey;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
            center - slotWidth / 2 + 1.5, binY, slotWidth - 3, binHeight),
        const Radius.circular(6),
      );
      canvas.drawRRect(
          rect,
          Paint()..color = color.withValues(alpha: landed == i ? 1 : 0.35));
      final label = TextPainter(
        text: TextSpan(
          text: value >= 10 ? value.toStringAsFixed(0) : '$value',
          style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: landed == i ? Colors.black : Colors.white),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(
          canvas,
          Offset(center - label.width / 2,
              binY + (binHeight - label.height) / 2));
    }

    final ball = Paint()
      ..color = freeDrop ? Colors.cyanAccent : Colors.redAccent;
    final flight = path;
    if (flight == null) {
      final reach = freeDropReach * slotWidth;
      final start = Offset(middle + (freeDrop ? drop * reach : 0), 14);
      if (freeDrop) {
        // The rail the ball can be dragged along.
        final rail = Paint()
          ..color = Colors.white30
          ..strokeWidth = 1.5;
        for (var x = middle - reach; x < middle + reach; x += 9) {
          canvas.drawLine(Offset(x, 14), Offset(x + 4, 14), rail);
        }
        canvas.drawCircle(
            start,
            13,
            Paint()
              ..color = Colors.cyanAccent
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5);
      }
      canvas.drawCircle(start, 8, ball);
      return;
    }
    // One segment per row, plus the final fall into the bin.
    final segments = flight.length;
    final scaled = progress.clamp(0.0, 1.0) * segments;
    final index = math.min(scaled.floor(), segments - 1);
    final t = scaled - index;
    double pointY(int i) => i == 0
        ? 14
        : i >= segments
            ? binY - 9
            : rowY(i) - 4;
    final fromX = flight[index];
    final toX = index + 1 < segments ? flight[index + 1] : fromX;
    final x = middle + (fromX + (toX - fromX) * t) * slotWidth;
    // Falls faster toward the next peg, with a hop off the last one.
    final y = pointY(index) +
        (pointY(index + 1) - pointY(index)) * t * t -
        math.sin(t * math.pi) * (index == 0 ? 0 : rowHeight * 0.45);
    canvas.drawCircle(Offset(x, y), 8, ball);
  }

  @override
  bool shouldRepaint(PlinkoPainter old) =>
      old.freeDrop != freeDrop ||
      old.progress != progress ||
      old.drop != drop ||
      old.path != path ||
      old.landed != landed ||
      old.multipliers != multipliers;
}
