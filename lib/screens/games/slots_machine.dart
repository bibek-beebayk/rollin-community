/// The reels and cabinet of Rollin 3x3. Everything is drawn from the values
/// passed in, so it only animates while the screen keeps rebuilding it.
library;

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../theme/player_theme.dart';

const slotGlyphs = {
  'coin': '🪙',
  'gem': '💎',
  'cards': '🃏',
  'bell': '🔔',
  'crown': '👑',
  'seven': '7️⃣',
};

/// One column of symbols. It spins freely until [land] gives it a result.
class SlotReel {
  SlotReel(List<String> shown, this._random) : _strip = [...shown] {
    _loop = List.generate(14, (_) => _any());
  }

  static const _speed = 17.0; // Cells per second.
  static const _overshoot = 0.22;

  final math.Random _random;
  late List<String> _loop;
  List<String> _strip;

  /// Index of the symbol in the top row, fractional while moving.
  double offset = 0;

  bool _free = false;
  bool _landing = false;
  double _start = 0;
  double _from = 0;
  double _duration = 0;

  bool get moving => _free || _landing;

  String _any() => slotGlyphs.keys.elementAt(_random.nextInt(slotGlyphs.length));

  String symbol(int index) =>
      _free ? _loop[index % _loop.length] : _strip[index % _strip.length];

  void spin() {
    // Keep what's showing at the top of the loop, so nothing jumps.
    final shown = [for (var row = 0; row < 3; row++) symbol(offset.round() + row)];
    _loop = [...shown, ...List.generate(11, (_) => _any())];
    offset = 0;
    _free = true;
    _landing = false;
  }

  /// Comes to rest on [result] (top to bottom) [duration] seconds from [now].
  void land(List<String> result, double now, double duration) {
    final top = offset.floor();
    final showing = [for (var i = 0; i < 4; i++) symbol(top + i)];
    final filler = (duration * 14).round();
    // A spare cell above the result leaves room to overshoot.
    _strip = [_any(), ...result, ...List.generate(filler, (_) => _any()), ...showing];
    _from = _strip.length - 4 + (offset - top);
    offset = _from;
    _free = false;
    _landing = true;
    _start = now;
    _duration = duration;
  }

  /// Moves on by [dt] seconds. True on the frame the reel stops.
  bool tick(double now, double dt) {
    if (_free) {
      offset -= _speed * dt;
      return false;
    }
    if (!_landing) return false;
    final t = ((now - _start) / _duration).clamp(0.0, 1.0).toDouble();
    const settle = 0.86;
    if (t < settle) {
      final p = Curves.easeOutQuad.transform(t / settle);
      offset = _from + (1 - _overshoot - _from) * p;
    } else {
      // Falls a little past, then bounces back.
      final p = Curves.easeOut.transform((t - settle) / (1 - settle));
      offset = 1 - _overshoot * (1 - p);
    }
    if (t < 1) return false;
    offset = 1;
    _landing = false;
    return true;
  }
}

class SlotMachine extends StatelessWidget {
  final List<SlotReel> reels;

  /// A clock that runs while anything is moving.
  final double time;

  /// Winning lines as the row used on each reel.
  final List<List<int>> winningLines;

  /// Cells to draw attention to, as `reel-row`.
  final Set<String> teaseCells;

  /// The reel still spinning for a big prize.
  final int? teaseReel;

  /// Seconds since a win, or null.
  final double? winAge;

  const SlotMachine({
    super.key,
    required this.reels,
    required this.time,
    this.winningLines = const [],
    this.teaseCells = const {},
    this.teaseReel,
    this.winAge,
  });

  static const _cell = 92.0;

  @override
  Widget build(BuildContext context) {
    final spinning = reels.any((r) => r.moving);
    // With several wins, show one line at a time.
    final line = winningLines.isEmpty
        ? null
        : winningLines[((winAge ?? 0) / 0.8).floor() % winningLines.length];

    return CustomPaint(
      foregroundPainter: _Lights(
          time: time,
          spinning: spinning,
          winning: winningLines.isNotEmpty && (winAge ?? 99) < 3),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF5B21B6), Color(0xFF26104F)],
          ),
          border: Border.all(color: PlayerColors.gold, width: 2),
          boxShadow: const [
            BoxShadow(color: Color(0x668B3DFF), blurRadius: 24),
          ],
        ),
        child: SizedBox(
          height: _cell * 3,
          child: Stack(
            children: [
              Row(
                children: [
                  for (var i = 0; i < reels.length; i++)
                    Expanded(child: _reel(i, line)),
                ],
              ),
              if (line != null)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _Payline(line, winAge ?? 0)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _reel(int index, List<int>? line) {
    final reel = reels[index];
    final teased = teaseReel == index && reel.moving;
    final fast = reel.moving && teaseReel != index;
    final top = reel.offset.floor();
    final part = reel.offset - top;
    final pulse = 0.5 + 0.5 * math.sin(time * 11);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          // Darker at the ends, like a drum curving away.
          colors: [Color(0xFF0B0814), Color(0xFF2A1D4D), Color(0xFF0B0814)],
        ),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          width: teased ? 3 : 1,
          color: teased
              ? PlayerColors.gold.withValues(alpha: 0.4 + 0.6 * pulse)
              : PlayerColors.border,
        ),
      ),
      child: Stack(
        children: [
          for (var row = 0; row < 4; row++)
            Positioned(
              left: 0,
              right: 0,
              top: (row - part) * _cell,
              height: _cell,
              child: _symbol(index, row, reel.symbol(top + row),
                  moving: reel.moving, fast: fast, line: line),
            ),
        ],
      ),
    );
  }

  Widget _symbol(int reel, int row, String id,
      {required bool moving, required bool fast, required List<int>? line}) {
    final key = '$reel-$row';
    final won = !moving && line != null && line[reel] == row;
    final teased = !moving && teaseCells.contains(key);
    final dimmed = line != null && !won;
    final scale = won
        ? 1.12 + 0.1 * math.sin(time * 10)
        : teased
            ? 1.05 + 0.08 * math.sin(time * 11)
            : 1.0;

    return Container(
      margin: const EdgeInsets.all(4),
      alignment: Alignment.center,
      decoration: won || teased
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: PlayerColors.gold.withValues(alpha: 0.22),
              border: Border.all(color: PlayerColors.gold, width: 2),
            )
          : null,
      child: Opacity(
        opacity: dimmed
            ? 0.3
            : fast
                ? 0.65
                : 1,
        child: Transform.scale(
          scaleX: fast ? 0.92 : scale,
          // Stretched while it flies past.
          scaleY: fast ? 1.3 : scale,
          child: Text(slotGlyphs[id] ?? '?',
              style: const TextStyle(fontSize: 46)),
        ),
      ),
    );
  }
}

