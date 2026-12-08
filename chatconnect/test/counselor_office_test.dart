import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chatconnect/main_counselor.dart';
import 'package:chatconnect/models/appointment.dart';
import 'package:chatconnect/models/crisis_alert.dart';
import 'package:chatconnect/models/counselor_thread.dart';
import 'package:chatconnect/models/office.dart';
import 'package:chatconnect/models/user_profile.dart';
import 'package:chatconnect/screens/counselor/report_charts.dart';
import 'package:chatconnect/services/counselor_service.dart';
import 'package:chatconnect/services/crisis_alert_reporter.dart';
import 'package:chatconnect/services/demo/demo_store.dart';
import 'package:chatconnect/services/mock_auth_service.dart';
import 'package:chatconnect/services/office_report.dart';
import 'package:chatconnect/services/office_service.dart';
import 'package:chatconnect/services/report_export.dart';
import 'package:chatconnect/screens/counselor/alert_watcher.dart';
import 'package:excel/excel.dart' as xl;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:chatconnect/services/student_support_service.dart';

Future<(DemoStore, MockAuthService)> _counselor() async {
  final store = DemoStore();
  final auth = MockAuthService(demoStore: store, appRole: UserRole.counselor);
  store.tables.currentUid = () => auth.currentUser?.id;
  await auth.signIn(identifier: 'a@b.c', password: 'x');
  await auth.verifyStaffId(MockAuthService.demoStaffSchoolId);
  return (store, auth);
}

Future<(DemoStore, MockAuthService, StudentSupportService)> _student() async {
  final store = DemoStore();
  final auth = MockAuthService(demoStore: store);
  store.tables.currentUid = () => auth.currentUser?.id;
  await auth.signIn(identifier: 'a@b.c', password: 'x');
  final support = StudentSupportService(store.tables, auth);
  await pumpEventQueue();
  return (store, auth, support);
}

