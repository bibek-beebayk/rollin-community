import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:staff_chat/providers/auth_provider.dart';
import 'package:staff_chat/providers/chat_provider.dart';
import 'package:staff_chat/screens/register_screen.dart';

/// Records what was submitted, then fails so the screen stays put.
class _FakeAuth extends ChangeNotifier implements AuthProvider {
  Map<String, Object>? submitted;

  @override
  Future<String> register({
    required String username,
    required String email,
    required String userType,
    required String password,
    required String confirmPassword,
    bool emailMarketingOptIn = false,
  }) async {
    submitted = {
      'username': username,
      'email': email,
      'userType': userType,
      'password': password,
      'optIn': emailMarketingOptIn,
    };
    throw Exception('Username is taken');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<_FakeAuth> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final auth = _FakeAuth();
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: auth),
      ChangeNotifierProvider(create: (_) => ChatProvider()),
    ],
    child: MaterialApp(theme: ThemeData.dark(), home: const RegisterScreen()),
  ));
  await tester.pumpAndSettle();
  return auth;
}

Future<void> _fill(WidgetTester tester,
    {String password = 'secret1', String? confirm}) async {
  Future<void> type(String key, String text) =>
      tester.enterText(find.byKey(Key(key)), text);
  await type('register-username', 'alex');
  await type('register-email', 'alex@example.com');
  await type('register-password', password);
  await type('register-confirm', confirm ?? password);
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('checks the form before sending it', (tester) async {
    final auth = await _pump(tester);

    await _tap(tester, 'Create account');
    expect(find.text('Please fill in all fields.'), findsOneWidget);

    await _fill(tester, confirm: 'different');
    await _tap(tester, 'Create account');
    expect(find.text('Passwords do not match.'), findsOneWidget);

    await _fill(tester, password: 'abc');
    await _tap(tester, 'Create account');
    expect(
        find.text('Password must be at least 6 characters.'), findsOneWidget);

    expect(auth.submitted, isNull);
  });

  testWidgets('sends the details and shows what the server said',
      (tester) async {
    final auth = await _pump(tester);

    await _fill(tester);
    await _tap(tester, 'Email me about offers and rewards (optional)');
    await _tap(tester, 'Create account');

    expect(auth.submitted, {
      'username': 'alex',
      'email': 'alex@example.com',
      'userType': 'player',
      'password': 'secret1',
      'optIn': true,
    });
    expect(find.text('Username is taken'), findsOneWidget);
  });

  testWidgets('offers Google and no account type choice', (tester) async {
    await _pump(tester);

    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Agent'), findsNothing);
    expect(find.text('Player'), findsNothing);
  });

  testWidgets('one button shows both passwords', (tester) async {
    await _pump(tester);
    bool hidden(String key) =>
        tester.widget<TextField>(find.byKey(Key(key))).obscureText;
    expect(hidden('register-password'), isTrue);

    await tester.ensureVisible(find.byTooltip('Show password'));
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();

    expect(hidden('register-password'), isFalse);
    expect(hidden('register-confirm'), isFalse);
  });
}
