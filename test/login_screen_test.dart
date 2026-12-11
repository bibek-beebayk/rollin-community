import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_chat/providers/auth_provider.dart';
import 'package:staff_chat/providers/chat_provider.dart';
import 'package:staff_chat/screens/login_screen.dart';

class _FakeAuth extends ChangeNotifier implements AuthProvider {
  final String? failure;
  final attempts = <(String, String)>[];

  _FakeAuth({this.failure});

  @override
  bool get isLoading => false;

  @override
  bool get isStaff => false;

  @override
  Future<void> login(String username, String password) async {
    attempts.add((username, password));
    if (failure != null) throw Exception(failure);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(WidgetTester tester, _FakeAuth auth) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: auth),
      ChangeNotifierProvider(create: (_) => ChatProvider()),
    ],
    child: MaterialApp(theme: ThemeData.dark(), home: const LoginScreen()),
  ));
  await tester.pumpAndSettle();
}

final _username = find.byKey(const Key('login-username'));
final _password = find.byKey(const Key('login-password'));

TextField _field(WidgetTester tester, Finder finder) =>
    tester.widget<TextField>(finder);

Future<void> _tapLogIn(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Log in'));
  await tester.tap(find.text('Log in'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('empty form shows the error on screen and does not log in',
      (tester) async {
    final auth = _FakeAuth();
    await _pump(tester, auth);

    await _tapLogIn(tester);

    expect(find.text('Enter your username and password.'), findsOneWidget);
    expect(auth.attempts, isEmpty);
  });

  testWidgets('a failed login stays on screen until the user types',
      (tester) async {
    await _pump(tester, _FakeAuth(failure: 'Invalid credentials'));

    await tester.enterText(_username, 'alex');
    await tester.enterText(_password, 'wrong');
    await _tapLogIn(tester);
    expect(find.text('Invalid credentials'), findsOneWidget);

    await tester.enterText(_password, 'again');
    await tester.pump();
    expect(find.text('Invalid credentials'), findsNothing);
  });

  testWidgets('the password can be shown and hidden', (tester) async {
    await _pump(tester, _FakeAuth());
    expect(_field(tester, _password).obscureText, isTrue);

    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(_field(tester, _password).obscureText, isFalse);

    await tester.tap(find.byTooltip('Hide password'));
    await tester.pump();
    expect(_field(tester, _password).obscureText, isTrue);
  });

  testWidgets('enter moves to the password, then logs in', (tester) async {
    final auth = _FakeAuth();
    await _pump(tester, auth);
    expect(_field(tester, _username).maxLines, 1);

    await tester.enterText(_username, 'alex');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    await tester.enterText(_password, 'secret');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(auth.attempts, [('alex', 'secret')]);
  });

  testWidgets('remember me saves the username and never the password',
      (tester) async {
    await _pump(tester, _FakeAuth());

    await tester.enterText(_username, 'alex');
    await tester.enterText(_password, 'secret');
    await tester.tap(find.text('Remember me'));
    await _tapLogIn(tester);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('saved_username'), 'alex');
    expect(prefs.getKeys().map(prefs.get), isNot(contains('secret')));
  });

  testWidgets('a password saved by an older version is deleted',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'remember_me': true,
      'saved_username': 'alex',
      'saved_password': 'old-secret',
    });
    await _pump(tester, _FakeAuth());

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('saved_password'), isFalse);
    expect(_field(tester, _username).controller!.text, 'alex');
    expect(_field(tester, _password).controller!.text, isEmpty);
  });
}
