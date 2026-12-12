/// The card table of Rollin Hi-Lo.
library;

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../theme/player_theme.dart';
import '../../utils/json_parse.dart';

const _suits = {'hearts': '♥', 'diamonds': '♦', 'clubs': '♣', 'spades': '♠'};

const winColor = Color(0xFF4ADE80);
const loseColor = Color(0xFFFF5470);

String cardText(dynamic card) {
  final map = asMap(card);
  return '${asString(map['rank'])}${_suits[map['suit']] ?? ''}';
}

bool _isRed(Map<String, dynamic> card) =>
    card['suit'] == 'hearts' || card['suit'] == 'diamonds';

/// A large card that turns over. At [flip] 0 it shows [card], at 1 its back.
class FlipCard extends StatelessWidget {
  final Map<String, dynamic>? card;
  final double flip;

  /// The edge and glow that say how the last call went.
  final Color? glow;

  const FlipCard(
      {super.key, required this.card, required this.flip, this.glow});

  static const width = 144.0;
  static const height = 202.0;

  @override
  Widget build(BuildContext context) {
    final back = card == null || flip > 0.5;
    // Past halfway the back is turned so that it isn't mirrored.
    var angle = card == null ? 0.0 : flip * math.pi;
    if (angle > math.pi / 2) angle -= math.pi;

    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0014)
        ..rotateY(angle),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: glow?.withValues(alpha: 0.75) ?? Colors.black54,
              blurRadius: glow == null ? 14 : 30,
              spreadRadius: glow == null ? 0 : 3,
              offset: glow == null ? const Offset(0, 8) : Offset.zero,
            ),
          ],
        ),
        child: back ? const CardBack() : _face(card!),
      ),
    );
  }

  Widget _face(Map<String, dynamic> card) {
    final color = _isRed(card) ? const Color(0xFFD32F4A) : Colors.black;
    final suit = _suits[card['suit']] ?? '';
    final corner = TextStyle(
        fontSize: 27, height: 1.05, fontWeight: FontWeight.w800, color: color);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0xFFE7E2F5)],
        ),
        border: Border.all(
            color: glow ?? const Color(0xFFCFC7E8), width: glow == null ? 1 : 4),
      ),
      child: Stack(
        children: [
          Text(cardText(card), style: corner),
          Center(
            child: Text(suit, style: TextStyle(fontSize: 86, color: color)),
          ),
          Align(
            alignment: Alignment.bottomRight,
            child: Text(asString(card['rank']), style: corner),
          ),
        ],
      ),
    );
  }
}

class CardBack extends StatelessWidget {
  final double scale;

  const CardBack({super.key, this.scale = 1});

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.all(8 * scale),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16 * scale),
          gradient: PlayerColors.gradient,
          border: Border.all(color: Colors.white, width: 3 * scale),
        ),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10 * scale),
            border: Border.all(color: PlayerColors.gold, width: 2 * scale),
          ),
          child: Text('★',
              style: TextStyle(
                  fontSize: 52 * scale, color: PlayerColors.gold)),
        ),
      );
}

/// A small card already played, with how the call that drew it went.
class TrailCard extends StatelessWidget {
  final Map<String, dynamic> card;

  /// `win`, `push`, `loss`, or null for the dealt card.
  final String? outcome;

  const TrailCard(this.card, {super.key, this.outcome});

  @override
  Widget build(BuildContext context) => Container(
        width: 40,
        height: 50,
        margin: const EdgeInsets.symmetric(horizontal: 3),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            width: 2.5,
            color: switch (outcome) {
              'win' => winColor,
              'push' => PlayerColors.gold,
              'loss' => loseColor,
              _ => const Color(0xFF8D86B0),
            },
          ),
        ),
        child: FittedBox(
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Text(cardText(card),
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color:
                        _isRed(card) ? const Color(0xFFD32F4A) : Colors.black)),
          ),
        ),
      );
}

/// A ring and sparks bursting from behind the card.
class CardBurst extends CustomPainter {
  final double progress;
  final Color color;

  const CardBurst(this.progress, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final centre = size.center(Offset.zero);
    final out = Curves.easeOutCubic.transform(progress);
    final fade = 1 - progress;
    canvas.drawCircle(
        centre,
        70 + out * 120,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10 * fade
          ..color = color.withValues(alpha: fade * 0.8));
    for (var i = 0; i < 28; i++) {
      final angle = i * math.pi * 2 / 28 + (i.isEven ? 0 : 0.1);
      final reach = 80 + out * (i.isEven ? 140 : 100);
      canvas.drawCircle(
          centre + Offset(math.cos(angle), math.sin(angle)) * reach,
          (i.isEven ? 5 : 3) * fade,
          Paint()..color = color.withValues(alpha: fade));
    }
  }

  @override
  bool shouldRepaint(CardBurst old) =>
      old.progress != progress || old.color != color;
}

/// A large Higher or Lower button showing its odds.
class CallButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final double? chance;
  final String? pays;
  final bool chosen;
  final VoidCallback? onPressed;

  const CallButton({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.chance,
    required this.pays,
    required this.chosen,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final lit = onPressed != null || chosen;
    return AnimatedScale(
      scale: chosen ? 1.04 : 1,
      duration: const Duration(milliseconds: 120),
      child: Opacity(
        opacity: lit ? 1 : 0.4,
        child: Material(
          color: color.withValues(alpha: chosen ? 0.45 : 0.18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: color, width: chosen ? 3 : 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, color: color),
                      const SizedBox(width: 6),
                      Text(label,
                          style: displayStyle(context, 19,
                              color: Colors.white)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(pays ?? 'Not possible',
                      style: displayStyle(context, 22, color: color)),
                  const SizedBox(height: 6),
                  // How likely the call is to be right.
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: chance ?? 0,
                      minHeight: 6,
                      color: color,
                      backgroundColor: PlayerColors.track,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                      chance == null
                          ? '–'
                          : '${(chance! * 100).toStringAsFixed(1)}% chance',
                      style: const TextStyle(
                          fontSize: 11, color: PlayerColors.muted)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
