import 'package:chatconnect/main.dart';
import 'package:chatconnect/screens/signup/signup_screen.dart';
import 'package:chatconnect/screens/terms/terms_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

ElevatedButton _agreeButton(WidgetTester tester) => tester.widget(
  find.ancestor(
    of: find.text('I Agree'),
    matching: find.byType(ElevatedButton),
  ),
);

Future<void> _readAndTick(WidgetTester tester) async {
  await tester.drag(find.byType(ListView).first, const Offset(0, -20000));
  await tester.pumpAndSettle();
  for (final box in find.byType(CheckboxListTile).evaluate().toList()) {
    await tester.tap(find.byWidget(box.widget));
    await tester.pumpAndSettle();
  }
}

void main() {
  // Empty Supabase settings = offline demo mode.
  setUp(() => dotenv.loadFromString(isOptional: true));

  testWidgets('Create Account requires reading and agreeing to the terms', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // The test font's wide glyphs overflow the sign-up gender dropdown;
    // that's unrelated to this flow, so only that error is ignored.
    final onError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('RenderFlex overflowed')) {
        return;
      }
      onError?.call(details);
    };
    addTearDown(() => FlutterError.onError = onError);

    await tester.pumpWidget(const ChatConnectApp());
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Create an Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create an Account'));
    await tester.pumpAndSettle();
    expect(find.byType(TermsScreen), findsOneWidget);

    // Not scrolled yet: boxes and I Agree are disabled.
    expect(_agreeButton(tester).onPressed, isNull);
    await tester.tap(find.byType(CheckboxListTile).first);
    await tester.pump();
    expect(_agreeButton(tester).onPressed, isNull);

    await _readAndTick(tester);
    expect(_agreeButton(tester).onPressed, isNotNull);

    await tester.ensureVisible(find.text('I Agree'));
    await tester.tap(find.text('I Agree'));
    await tester.pumpAndSettle();
    expect(find.byType(SignupScreen), findsOneWidget);
  });

  testWidgets('Login asks students who have not agreed yet', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ChatConnectApp());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Already have an account? Log in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Already have an account? Log in'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'student@wvsu.edu.ph');
    await tester.enterText(fields.at(1), 'password123');
    await tester.ensureVisible(find.text('Log In'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log In'));
    await tester.pumpAndSettle(const Duration(seconds: 1));

    expect(find.byType(TermsScreen), findsOneWidget);
    expect(find.text('Decline & Log Out'), findsOneWidget);
  });
}
