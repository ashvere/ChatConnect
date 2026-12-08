import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:chatconnect/constants/terms_of_care.dart';
import 'package:chatconnect/main.dart';
import 'package:chatconnect/models/chat_message.dart';
import 'package:chatconnect/screens/signup/complete_profile_screen.dart';
import 'package:chatconnect/screens/terms/terms_screen.dart';
import 'package:chatconnect/models/user_profile.dart';
import 'package:chatconnect/screens/chat/chat_screen.dart';
import 'package:chatconnect/screens/kai_hub/kai_hub_screen.dart';
import 'package:chatconnect/screens/login/forgot_password_dialog.dart';
import 'package:chatconnect/screens/profile/profile_screen.dart';
import 'package:chatconnect/screens/sos/sos_screen.dart';
import 'package:chatconnect/services/auth_service.dart';
import 'package:chatconnect/services/chat_repository.dart';
import 'package:chatconnect/services/demo/demo_store.dart';
import 'package:chatconnect/services/journal_service.dart';
import 'package:chatconnect/services/kai_settings.dart';
import 'package:chatconnect/services/live_chat_repository.dart';
import 'package:chatconnect/services/mock_auth_service.dart';
import 'package:chatconnect/services/office_service.dart';
import 'package:chatconnect/services/student_support_service.dart';

/// Records the reset, and refuses the first code.
class _Auth extends MockAuthService {
  String? password;
  bool cancelled = false;

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    if (code != '123456') throw Exception('That code is wrong or expired.');
    password = newPassword;
  }

  @override
  Future<void> cancelPasswordReset() async => cancelled = true;
}

Future<MockAuthService> _signedIn([DemoStore? store]) async {
  final auth = MockAuthService(demoStore: store);
  await auth.signIn(identifier: 'a@b.c', password: 'x');
  return auth;
}

