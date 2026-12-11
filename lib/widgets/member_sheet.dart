import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/support.dart';
import '../services/support_api.dart';
import '../theme/app_theme.dart';
import 'panels.dart';

/// Opens the player's account details over a support chat.
Future<void> showMemberSheet(
    BuildContext context, SupportApi support, int userId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.background,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.75,
      child: MemberDetails(load: () => support.member(userId)),
    ),
  );
}

class MemberDetails extends StatelessWidget {
  final Future<MemberDetail> Function() load;

  const MemberDetails({super.key, required this.load});

  static String _date(DateTime? date) =>
      date == null ? '—' : DateFormat('MMM d, y').format(date.toLocal());

  @override
  Widget build(BuildContext context) {
    return AsyncView<MemberDetail>(
      load: load,
      builder: (context, member, _) => [
        Text(member.username,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        Text(member.email, style: const TextStyle(color: Colors.white60)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            _Tag(member.userType),
            _Tag(member.isVerified ? 'Verified' : 'Not verified',
                color: member.isVerified ? Colors.greenAccent : null),
            if (!member.isActive)
              const _Tag('Deactivated', color: Colors.redAccent),
          ],
        ),
        const SizedBox(height: 12),
        Panel(
          child: Column(
            children: [
              _Fact('Hi-Rollin username', member.hiRollinUsername ?? '—'),
              _Fact('Login streak',
                  '${member.currentStreak} / ${member.streakTarget} days'),
              _Fact('Lifetime paid',
                  '\$${member.lifetimePaid.toStringAsFixed(2)}'),
              _Fact('Pending requests', '${member.pendingRequests}'),
              _Fact('Joined', _date(member.joined)),
              _Fact('Last login', _date(member.lastLogin)),
            ],
          ),
        ),
        const SectionTitle('Recent requests'),
        if (member.recentRequests.isEmpty)
          const Text('No reward requests yet.',
              style: TextStyle(color: Colors.white60)),
        for (final request in member.recentRequests)
          Panel(
            padding: const EdgeInsets.all(12),
            borderColor: request.status == 'pending'
                ? AppTheme.accent.withValues(alpha: 0.5)
                : null,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${request.amountText} · ${request.sourceLabel}',
                          style:
                              const TextStyle(fontWeight: FontWeight.w600)),
                      Text(_date(request.createdAt),
                          style: const TextStyle(
                              fontSize: 12, color: Colors.white60)),
                    ],
                  ),
                ),
                Text(request.statusLabel,
                    style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color? color;

  const _Tag(this.text, {this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color ?? Colors.white38),
        ),
        child: Text(text,
            style: TextStyle(fontSize: 12, color: color ?? Colors.white70)),
      );
}

class _Fact extends StatelessWidget {
  final String label;
  final String value;

  const _Fact(this.label, this.value);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Text(label, style: const TextStyle(color: Colors.white60)),
            const SizedBox(width: 12),
            Expanded(child: Text(value, textAlign: TextAlign.end)),
          ],
        ),
      );
}