void main() {
  setUp(() => dotenv.loadFromString(isOptional: true));

  test('only one counselor can claim an alert, and history is kept', () async {
    final (store, auth) = await _counselor();
    final service = DemoCounselorService(store, auth);
    final office = OfficeService(store.tables, auth);
    final alert = store.alerts.first;
    expect(alert.handledBy, isNull);

    expect(await service.claimAlert(alert.id), isTrue);
    expect(store.alerts.first.handledBy, DemoStore.counselorId);
    expect(store.alerts.first.status, CrisisAlertStatus.acknowledged);
    expect(await service.claimAlert(store.alerts.last.id), isFalse);
    expect(
      await service.claimAlert(store.alerts.last.id, takeOver: true),
      isTrue,
    );

    await service.updateAlert(
      alert.id,
      CrisisAlertStatus.contacted,
      note: 'Called',
    );
    final events = await office.alertEvents(alert.id);
    expect(events.length, 2);
    expect(events.map((e) => e.note), contains('Called'));
  });

  test('overlapping sessions and unavailable times are caught', () async {
    final (store, auth) = await _counselor();
    final service = DemoCounselorService(store, auth);
    final office = OfficeService(store.tables, auth);
    await pumpEventQueue();
    final a = store.appointments.first;
    await service.decideAppointment(a.id, AppointmentStatus.confirmed);
    final me = DemoStore.counselorId;
    final at = a.preferredDate;

    expect(
      service.conflict(me, at.add(const Duration(minutes: 30))),
      isNotNull,
    );
    expect(service.conflict(me, at.add(const Duration(minutes: 45))), isNull);
    expect(service.conflict(me, at, exceptId: a.id), isNull);
    expect(service.conflict('someone-else', at), isNull);

    final monday = DateTime(2027, 1, 4, 9);
    expect(office.availabilityWarning(monday), isNull); // no hours set
    await office.addHours(1, 8 * 60, 12 * 60);
    await office.addBlock(
      DateTime(2027, 1, 4, 10),
      DateTime(2027, 1, 4, 11),
      'Meeting',
    );
    await pumpEventQueue();
    expect(office.availabilityWarning(monday), isNull);
    expect(
      office.availabilityWarning(DateTime(2027, 1, 4, 10, 30)),
      contains('Meeting'),
    );
    expect(office.availabilityWarning(DateTime(2027, 1, 4, 11, 30)), isNotNull);
    expect(office.availabilityWarning(DateTime(2027, 1, 5, 9)), isNotNull);
  });

  test('students only see free times, or any time with no hours set', () async {
    final (store, _, support) = await _student();
    final day = DateTime(2027, 1, 4);
    expect(await support.availableSlots(day), isNull);
    store.tables.add('counselor_hours', {
      'counselor_id': 'c',
      'weekday': 1,
      'start_min': 480,
      'end_min': 720,
    });
    store.tables.add('counselor_blocks', {
      'counselor_id': 'c',
      'starts_at': DateTime(2027, 1, 4, 11).toUtc().toIso8601String(),
      'ends_at': DateTime(2027, 1, 4, 12).toUtc().toIso8601String(),
    });
    // 8:00, 8:45, 9:30 and 10:15 (ends at 11:00, when the block starts).
    expect((await support.availableSlots(day))!.length, 4);
    expect(await support.availableSlots(DateTime(2027, 1, 5)), isEmpty);
  });

  test('talk to a human pauses Kai until the student goes back', () async {
    final (_, _, support) = await _student();
    expect(support.kaiPaused, isFalse);
    await support.requestHuman();
    await pumpEventQueue();
    expect(support.kaiPaused, isTrue);
    await support.resumeKai();
    await pumpEventQueue();
    expect(support.kaiPaused, isFalse);
  });

  test('a request can be accepted by one counselor only', () async {
    final (store, auth) = await _counselor();
    final office = OfficeService(store.tables, auth);
    await pumpEventQueue();
    final id = office.activeHandoffs.single.id;
    expect(await office.acceptHandoff(id), isTrue);
    expect(await office.acceptHandoff(id), isFalse);
  });

  test('out-of-office replies once and leaves the chat waiting', () async {
    final (store, auth) = await _counselor();
    final office = OfficeService(store.tables, auth);
    await office.saveOutOfOffice(on: true, message: 'Closed until Monday');
    final thread = store.threadIdForStudent('demo-s1');
    store.send(thread, 'demo-s1', 'Hello?');
    store.send(thread, 'demo-s1', 'Anyone?');
    expect(store.messagesIn(thread).where((m) => m.isAuto).length, 1);
    expect(
      store.threads.firstWhere((t) => t.id == thread).awaitingCounselor,
      isTrue,
    );
  });

  test('a claimed alert is locked for other counselors', () async {
    final (store, auth) = await _counselor();
    final service = DemoCounselorService(store, auth);
    final theirs = store.alerts.last; // Mr. Lim's
    expect(
      await service.updateAlert(
        theirs.id,
        CrisisAlertStatus.resolved,
        resolutionNote: 'Called, safe now',
      ),
      isFalse,
    );
    expect(store.alerts.last.isOpen, isTrue);
    await service.claimAlert(theirs.id, takeOver: true);
    expect(
      await service.updateAlert(
        theirs.id,
        CrisisAlertStatus.contacted,
        contact: ContactMethod.call,
      ),
      isTrue,
    );
    expect(store.alerts.last.contactMethod, ContactMethod.call);
    expect(store.alerts.last.contactedAt, isNotNull);
  });

  test('unread clears when a counselor opens the chat', () async {
    final (store, _) = await _counselor();
    final id = store.threadIdForStudent('demo-s2');
    CounselorThread thread() => store.threads.firstWhere((t) => t.id == id);
    expect(thread().unread, isTrue);
    store.markRead(id);
    expect(thread().unread, isFalse);
    expect(thread().awaitingCounselor, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    store.send(id, 'demo-s2', 'Hello?');
    expect(thread().unread, isTrue);
  });

  test('flags, year, tags, status and quick replies are saved', () async {
    final (store, auth) = await _counselor();
    final office = OfficeService(store.tables, auth);
    await office.addFlag('demo-s1', 'Dean referred');
    await office.setYear('demo-s1', '2nd year');
    await office.toggleTag('appt-past-1', 'Anxiety');
    await office.saveStatus(presence: Presence.dnd, maxStudents: (5,));
    await office.saveStatus(presence: Presence.offline);
    await office.addQuickReply('Good day!');
    await office.saveAutoAssign('balanced');
    await pumpEventQueue();
    expect(office.flagsOf('demo-s1').single.label, 'Dean referred');
    expect(office.yearOf('demo-s1'), '2nd year');
    expect(office.tagsOf('appt-past-1'), {'Anxiety'});
    expect(office.myStatus.presence, Presence.offline);
    expect(office.myStatus.maxStudents, 5);
    expect(office.quickReplies.single.body, 'Good day!');
    expect(office.settings.autoAssign, 'balanced');
    await office.toggleTag('appt-past-1', 'Anxiety');
    await pumpEventQueue();
    expect(office.tagsOf('appt-past-1'), isEmpty);
  });

  test('exports open, and hide small issue counts', () async {
    final now = DateTime(2026, 11, 10);
    final r = OfficeReport.from(
      appointments: const [],
      alerts: const [],
      events: const [],
      sessions: [
        for (var i = 0; i < 6; i++)
          Appointment(
            id: '$i',
            userId: 's',
            type: AppointmentType.personal,
            subject: 'x',
            preferredDate: now,
            createdAt: now,
            status: AppointmentStatus.confirmed,
            outcome: AppointmentOutcome.completed,
          ),
      ],
      tagsOf: (id) => {'Anxiety', if (id == '0') 'Grief or loss'},
      from: DateTime(2026, 11),
      to: DateTime(2026, 12),
    );
    expect(r.sessionsHeld, 6);
    expect(r.byIssue.keys.first, 'Anxiety');
    final issues = reportSections(r).firstWhere((s) => s.$1 == 'Common issues');
    expect(issues.$2, [('Anxiety', '6'), ('Grief or loss', 'Fewer than 5')]);
    final pdf = await reportPdf(r, 'November 2026 – December 1, 2026');
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    final book = xl.Excel.decodeBytes(reportXlsx(r, 'November 2026'));
    final text = book.tables.values.first.rows
        .expand((r) => r)
        .map((c) => '${c?.value}')
        .join('|');
    expect(text, contains('Sessions held|6'));
  });

  testWidgets('crisis card: blur, contact log and required resolution', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const CounselorApp());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'a@b.c');
    await tester.enterText(find.byType(TextField).at(1), 'demo');
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      MockAuthService.demoStaffSchoolId,
    );
    await tester.tap(find.text('Verify'));
    await tester.pumpAndSettle();

    final excerpt = find.textContaining("I don't see the point");
    Finder blurred() =>
        find.ancestor(of: excerpt, matching: find.byType(ImageFiltered));
    expect(blurred(), findsOneWidget);
    await tester.tap(excerpt, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(blurred(), findsNothing);
    await tester.pump(const Duration(seconds: 31));
    expect(blurred(), findsOneWidget);

    // Mr. Lim's alert can't be resolved by this counselor.
    expect(find.text('Claimed by Mr. Paolo Lim'), findsOneWidget);
    expect(find.text('Resolve'), findsOneWidget);

    await tester.tap(find.text("I'll handle this"));
    await tester.pumpAndSettle();
    expect(find.text('You are now handling this alert'), findsOneWidget);

    await tester.tap(find.text('Contacted'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Call'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save contact'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Last contact: Call'), findsOneWidget);

    await tester.tap(find.text('Resolve'));
    await tester.pumpAndSettle();
    ElevatedButton button() => tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Resolve alert'),
    );
    await tester.enterText(find.byType(TextField), 'ok');
    await tester.pump();
    expect(button().onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'Called, currently safe');
    await tester.pump();
    await tester.tap(find.text('Resolve alert'));
    await tester.pumpAndSettle();
    expect(find.text('Alert resolved'), findsOneWidget);
    expect(find.text('No open crisis alerts.'), findsNothing); // Mr. Lim's
  });

  testWidgets('a new alert pops up on any page and closes when claimed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final (store, auth) = (await tester.runAsync(_counselor))!;
    final service = DemoCounselorService(store, auth);
    var opened = false;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CounselorService>.value(value: service),
          ChangeNotifierProvider(
            create: (_) => OfficeService(store.tables, auth),
          ),
        ],
        child: MaterialApp(
          home: AlertWatcher(
            onOpen: () => opened = true,
            child: const Scaffold(body: Text('Calendar')),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 5));
    expect(find.textContaining('New crisis alert from'), findsNothing);

    store.addAlert('demo-s2', CrisisSource.keyword, 'secret words');
    await tester.pump();
    expect(find.text('New crisis alert from Juan Dela Cruz'), findsOneWidget);
    expect(find.textContaining('secret words'), findsNothing);
    await tester.tap(find.text('View'));
    await tester.pump();
    expect(opened, isTrue);

    store.addAlert('demo-s3', CrisisSource.keyword, 'x');
    await tester.pump();
    expect(find.textContaining('New crisis alert from'), findsOneWidget);
    await service.claimAlert(store.alerts.first.id);
    await tester.pump();
    expect(find.textContaining('New crisis alert from'), findsNothing);
  });

  test('a peer conversation can be raised to the Guidance Office', () async {
    final (store, auth, support) = await _student();
    final peer = support.directory.single;
    final id = await support.openPeerThread(peer);
    expect(await support.openPeerThread(peer), id);
    await PeerChatRepository(store.tables).send(threadId: id, body: 'hi');
    await support.peerEscalate(id, 'Worried');
    expect(store.alerts.first.source, CrisisSource.peer);
    expect(store.alerts.first.studentId, auth.currentUser!.id);
  });

  test('report counts and median response', () {
    final t = DateTime(2026, 11, 10, 9);
    CrisisAlert alert(String id, CrisisAlertStatus s) => CrisisAlert(
      id: id,
      studentId: 's',
      source: CrisisSource.keyword,
      status: s,
      createdAt: t,
    );
    AlertEvent event(String id, int min) => AlertEvent(
      alertId: id,
      status: 'acknowledged',
      createdAt: t.add(Duration(minutes: min)),
    );
    final r = OfficeReport.from(
      appointments: [
        Appointment(
          id: 'a',
          userId: 's',
          type: AppointmentType.personal,
          subject: 'x',
          preferredDate: t,
          createdAt: t,
          status: AppointmentStatus.confirmed,
          outcome: AppointmentOutcome.noShow,
        ),
      ],
      alerts: [
        alert('1', CrisisAlertStatus.resolved),
        alert('2', CrisisAlertStatus.resolved),
        alert('3', CrisisAlertStatus.newAlert),
      ],
      events: [event('1', 30), event('1', 10), event('2', 20)],
      from: DateTime(2026, 10),
      to: DateTime(2026, 12),
    );
    expect(r.medianResponse, const Duration(minutes: 15));
    expect(r.alertsUnanswered, 1);
    expect(r.byOutcome[AppointmentOutcome.noShow], 1);
    expect(r.byMonth[DateTime(2026, 10)], (0, 0));
    expect(r.byMonth[DateTime(2026, 11)], (1, 3));
  });

  test('alert refs are unique UUIDs', () {
    final uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    final refs = {for (var i = 0; i < 200; i++) newAlertRef()};
    expect(refs.length, 200);
    expect(refs.every(uuid.hasMatch), isTrue);
  });

  for (final size in const [Size(1400, 900), Size(1300, 520), Size(700, 900)]) {
    testWidgets(
      'every counselor page opens at ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(const CounselorApp());
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(0), 'a@b.c');
        await tester.enterText(find.byType(TextField).at(1), 'demo');
        await tester.ensureVisible(find.text('Sign In'));
        await tester.tap(find.text('Sign In'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField),
          MockAuthService.demoStaffSchoolId,
        );
        await tester.ensureVisible(find.text('Verify'));
        await tester.tap(find.text('Verify'));
        await tester.pumpAndSettle();

        tester.view.physicalSize = size;
        await tester.pumpAndSettle();

        Future<void> nav(String label) async {
          final item = size.width >= 900
              ? find.text(label).first
              : find.byTooltip(label);
          await tester.ensureVisible(item);
          await tester.pumpAndSettle();
          await tester.tap(item);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: label);
        }

        // Talk to a human: accept opens the chat with quick replies.
        await tester.ensureVisible(find.textContaining('Talk to a human ('));
        await tester.tap(find.textContaining('Talk to a human ('));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Accept & chat'),
          100,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('Accept & chat'));
        await tester.pumpAndSettle();
        expect(find.byType(ActionChip), findsWidgets);

        await nav('Calendar');
        final now = DateTime.now();
        String month(DateTime d) => DateFormat('MMMM y').format(d);
        expect(find.text(month(now)), findsOneWidget);
        // The whole month is there, down to its last day.
        final last = DateTime(now.year, now.month + 1, 0);
        expect(find.text('${last.day}'), findsWidgets);
        await tester.tap(find.byTooltip('Next month'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.text(month(DateTime(now.year, now.month + 1))),
          findsOneWidget,
        );
        for (var i = 0; i < 12; i++) {
          await tester.tap(find.byTooltip('Previous month'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        await tester.tap(find.text('Today'));
        await tester.pumpAndSettle();
        expect(
          find.text(DateFormat('EEEE, MMMM d').format(now)),
          findsOneWidget,
        );
        // Today's pending crisis request can be handled from here.
        expect(find.text('I need to talk to someone soon'), findsOneWidget);
        await nav('Reports');
        expect(find.text('Median time to first response'), findsOneWidget);
        expect(find.byType(MonthlyChart), findsOneWidget);
        for (final period in ['This month', '12 months']) {
          await tester.ensureVisible(find.text(period));
          await tester.tap(find.text(period));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: period);
        }
        await tester.tap(find.text('Show as table'));
        await tester.pumpAndSettle();
        expect(find.byType(MonthlyChart), findsNothing);
        expect(find.text('By month'), findsOneWidget);
        await nav('Settings');
        expect(find.text('Out-of-office reply'), findsOneWidget);
        await nav('Chats');
        await nav('Students');
        await tester.ensureVisible(find.text('Juan Dela Cruz'));
        await tester.tap(find.text('Juan Dela Cruz'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.textContaining('First session. Reports'), findsOneWidget);

        // Write a note.
        await tester.ensureVisible(find.text('Add note'));
        await tester.tap(find.text('Add note'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Second session note');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save note'));
        await tester.pumpAndSettle();
        expect(find.text('Second session note'), findsOneWidget);

        for (final tab in ['Appointments (', 'Crisis alerts (', 'Referrals']) {
          await tester.ensureVisible(find.textContaining(tab).first);
          await tester.tap(find.textContaining(tab).first);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: tab);
        }
        await tester.ensureVisible(find.text('Access log'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Access log'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Opened student record'), findsOneWidget);
      },
    );
  }

  testWidgets('a cancelled session moves to the Cancelled list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const CounselorApp());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'a@b.c');
    await tester.enterText(find.byType(TextField).at(1), 'demo');
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      MockAuthService.demoStaffSchoolId,
    );
    await tester.tap(find.text('Verify'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Appointments ('));
    await tester.pumpAndSettle();
    // The last one is two days ahead, so it's always still upcoming.
    await tester.tap(find.text('Accept').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accept session'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Accepted ('));
    await tester.pumpAndSettle();
    // A past session asks how it went.
    expect(find.text('How did it go?'), findsOneWidget);
    await tester.tap(find.text('Completed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel session').first);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Cancel session'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cancelled (1)'), findsOneWidget);
    await tester.tap(find.text('Cancelled (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Rejected'), findsNothing);
  });
}