void main() {
  setUp(() {
    dotenv.loadFromString(isOptional: true);
    SharedPreferences.setMockInitialValues({});
  });

  test('journal entries are still there after the app restarts', () async {
    final auth = await _signedIn();
    final first = JournalService(auth);
    expect(
      await first.addEntry(title: 'One', content: 'a', moodEmoji: '😊'),
      isTrue,
    );
    expect(await first.addEntry(title: 'Two', content: 'b'), isTrue);

    final again = JournalService(auth);
    await pumpEventQueue();
    expect(again.entries.map((e) => e.title), ['Two', 'One']);
    expect(again.entries.last.moodEmoji, '😊');

    expect(await again.deleteEntry(again.entries.first.id), isTrue);
    final third = JournalService(auth);
    await pumpEventQueue();
    expect(third.entries.single.title, 'One');

    await auth.signOut();
    expect(third.entries, isEmpty);
    expect(await third.addEntry(title: 'x', content: 'x'), isFalse);
  });

  test('a damaged journal is never overwritten', () async {
    SharedPreferences.setMockInitialValues({'journal_mock-user-1': 'oops'});
    final journal = JournalService(await _signedIn());
    await pumpEventQueue();
    expect(await journal.addEntry(title: 'x', content: 'x'), isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('journal_mock-user-1'), 'oops');
  });

  test('Kai switches are remembered for the account', () async {
    final auth = await _signedIn();
    KaiSettings(auth)
      ..setChatOn(false)
      ..setInsightsOn(false);
    await pumpEventQueue();
    final again = KaiSettings(auth);
    await pumpEventQueue();
    expect(again.chatOn, isFalse);
    expect(again.insightsOn, isFalse);
    await auth.signOut();
    expect(again.chatOn, isTrue);
  });

  test('clearing AI data erases the Kai conversation', () async {
    dotenv.loadFromString(
      envString: 'KAI_BACKEND_URL=http://127.0.0.1:1',
      isOptional: true,
    );
    final repo = LiveChatRepository();
    await repo.sendMessage(sessionId: 'session-kai-main', text: 'hello');
    expect((await repo.getMessages('session-kai-main')).length, 3);
    repo.clearKaiHistory();
    final left = await repo.getMessages('session-kai-main');
    expect(left.single.sender, MessageSender.kai);
  });

  test('a deletion request reaches the office and can be cancelled', () async {
    final store = DemoStore();
    final auth = await _signedIn(store);
    store.tables.currentUid = () => auth.currentUser?.id;
    final support = StudentSupportService(store.tables, auth);
    await support.requestAccountDeletion();
    await pumpEventQueue();
    expect(support.deletionRequestedAt, isNotNull);

    final staff = await _counselorOffice(store);
    expect(staff.deletionRequests.keys, [auth.currentUser!.id]);

    await support.cancelAccountDeletion();
    await pumpEventQueue();
    expect(support.deletionRequestedAt, isNull);
    expect(staff.deletionRequests, isEmpty);
  });

  testWidgets('Kai off hides the chat box but keeps SOS', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = (await tester.runAsync(_signedIn))!;
    final settings = KaiSettings(auth)..setChatOn(false);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ChatRepository>(create: (_) => LiveChatRepository()),
          ChangeNotifierProvider.value(value: settings),
        ],
        child: const MaterialApp(
          home: ChatScreen(sessionId: 'session-kai-main'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.byTooltip('Emergency SOS'), findsOneWidget);
    await tester.tap(find.text('Turn Kai on'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('the crisis buttons open the SOS screen', (tester) async {
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = DemoStore();
    final auth = (await tester.runAsync(() => _signedIn(store)))!;
    store.tables.currentUid = () => auth.currentUser?.id;
    for (final (screen, label) in [
      (const KaiHubScreen(), 'Crisis support'),
      (const ProfileScreen(), 'Crisis Resources'),
    ]) {
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => screen),
          GoRoute(path: '/sos', builder: (_, _) => const SosScreen()),
        ],
      );
      await tester.pumpWidget(
        MultiProvider(
          key: UniqueKey(),
          providers: [
            ChangeNotifierProvider<AuthService>.value(value: auth),
            Provider<ChatRepository>(create: (_) => LiveChatRepository()),
            ChangeNotifierProvider(create: (_) => KaiSettings(auth)),
            ChangeNotifierProvider(
              create: (_) => StudentSupportService(store.tables, auth),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(SosScreen), findsOneWidget, reason: label);
    }
  });

  testWidgets('first Google login: terms, then profile, then the app', (
    tester,
  ) async {
    // No home screen widget in tests.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('home_widget'),
      (_) async => null,
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('home_widget/updates'),
      (_) async => null,
    );
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ChatConnectApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Already have an account? Log in'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Google'));
    await tester.tap(find.text('Google'));
    await tester.pumpAndSettle();
    expect(find.byType(TermsScreen), findsOneWidget);

    final context = tester.element(find.byType(TermsScreen));
    final auth = context.read<AuthService>();
    await tester.runAsync(() => auth.acceptTerms(TermsOfCare.version));
    await tester.pumpAndSettle();
    expect(find.byType(CompleteProfileScreen), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter your school ID.'), findsOneWidget);
    await tester.tap(find.text('Need help now? Open SOS'));
    await tester.pumpAndSettle();
    expect(find.byType(SosScreen), findsOneWidget);

    await tester.runAsync(
      () => auth.completeProfile(
        fullName: 'Ana',
        studentId: '2025-1234-ab',
        gender: Gender.female,
        birthday: DateTime(2006),
      ),
    );
    expect(auth.needsProfile, isFalse);
    expect(auth.currentUser!.studentId, '2025-1234-AB');
  });

  testWidgets('forgot password: wrong code, then a new password', (
    tester,
  ) async {
    final auth = _Auth();
    bool? changed;
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthService>.value(
        value: auth,
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => changed = await ForgotPasswordDialog.show(
                context,
                email: 'me@wvsu.edu.ph',
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    Finder field(int i) => find.byType(TextField).at(i);
    await tester.enterText(field(0), '000000');
    await tester.enterText(field(1), 'new-password');
    await tester.enterText(field(2), 'different');
    await tester.tap(find.text('Set new password'));
    await tester.pumpAndSettle();
    expect(find.text('The passwords do not match.'), findsOneWidget);
    await tester.enterText(field(2), 'new-password');
    await tester.tap(find.text('Set new password'));
    await tester.pumpAndSettle();
    expect(find.text('That code is wrong or expired.'), findsOneWidget);
    await tester.enterText(field(0), '123456');
    await tester.tap(find.text('Set new password'));
    await tester.pumpAndSettle();
    expect(auth.password, 'new-password');
    expect(changed, isTrue);
    expect(auth.cancelled, isFalse);
  });
}

Future<OfficeService> _counselorOffice(DemoStore store) async {
  final auth = MockAuthService(demoStore: store, appRole: UserRole.counselor);
  await auth.signIn(identifier: 'c@d.e', password: 'x');
  await auth.verifyStaffId(MockAuthService.demoStaffSchoolId);
  final office = OfficeService(store.tables, auth);
  await pumpEventQueue();
  return office;
}
