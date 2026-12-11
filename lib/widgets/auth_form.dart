/// Pieces shared by the login and registration screens.
library;

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_provider.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';

const authMutedColor = Color(0xFFA9A8BC);
const _fieldBorder = Color(0xFF3A3952);
const _errorBorder = Color(0xFFB4586A);
const _errorText = Color(0xFFFFB0B0);
const _errorBackground = Color(0xFF43202A);
const _labelColor = Color(0xFFB9B8C9);
const _dividerColor = Color(0xFF2C2B40);

final _buttonShape =
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));

final authLinkStyle = TextButton.styleFrom(
  foregroundColor: AppTheme.primaryLight,
  textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
);

/// Warms up staff data in the background so the dashboard opens faster.
Future<void> preloadStaffSession(
    AuthProvider authProvider, ChatProvider chatProvider) async {
  try {
    if (!authProvider.isStaff) return;
    final token = authProvider.accessToken;
    if (token == null || token.isEmpty) return;

    await Future.wait([
      chatProvider.fetchActiveChats(authProvider.apiClient),
      chatProvider.fetchSupportStations(authProvider.apiClient),
    ]);

    chatProvider.connectNotifications(token);
    await NotificationService.initialize(authProvider.apiClient);
  } catch (e) {
    debugPrint('Staff preload failed: $e');
  }
}

/// Dark background with a purple glow, and a centred scrolling column.
class AuthScaffold extends StatelessWidget {
  final List<Widget> children;
  final bool showBack;

  const AuthScaffold({
    super.key,
    required this.children,
    this.showBack = false,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topCenter,
            radius: 0.9,
            colors: [
              AppTheme.primary.withValues(alpha: 0.45),
              AppTheme.primary.withValues(alpha: 0),
            ],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints:
                        BoxConstraints(minHeight: constraints.maxHeight),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 450),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: children,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (showBack)
                const Positioned(
                    top: 4, left: 4, child: BackButton(color: Colors.white)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The logo with a short line under it.
class AuthHeader extends StatelessWidget {
  final String subtitle;
  final double logoWidth;

  const AuthHeader({super.key, required this.subtitle, this.logoWidth = 280});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Image.asset(
          'assets/rollin_logo.png',
          width: logoWidth,
          semanticLabel: 'Rollin Community',
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: authMutedColor, fontSize: 14),
        ),
      ],
    );
  }
}

class AuthFieldLabel extends StatelessWidget {
  final String text;

  const AuthFieldLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
            color: _labelColor, fontSize: 13, fontWeight: FontWeight.w600),
      ),
    );
  }
}

InputDecoration authDecoration(String hint, IconData icon,
    {bool hasError = false}) {
  OutlineInputBorder border(Color color) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color),
      );
  final idle = hasError ? _errorBorder : _fieldBorder;

  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0xFF8C8BA1), fontSize: 15),
    prefixIcon: Icon(icon, color: authMutedColor),
    filled: true,
    fillColor: AppTheme.surface,
    contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
    border: border(idle),
    enabledBorder: border(idle),
    focusedBorder: border(hasError ? _errorBorder : AppTheme.primaryLight),
  );
}

/// The eye button that shows or hides a password field.
class PasswordToggle extends StatelessWidget {
  final bool visible;
  final VoidCallback onPressed;

  const PasswordToggle(
      {super.key, required this.visible, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: visible ? 'Hide password' : 'Show password',
      icon: Icon(
        visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        color: authMutedColor,
      ),
      onPressed: onPressed,
    );
  }
}

class AuthCheckbox extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  const AuthCheckbox({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => onChanged(!value),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Checkbox(
            value: value,
            onChanged: (checked) => onChanged(checked ?? false),
            activeColor: AppTheme.primary,
            checkColor: Colors.white,
            side: const BorderSide(color: authMutedColor, width: 1.5),
          ),
          Flexible(
            child: Text(label,
                style: const TextStyle(color: Colors.white, fontSize: 13)),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}

class AuthErrorBanner extends StatelessWidget {
  final String message;

  const AuthErrorBanner(this.message, {super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: _errorBackground,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: _errorText, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(message,
                  style: const TextStyle(color: _errorText, fontSize: 13)),
            ),
          ],
        ),
      ),
    );
  }
}

class AuthPrimaryButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onPressed;

  const AuthPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.white,
        disabledBackgroundColor: AppTheme.primary.withValues(alpha: 0.6),
        minimumSize: const Size.fromHeight(52),
        shape: _buttonShape,
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      child: loading ? const _Spinner(Colors.white) : Text(label),
    );
  }
}

/// An "or" divider followed by the Continue with Google button.
class GoogleSection extends StatelessWidget {
  final bool loading;
  final VoidCallback? onPressed;

  const GoogleSection({super.key, required this.onPressed, this.loading = false});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        const Row(
          children: [
            Expanded(child: Divider(color: _dividerColor)),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Text('or',
                  style: TextStyle(color: authMutedColor, fontSize: 12)),
            ),
            Expanded(child: Divider(color: _dividerColor)),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF1F1F1F),
            disabledBackgroundColor: Colors.white.withValues(alpha: 0.6),
            minimumSize: const Size.fromHeight(52),
            shape: _buttonShape,
            textStyle:
                const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          icon: loading
              ? const _Spinner(Color(0xFF1F1F1F))
              : const CustomPaint(
                  size: Size.square(18), painter: _GoogleLogoPainter()),
          label: const Text('Continue with Google'),
        ),
      ],
    );
  }
}

/// A line of text followed by a link, centred at the foot of the form.
class AuthFooter extends StatelessWidget {
  final String text;
  final String link;
  final VoidCallback onTap;

  const AuthFooter({
    super.key,
    required this.text,
    required this.link,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(text, style: const TextStyle(color: authMutedColor, fontSize: 14)),
        TextButton(onPressed: onTap, style: authLinkStyle, child: Text(link)),
      ],
    );
  }
}

class _Spinner extends StatelessWidget {
  final Color color;

  const _Spinner(this.color);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 18,
      height: 18,
      child: CircularProgressIndicator(color: color, strokeWidth: 2),
    );
  }
}

/// The four-colour Google "G".
class _GoogleLogoPainter extends CustomPainter {
  const _GoogleLogoPainter();

  static const _blue = Color(0xFF4285F4);

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.2;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;

    void arc(Color color, double fromDegrees, double toDegrees) {
      canvas.drawArc(
        rect,
        fromDegrees * math.pi / 180,
        (toDegrees - fromDegrees) * math.pi / 180,
        false,
        paint..color = color,
      );
    }

    arc(_blue, 0, 45);
    arc(const Color(0xFF34A853), 45, 150);
    arc(const Color(0xFFFBBC05), 150, 210);
    arc(const Color(0xFFEA4335), 210, 318);
    canvas.drawRect(
      Rect.fromLTRB(size.width / 2, size.height / 2 - stroke / 2, size.width,
          size.height / 2 + stroke / 2),
      Paint()..color = _blue,
    );
  }

  @override
  bool shouldRepaint(_GoogleLogoPainter oldDelegate) => false;
}