/// The line through a win.
class _Payline extends CustomPainter {
  final List<int> rows;
  final double age;

  const _Payline(this.rows, this.age);

  @override
  void paint(Canvas canvas, Size size) {
    Offset at(int reel) => Offset(size.width * (reel + 0.5) / rows.length,
        size.height * (rows[reel] + 0.5) / 3);
    final path = Path()..moveTo(0, at(0).dy);
    for (var reel = 0; reel < rows.length; reel++) {
      path.lineTo(at(reel).dx, at(reel).dy);
    }
    path.lineTo(size.width, at(rows.length - 1).dy);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = PlayerColors.gold.withValues(alpha: 0.45)
      ..strokeWidth = 12
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawPath(path, paint);
    canvas.drawPath(
        path,
        paint
          ..color = Colors.white.withValues(alpha: 0.85)
          ..strokeWidth = 3
          ..maskFilter = null);
  }

  @override
  bool shouldRepaint(_Payline old) => old.rows != rows || old.age != age;
}

/// Bulbs around the cabinet: they chase while spinning and flash on a win.
class _Lights extends CustomPainter {
  final double time;
  final bool spinning;
  final bool winning;

  const _Lights(
      {required this.time, required this.spinning, required this.winning});

  @override
  void paint(Canvas canvas, Size size) {
    final edge = Path()
      ..addRRect(RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(9), const Radius.circular(20)));
    final metric = edge.computeMetrics().first;
    final count = (metric.length / 30).round();
    for (var i = 0; i < count; i++) {
      final at = metric.getTangentForOffset(metric.length * i / count)!.position;
      final lit = winning
          ? (time * 6).floor().isEven == i.isEven
          : spinning
              ? (i - (time * 16).floor()) % 4 == 0
              : i.isEven;
      if (lit) {
        canvas.drawCircle(
            at,
            6,
            Paint()
              ..color = PlayerColors.gold.withValues(alpha: 0.45)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      }
      canvas.drawCircle(
          at,
          3,
          Paint()
            ..color = lit ? const Color(0xFFFFF3C4) : const Color(0xFF7C5CBF));
    }
  }

  @override
  bool shouldRepaint(_Lights old) =>
      old.time != time || old.spinning != spinning || old.winning != winning;
}

/// Coins that burst over the screen after a win.
class CoinBurst extends CustomPainter {
  /// Seconds since the win.
  final double age;
  final int count;

  const CoinBurst({required this.age, required this.count});

  static const seconds = 2.4;

  static double _noise(int seed) {
    final x = math.sin(seed * 12.9898 + 4.1414) * 43758.5453;
    return x - x.floorToDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final from = Offset(size.width / 2, size.height * 0.6);
    for (var i = 0; i < count; i++) {
      final t = ((age - _noise(i + 40) * 0.5) / (seconds - 0.5))
          .clamp(0.0, 1.0)
          .toDouble();
      if (t <= 0 || t >= 1) continue;
      final angle = -math.pi / 2 + (_noise(i) - 0.5) * 2.2;
      final power = size.height * (0.5 + _noise(i + 80) * 0.8);
      final p = from +
          Offset(math.cos(angle), math.sin(angle)) * (power * t * 1.3) +
          Offset(0, size.height * 1.5 * t * t);
      // Squashed back and forth so the coins look like they spin.
      final width = 4 + 11 * math.cos(age * 11 + i).abs();
      final alpha = (2 - t * 2).clamp(0.0, 1.0).toDouble();
      canvas.drawOval(Rect.fromCenter(center: p, width: width, height: 15),
          Paint()..color = PlayerColors.gold.withValues(alpha: alpha));
      canvas.drawOval(
          Rect.fromCenter(center: p, width: width * 0.45, height: 8),
          Paint()..color = const Color(0xFFFFEFA8).withValues(alpha: alpha));
    }
  }

  @override
  bool shouldRepaint(CoinBurst old) => old.age != age;
}
