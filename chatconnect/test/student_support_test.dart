import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:chatconnect/models/chat_message.dart';
import 'package:chatconnect/models/chat_session.dart';
import 'package:chatconnect/models/crisis_alert.dart';
import 'package:chatconnect/screens/chat/chat_screen.dart';
import 'package:chatconnect/screens/chat/thread_chat_screen.dart';
import 'package:chatconnect/screens/chat/widgets/sos_overlay.dart';
import 'package:chatconnect/services/chat_repository.dart';
import 'package:chatconnect/services/counselor_chat_repository.dart';
import 'package:chatconnect/services/crisis_alert_reporter.dart';
import 'package:chatconnect/services/demo/demo_store.dart';
import 'package:chatconnect/services/mock_auth_service.dart';
import 'package:chatconnect/services/student_support_service.dart';

/// Kai when its server is down: an ordinary reply, no crisis flags.
class _KaiDown implements ChatRepository {
  @override
  Future<List<ChatSession>> getSessions() async => [];
  @override
  Future<List<ChatMessage>> getMessages(String sessionId) async => [];
  @override
  Future<ChatMessage> sendMessage({
    required String sessionId,
    required String text,
    String? alertRef,
  }) async => ChatMessage(
    id: 'r',
    sessionId: sessionId,
    sender: MessageSender.kai,
    text: 'Trouble connecting',
    createdAt: DateTime.now(),
  );
}

void main() {
  late DemoStore store;
  late MockAuthService auth;
  late StudentSupportService support;

  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    store = DemoStore();
    auth = MockAuthService(demoStore: store);
    store.tables.currentUid = () => auth.currentUser?.id;
    await tester.runAsync(() => auth.signIn(identifier: 'a', password: 'b'));
    support = StudentSupportService(store.tables, auth);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ChatRepository>(create: (_) => _KaiDown()),
          Provider<CrisisAlertReporter>(
            create: (_) => DemoCrisisAlertReporter(store, auth),
          ),
          Provider<CounselorChatRepository>(
            create: (_) => DemoCounselorChatRepository(store, auth),
          ),
          ChangeNotifierProvider.value(value: support),
        ],
        child: MaterialApp(home: screen),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a crisis message still shows SOS and alerts when Kai is down', (
    tester,
  ) async {
    await pump(tester, const ChatScreen(sessionId: 'session-kai-main'));
    final before = store.alerts.length;
    await tester.enterText(find.byType(TextField), 'I want to kill myself');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(SosOverlay), findsOneWidget);
    expect(store.alerts.length, before + 1);
    expect(store.alerts.first.source, CrisisSource.keyword);
  });

  testWidgets('an ordinary message does not', (tester) async {
    await pump(tester, const ChatScreen(sessionId: 'session-kai-main'));
    final before = store.alerts.length;
    await tester.enterText(find.byType(TextField), 'I am tired from exams');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(SosOverlay), findsNothing);
    expect(store.alerts.length, before);
  });

  testWidgets('Kai is paused during a human request, SOS stays available', (
    tester,
  ) async {
    await pump(tester, const ChatScreen(sessionId: 'session-kai-main'));
    await support.requestHuman();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Open Guidance chat'), findsOneWidget);
    expect(find.byTooltip('Emergency SOS'), findsOneWidget);
    await tester.tap(find.text('Go back to Kai'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('Guidance chat checks for crisis words and shows Seen', (
    tester,
  ) async {
    await pump(
      tester,
      ThreadChatScreen(
        studentId: 'mock-user-1',
        title: 'Guidance',
        subtitle: '',
        onBack: () {},
        checkCrisis: true,
      ),
    );
    final before = store.alerts.length;
    await tester.enterText(find.byType(TextField), 'Hello po');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Seen'), findsNothing);
    store.markRead(store.threads.first.id, byCounselor: true);
    await tester.pumpAndSettle();
    expect(find.text('Seen'), findsOneWidget);
    expect(store.alerts.length, before);

    await tester.enterText(find.byType(TextField), 'gusto ko nang mamatay');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(SosOverlay), findsOneWidget);
    expect(store.alerts.length, before + 1);
  });

  testWidgets('automatic replies always carry the crisis contacts', (
    tester,
  ) async {
    await pump(
      tester,
      ThreadChatScreen(
        studentId: 'mock-user-1',
        title: 'Guidance',
        subtitle: '',
        onBack: () {},
      ),
    );
    await store.tables.update(
      'office_settings',
      {'id': 1},
      {'out_of_office': true, 'ooo_message': 'Closed'},
    );
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.textContaining('0951-218-0827'), findsOneWidget);
  });
}
