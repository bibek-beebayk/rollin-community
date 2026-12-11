import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../models/staff_request.dart';
import '../../services/requests_api.dart';
import '../../services/support_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/member_sheet.dart';
import '../../widgets/panels.dart';

const _rejectReasons = [
  'Duplicate request',
  'Streak no longer active',
  'Wrong Hi-Rollin username',
];

/// What the confirmation says before a request is changed.
({String title, String body, String button}) _confirmCopy(
    StaffRequest request, String action) {
  final points = request.kind == 'points';
  return switch (action) {
    'approved' => (
        title: 'Approve redemption?',
        body: points
            ? 'This moves the request to the approved queue. Complete it once '
                'the reward has been delivered.'
            : 'This moves the request to the approved queue. You can complete '
                'it after applying the credit.',
        button: 'Approve request',
      ),
    'completed' => (
        title: 'Complete redemption?',
        body: points
            ? 'This marks the reward as delivered. Points were already '
                'deducted when the request was submitted.'
            : 'This marks the credit as paid. Streak-based requests reset the '
                'player streak after completion.',
        button: 'Complete request',
      ),
    _ => (
        title: 'Reject redemption?',
        body: points
            ? 'This refunds the held points to the player and closes the '
                'request. A reason is required.'
            : 'This closes the request and lets the player submit a new one '
                'when eligible. A reason is required.',
        button: 'Reject request',
      ),
  };
}

/// Asks staff to confirm a change. Returns the note to send with it, or null
/// if they cancel. Rejecting requires a reason.
Future<String?> confirmReview(
        BuildContext context, StaffRequest request, String action,
        {String note = ''}) =>
    showDialog<String>(
      context: context,
      builder: (_) =>
          _ConfirmReview(request: request, action: action, note: note),
    );

/// One request in full. Pops `true` if it was changed.
class RequestDetailScreen extends StatefulWidget {
  final StaffRequest request;
  final RequestsApi requests;
  final SupportApi support;

  const RequestDetailScreen({
    super.key,
    required this.request,
    required this.requests,
    required this.support,
  });

  @override
  State<RequestDetailScreen> createState() => _RequestDetailScreenState();
}

class _RequestDetailScreenState extends State<RequestDetailScreen> {
  late final _note = TextEditingController(text: widget.request.staffNote);
  bool _busy = false;

