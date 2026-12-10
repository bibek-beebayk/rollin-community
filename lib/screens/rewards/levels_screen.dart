import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../api/api_client.dart';
import '../../models/xp.dart';
import '../../providers/auth_provider.dart';
import '../../services/xp_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/panels.dart';
import '../../widgets/rank_badge.dart';

String _xpRange(RankTier tier) => tier.maxXp == null
    ? '${formatPoints(tier.minXp)}+ XP'
    : '${formatPoints(tier.minXp)} – ${formatPoints(tier.maxXp!)} XP';

/// All rank tiers, with the player's current one highlighted.
class LevelsScreen extends StatelessWidget {
  final ApiClient? api;

  const LevelsScreen({super.key, this.api});

  @override
  Widget build(BuildContext context) {
    final service =
        XpService(api ?? context.read<AuthProvider>().apiClient);

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Rollin Levels')),
      body: AsyncView<RankTiers>(
        load: service.getRankTiers,
        builder: (context, data, _) => [
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text('Climb the ranks. Earn epic rewards. Join the elite.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.textSecondary)),
          ),
          Panel(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Total XP'),
                Text(formatPoints(data.totalXp),
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          for (var i = 0; i < data.tiers.length; i++)
            _tierRow(context, data, i),
          const SectionTitle('How XP works'),
          for (final (emoji, title, body) in const [
            ('🎮', 'Play games', 'Earn XP for every game you play and enjoy.'),
            (
              '🎯',
              'Complete challenges',
              'Daily and weekly challenges give big XP boosts.'
            ),
            (
              '👥',
              'Join the community',
              'Engage, chat, and participate to earn XP.'
            ),
          ])
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Text(emoji, style: const TextStyle(fontSize: 24)),
              title: Text(title),
              subtitle: Text(body),
            ),
        ],
      ),
    );
  }

  Widget _tierRow(BuildContext context, RankTiers data, int index) {
    final tier = data.tiers[index];
    return Panel(
      borderColor: tier.isCurrent ? tierColor(tier.slug) : null,
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => TierScreen(
          tier: tier,
          next: index + 1 < data.tiers.length ? data.tiers[index + 1] : null,
          totalXp: data.totalXp,
        ),
      )),
      child: Row(
        children: [
          RankBadge(rank: tier.slug, badgeUrl: tier.badgeUrl),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tier.label,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                Text(_xpRange(tier),
                    style: const TextStyle(
                        color: AppTheme.textSecondary, fontSize: 12)),
              ],
            ),
          ),
          if (tier.isCurrent)
            const Text('Current', style: TextStyle(color: AppTheme.accent))
          else if (!tier.isUnlocked)
            const Icon(Icons.lock_outline, size: 18),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}

class TierScreen extends StatelessWidget {
  final RankTier tier;
  final RankTier? next;
  final int totalXp;

  const TierScreen(
      {super.key, required this.tier, this.next, required this.totalXp});

  @override
  Widget build(BuildContext context) {
    final subRanges = tier.subRanges;
    RankSubRange? activeSub;
    if (tier.isCurrent && subRanges.isNotEmpty) {
      activeSub = subRanges.firstWhere((s) => totalXp <= s.maxXp,
          orElse: () => subRanges.last);
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: Text('${tier.label} Tier')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
              child: RankBadge(
                  rank: tier.slug, badgeUrl: tier.badgeUrl, size: 96)),
          const SizedBox(height: 8),
          Text(_xpRange(tier), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Panel(
            child: activeSub != null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Current level: ${tier.label} ${activeSub.label}',
                          style:
                              const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 10),
                      ProgressBar((totalXp - activeSub.minXp) /
                          (activeSub.maxXp - activeSub.minXp + 1)),
                      const SizedBox(height: 6),
                      Text(
                          '${formatPoints(totalXp)} / ${formatPoints(activeSub.maxXp + 1)} XP'),
                    ],
                  )
                : Text(tier.isCurrent
                    ? "You're here with ${formatPoints(totalXp)} XP."
                    : tier.isUnlocked
                        ? "Completed - you've already reached this tier."
                        : 'Locked - reach ${formatPoints(tier.minXp)} XP to unlock.'),
          ),
          if (subRanges.isNotEmpty) ...[
            const SectionTitle('Sub-levels'),
            for (final sub in subRanges)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${tier.label} ${sub.label}'),
                trailing: Text(
                    '${formatPoints(sub.minXp)} - ${formatPoints(sub.maxXp)} XP'),
              ),
          ],
          const SectionTitle('Tier perks'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Text('🛡️', style: TextStyle(fontSize: 22)),
            title: const Text('Profile badge'),
            subtitle: Text('Show off your ${tier.label} rank'),
          ),
          if (tier.rankUpBonusRp != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Text('⭐', style: TextStyle(fontSize: 22)),
              title: Text('+${formatPoints(tier.rankUpBonusRp!)} RP'),
              subtitle: Text('One-time reward for reaching ${tier.label}'),
            ),
          if (next != null)
            Panel(
              child: Text(
                'Next unlock: ${next!.label}\nReach ${formatPoints(next!.minXp)} XP'
                '${next!.rankUpBonusRp != null ? ' for +${formatPoints(next!.rankUpBonusRp!)} RP' : ''}',
              ),
            ),
          if (tier.tagline.isNotEmpty)
            Text(tier.tagline,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.textSecondary)),
        ],
      ),
    );
  }
}
