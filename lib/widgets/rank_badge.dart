import 'package:flutter/material.dart';

const _tierColors = {
  'bronze': Color(0xFFCD7F32),
  'silver': Color(0xFFC0C7D1),
  'gold': Color(0xFFF5C542),
  'platinum': Color(0xFF7DD3FC),
  'diamond': Color(0xFFA78BFA),
  'rollin_elite': Color(0xFFF472B6),
  'rollin_legend': Color(0xFFFB923C),
};

Color tierColor(String slug) => _tierColors[slug] ?? const Color(0xFFA78BFA);

/// The uploaded badge artwork, or a tinted shield when there is none.
class RankBadge extends StatelessWidget {
  final String rank;
  final String? badgeUrl;
  final double size;

  const RankBadge(
      {super.key, required this.rank, this.badgeUrl, this.size = 48});

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(
      rank.startsWith('rollin') ? Icons.workspace_premium : Icons.shield,
      size: size,
      color: tierColor(rank),
    );
    final url = badgeUrl;
    if (url == null || url.isEmpty) return fallback;
    return Image.network(
      url,
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => fallback,
    );
  }
}