  StaffRequest get request => widget.request;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _review(String action) async {
    final note = await confirmReview(context, request, action,
        note: _note.text.trim());
    if (note == null || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      await widget.requests.review(request, action, note);
      messenger.showSnackBar(SnackBar(content: Text('Request $action')));
      navigator.pop(true);
    } catch (e) {
      final message = errorText(e);
      messenger.showSnackBar(SnackBar(content: Text(message)));
      // Someone else got there first: go back to a fresh list.
      if (message.toLowerCase().contains('already')) {
        navigator.pop(true);
      } else if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  static String _when(DateTime? time) => time == null
      ? '—'
      : DateFormat('MMM d, y · h:mm a').format(time.toLocal());

  @override
  Widget build(BuildContext context) {
    final open = request.isPending || request.isApproved;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Request')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(request.amountText,
                    style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.accent)),
                Text('${request.sourceLabel} · ${request.statusLabel}'),
                const SizedBox(height: 4),
                Text('Requested ${_when(request.createdAt)}',
                    style: const TextStyle(
                        fontSize: 12, color: Colors.white60)),
              ],
            ),
          ),
          Panel(
            onTap: () =>
                showMemberSheet(context, widget.support, request.userId),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(request.username,
                          style:
                              const TextStyle(fontWeight: FontWeight.bold)),
                      Text(request.email,
                          style: const TextStyle(
                              fontSize: 12, color: Colors.white60)),
                    ],
                  ),
                ),
                const Icon(Icons.info_outline),
              ],
            ),
          ),
          if (request.kind != 'points')
            Panel(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Hi-Rollin username',
                            style: TextStyle(
                                fontSize: 12, color: Colors.white60)),
                        Text(
                          request.hiRollinUsername.isEmpty
                              ? 'Not provided'
                              : request.hiRollinUsername,
                          style:
                              const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  if (request.hiRollinUsername.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.copy),
                      tooltip: 'Copy username',
                      onPressed: () {
                        Clipboard.setData(
                            ClipboardData(text: request.hiRollinUsername));
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Copied')));
                      },
                    ),
                ],
              ),
            ),
          if (request.source == 'login_streak') _verification(),
          if (request.kind == 'points') _points(),
          if (request.note.isNotEmpty) _text('Player note', request.note),
          if (!open) ...[
            _text(
              'Resolution',
              [
                request.statusLabel,
                if (request.reviewedBy != null) 'by ${request.reviewedBy}',
                if (request.completedAt ?? request.reviewedAt
                    case final at?)
                  'on ${_when(at)}',
              ].join(' '),
            ),
            if (request.staffNote.isNotEmpty)
              _text('Staff note', request.staffNote),
          ] else ...[
            TextField(
              controller: _note,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Staff note (optional)',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 12),
            if (request.isPending)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy ? null : () => _review('rejected'),
                      style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.redAccent),
                      child: const Text('Reject'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _busy ? null : () => _review('approved'),
                      child: const Text('Approve'),
                    ),
                  ),
                ],
              )
            else
              FilledButton(
                onPressed: _busy ? null : () => _review('completed'),
                child: const Text('Complete payout'),
              ),
          ],
        ],
      ),
    );
  }

  Widget _text(String label, String value) => Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(fontSize: 12, color: Colors.white60)),
            const SizedBox(height: 4),
            Text(value),
          ],
        ),
      );

  Widget _verification() {
    final days = request.loginDays;
    final complete =
        request.consecutive && days.length >= request.targetDays;
    return Panel(
      borderColor: complete ? null : AppTheme.accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${days.length} / ${request.targetDays} verified days',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          Text(
            complete ? 'Consecutive' : 'Needs review',
            style: TextStyle(
                color: complete ? Colors.greenAccent : AppTheme.accent),
          ),
          const SizedBox(height: 8),
          if (days.isEmpty)
            const Text('No login records were found for this request.')
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final day in days)
                  Chip(label: Text(DateFormat('MMM d').format(day))),
              ],
            ),
        ],
      ),
    );
  }

  Widget _points() => _text(
        'Points redemption',
        [
          if (request.pointsAmount != null)
            '${request.pointsAmount} points redeemed',
          if (request.conversionRate != null) 'Rate ${request.conversionRate}',
          if (request.rewardDescription.isNotEmpty) request.rewardDescription,
        ].join('\n'),
      );
}

class _ConfirmReview extends StatefulWidget {
  final StaffRequest request;
  final String action;
  final String note;

  const _ConfirmReview(
      {required this.request, required this.action, required this.note});

  @override
  State<_ConfirmReview> createState() => _ConfirmReviewState();
}

class _ConfirmReviewState extends State<_ConfirmReview> {
  late final _reason = TextEditingController(text: widget.note);

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final rejecting = widget.action == 'rejected';
    final copy = _confirmCopy(request, widget.action);
    return AlertDialog(
      backgroundColor: AppTheme.surface,
      scrollable: true,
      title: Text(copy.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${request.username} · ${request.amountText} · '
              '${request.sourceLabel}',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          if (request.hiRollinUsername.isNotEmpty)
            Text('Hi-Rollin: ${request.hiRollinUsername}'),
          const SizedBox(height: 8),
          Text(copy.body),
          if (rejecting) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              children: [
                for (final reason in _rejectReasons)
                  ActionChip(
                    label: Text(reason),
                    onPressed: () => setState(() => _reason.text = reason),
                  ),
              ],
            ),
            TextField(
              controller: _reason,
              maxLines: 2,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                  labelText: 'Rejection reason (required)'),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: rejecting && _reason.text.trim().isEmpty
              ? null
              : () => Navigator.pop(
                  context, rejecting ? _reason.text.trim() : widget.note),
          style: rejecting
              ? FilledButton.styleFrom(backgroundColor: Colors.redAccent)
              : null,
          child: Text(copy.button),
        ),
      ],
    );
  }
}
