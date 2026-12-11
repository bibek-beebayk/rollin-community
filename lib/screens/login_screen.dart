import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_provider.dart';
import '../services/google_auth.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';

const _fieldBorder = Color(0xFF3A3952);
const _errorBorder = Color(0xFFB4586A);
const _errorText = Color(0xFFFFB0B0);
const _errorBackground = Color(0xFF43202A);
const _labelColor = Color(0xFFB9B8C9);
const _mutedColor = Color(0xFFA9A8BC);

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _rememberMe = false;
  bool _showPassword = false;
  bool _googleBusy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSavedUsername();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadSavedUsername() async {
    final prefs = await SharedPreferences.getInstance();
    // Earlier versions saved the password in plain text. Delete any copy;
    // filling in passwords is left to the phone's password manager.
    await prefs.remove('saved_password');
    if (!mounted) return;
    setState(() {
      _rememberMe = prefs.getBool('remember_me') ?? false;
      if (_rememberMe) {
        _usernameController.text = prefs.getString('saved_username') ?? '';
      }
    });
  }

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  void _showError(Object error) {
    if (!mounted) return;
    setState(() => _error = error.toString().replaceAll('Exception: ', ''));
  }

  Future<void> _handleLogin() async {
    final authProvider = context.read<AuthProvider>();
    if (authProvider.isLoading) return;

    final username = _usernameController.text;
    final password = _passwordController.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = 'Enter your username and password.');
      return;
    }

    _clearError();
    final chatProvider = context.read<ChatProvider>();
    final rememberMe = _rememberMe;
    try {
      await authProvider.login(username, password);

      // Warm up staff data in background so Dashboard opens faster.
      unawaited(_preloadStaffSession(authProvider, chatProvider));

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('remember_me', rememberMe);
      if (rememberMe) {
        await prefs.setString('saved_username', username);
      } else {
        await prefs.remove('saved_username');
      }
    } catch (e) {
      _showError(e);
    }
  }

  Future<void> _handleGoogleLogin() async {
    final authProvider = context.read<AuthProvider>();
    final chatProvider = context.read<ChatProvider>();
    _clearError();
    setState(() => _googleBusy = true);
    try {
      final idToken = await GoogleAuth.signIn();
      if (idToken == null) return;
      await authProvider.loginWithGoogle(idToken);
      unawaited(_preloadStaffSession(authProvider, chatProvider));
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  Future<void> _preloadStaffSession(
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
      debugPrint('LoginScreen: staff preload failed: $e');
    }
  }

  void _open(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.watch<AuthProvider>().isLoading;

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
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 450),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                      child: _form(isLoading),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _form(bool isLoading) {
    final busy = isLoading || _googleBusy;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Image.asset(
            'assets/rollin_logo.png',
            width: 280,
            semanticLabel: 'Rollin Community',
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Welcome back',
          textAlign: TextAlign.center,
          style: TextStyle(color: _mutedColor, fontSize: 14),
        ),
        const SizedBox(height: 24),
        if (_error != null) ...[
          _ErrorBanner(_error!),
          const SizedBox(height: 16),
        ],
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _FieldLabel('Username'),
              TextField(
                key: const Key('login-username'),
                controller: _usernameController,
                onChanged: (_) => _clearError(),
                autofillHints: const [AutofillHints.username],
                textInputAction: TextInputAction.next,
                autocorrect: false,
                enableSuggestions: false,
                decoration:
                    _decoration('Enter your username', Icons.person_outline),
              ),
              const SizedBox(height: 16),
              const _FieldLabel('Password'),
              TextField(
                key: const Key('login-password'),
                controller: _passwordController,
                onChanged: (_) => _clearError(),
                onSubmitted: (_) => _handleLogin(),
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.done,
                obscureText: !_showPassword,
                autocorrect: false,
                enableSuggestions: false,
                decoration:
                    _decoration('Enter your password', Icons.lock_outline)
                        .copyWith(
                  suffixIcon: IconButton(
                    tooltip: _showPassword ? 'Hide password' : 'Show password',
                    icon: Icon(
                      _showPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: _mutedColor,
                    ),
                    onPressed: () =>
                        setState(() => _showPassword = !_showPassword),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _rememberMe = !_rememberMe),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Checkbox(
                    value: _rememberMe,
                    onChanged: (value) =>
                        setState(() => _rememberMe = value ?? false),
                    activeColor: AppTheme.primary,
                    checkColor: Colors.white,
                    side: const BorderSide(color: _mutedColor, width: 1.5),
                  ),
                  const Text('Remember me',
                      style: TextStyle(color: Colors.white, fontSize: 13)),
                  const SizedBox(width: 8),
                ],
              ),
            ),
            TextButton(
              onPressed: () => _open(const ForgotPasswordScreen()),
              style: _linkStyle,
              child: const Text('Forgot password?'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: busy ? null : _handleLogin,
          style: FilledButton.styleFrom(
            backgroundColor: AppTheme.primary,
            foregroundColor: Colors.white,
            disabledBackgroundColor: AppTheme.primary.withValues(alpha: 0.6),
            minimumSize: const Size.fromHeight(52),
            shape: _buttonShape,
            textStyle:
                const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          child: isLoading && !_googleBusy
              ? const _Spinner(Colors.white)
              : const Text('Log in'),
        ),
        const SizedBox(height: 16),
        const Row(
          children: [
            Expanded(child: Divider(color: Color(0xFF2C2B40))),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child:
                  Text('or', style: TextStyle(color: _mutedColor, fontSize: 12)),
            ),
            Expanded(child: Divider(color: Color(0xFF2C2B40))),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: busy ? null : _handleGoogleLogin,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF1F1F1F),
            disabledBackgroundColor: Colors.white.withValues(alpha: 0.6),
            minimumSize: const Size.fromHeight(52),
            shape: _buttonShape,
            textStyle:
                const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          icon: _googleBusy
              ? const _Spinner(Color(0xFF1F1F1F))
              : const CustomPaint(
                  size: Size.square(18), painter: _GoogleLogoPainter()),
          label: const Text('Continue with Google'),
        ),
        const SizedBox(height: 24),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('New here?',
                style: TextStyle(color: _mutedColor, fontSize: 14)),
            TextButton(
              onPressed: () => _open(const RegisterScreen()),
              style: _linkStyle,
              child: const Text('Create an account'),
            ),
          ],
        ),
      ],
    );
  }

  InputDecoration _decoration(String hint, IconData icon) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color),
        );
    final idle = _error == null ? _fieldBorder : _errorBorder;

    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF8C8BA1), fontSize: 15),
      prefixIcon: Icon(icon, color: _mutedColor),
      filled: true,
      fillColor: AppTheme.surface,
      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
      border: border(idle),
      enabledBorder: border(idle),
      focusedBorder:
          border(_error == null ? AppTheme.primaryLight : _errorBorder),
    );
  }
}

final _buttonShape =
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));

final _linkStyle = TextButton.styleFrom(
  foregroundColor: AppTheme.primaryLight,
  textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
);

class _FieldLabel extends StatelessWidget {
  final String text;

  const _FieldLabel(this.text);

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

class _ErrorBanner extends StatelessWidget {
  final String message;

  const _ErrorBanner(this.message);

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
