/// Building blocks of the player screens, matching the website.
library;

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/player_theme.dart';

/// The yellow pill used for the main action.
class GoldButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool large;

  const GoldButton(this.label,
      {super.key, required this.onPressed, this.icon, this.large = false});

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: PlayerColors.gold,
          foregroundColor: PlayerColors.onGold,
          shape: const StadiumBorder(),
          minimumSize: Size(0, large ? 52 : 42),
          textStyle: TextStyle(
              fontSize: large ? 17 : 14, fontWeight: FontWeight.w800),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(label)),
            if (icon != null) ...[
              const SizedBox(width: 8),
              Icon(icon, size: large ? 20 : 16),
            ],
          ],
        ),
      );
}

/// A see-through pill for the second action on a colored card.
class GlassButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;
  final IconData? icon;

  const GlassButton(this.label,
      {super.key, required this.onPressed, this.icon});

  @override
  Widget build(BuildContext context) => OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          backgroundColor: Colors.white.withValues(alpha: 0.12),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.28)),
          shape: const StadiumBorder(),
          minimumSize: const Size(0, 46),
          textStyle:
              const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18),
              const SizedBox(width: 8),
            ],
            Flexible(child: Text(label)),
          ],
        ),
      );
}

class GradientButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  const GradientButton(this.label, {super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const ShapeDecoration(
            gradient: PlayerColors.gradient, shape: StadiumBorder()),
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            shadowColor: Colors.transparent,
            shape: const StadiumBorder(),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
          ),
          child: Text(label),
        ),
      );
}

/// The star and balance shown in the header.
class PointsPill extends StatelessWidget {
  final String points;
  final VoidCallback onTap;

  const PointsPill(this.points, {super.key, required this.onTap});

  @override
  Widget build(BuildContext context) => Center(
        child: Material(
          color: PlayerColors.gold.withValues(alpha: 0.14),
          shape: StadiumBorder(
              side: BorderSide(
                  color: PlayerColors.gold.withValues(alpha: 0.5))),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.star_outline,
                      size: 16, color: PlayerColors.gold),
                  const SizedBox(width: 6),
                  Text(points,
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: PlayerColors.gold)),
                ],
              ),
            ),
          ),
        ),
      );
}

/// The purple welcome card with the Hi-Rollin logo.
class HeroCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<Widget> actions;

  const HeroCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border:
            Border.all(color: PlayerColors.gold.withValues(alpha: 0.4)),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4A14A8), Color(0xFF230D55), Color(0xFF130833)],
          stops: [0, 0.55, 1],
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.8, -0.8),
            radius: 0.9,
            colors: [
              PlayerColors.gold.withValues(alpha: 0.28),
              PlayerColors.gold.withValues(alpha: 0),
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(
                    child: Align(
                        alignment: Alignment.centerLeft, child: _LivePill()),
                  ),
                  Image.asset('assets/hi_rollin_logo.png', width: 104),
                ],
              ),
              Text(title, style: displayStyle(context, 27)),
              const SizedBox(height: 10),
              Text(subtitle,
                  style: TextStyle(
                      fontSize: 15,
                      color: Colors.white.withValues(alpha: 0.84))),
              const SizedBox(height: 18),
              for (final (i, action) in actions.indexed) ...[
                if (i > 0) const SizedBox(height: 10),
                action,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LivePill extends StatelessWidget {
  const _LivePill();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: ShapeDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          shape: StadiumBorder(
              side:
                  BorderSide(color: Colors.white.withValues(alpha: 0.2))),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.circle, size: 8, color: Color(0xFFEF4444)),
            SizedBox(width: 8),
            Flexible(
              child: Text('Live now on Hi-Rollin',
                  style:
                      TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );
}

/// A circular progress bar fading from purple to gold.
class ProgressRing extends StatelessWidget {
  /// 0 to 1.
  final double value;
  final double size;
  final double stroke;
  final Widget child;

  const ProgressRing({
    super.key,
    required this.value,
    required this.size,
    required this.child,
    this.stroke = 9,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(
              value.isFinite ? value.clamp(0.0, 1.0) : 0, stroke),
          child: Center(child: child),
        ),
      );
}

class _RingPainter extends CustomPainter {
  final double value;
  final double stroke;

  _RingPainter(this.value, this.stroke);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = PlayerColors.track;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint);
    if (value <= 0) return;
    paint.shader = const LinearGradient(
      begin: Alignment.bottomLeft,
      end: Alignment.topRight,
      colors: [PlayerColors.purple, PlayerColors.gold],
    ).createShader(rect);
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * value, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.stroke != stroke;
}

/// An icon on a small tinted square.
class IconTile extends StatelessWidget {
  final IconData icon;
  final Color color;

  const IconTile(this.icon, {super.key, this.color = PlayerColors.link});

  @override
  Widget build(BuildContext context) => Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: 19, color: color),
      );
}

/// A card's title, with an optional link on the right.
class CardHeading extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;

  const CardHeading(this.title, {super.key, this.action, this.onAction});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            Expanded(child: Text(title, style: displayStyle(context, 18))),
            if (action != null)
              TextButton(onPressed: onAction, child: Text(action!)),
          ],
        ),
      );
}

/// A game's artwork with its name and a Play pill.
class GameTile extends StatelessWidget {
  final String name;
  final String detail;
  final String emoji;
  final String? image;
  final VoidCallback onTap;

  const GameTile({
    super.key,
    required this.name,
    required this.detail,
    required this.emoji,
    required this.onTap,
    this.image,
  });

  @override
  Widget build(BuildContext context) {
    final url = image;
    final fallback = Center(
        child: Text(emoji, style: const TextStyle(fontSize: 56)));
    return SizedBox(
      width: 250,
      height: 190,
      child: Material(
        color: const Color(0xFF24104F),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (url == null)
                fallback
              else
                Image.network(url,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => fallback),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x1F0B0814), Color(0xE60B0814)],
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 12,
                bottom: 12,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: displayStyle(context, 17)),
                          Text(detail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 11, color: PlayerColors.muted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: const ShapeDecoration(
                          color: Colors.white, shape: StadiumBorder()),
                      child: const Text('Play',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Colors.black)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One line of the community pulse card.
class PulseRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;

  const PulseRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => Row(
        children: [
          IconTile(icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700)),
                Text(subtitle,
                    style: const TextStyle(
                        fontSize: 13, color: PlayerColors.muted)),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      );
}

/// A number with a small icon above and a label below.
class StatTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final String label;
  final VoidCallback? onTap;

  const StatTile({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    this.color = PlayerColors.link,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => Material(
        color: PlayerColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: PlayerColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
            child: Column(
              children: [
                IconTile(icon, color: color),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(value, style: displayStyle(context, 20)),
                ),
                const SizedBox(height: 2),
                Text(label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 12, color: PlayerColors.muted)),
              ],
            ),
          ),
        ),
      );
}

/// A small colored label, such as a game's "New".
class TagPill extends StatelessWidget {
  final String text;
  final Color color;
  final Color textColor;

  const TagPill(this.text,
      {super.key,
      this.color = PlayerColors.track,
      this.textColor = Colors.white});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: ShapeDecoration(color: color, shape: const StadiumBorder()),
        child: Text(text,
            style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w700, color: textColor)),
      );
}
