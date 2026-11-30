import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chatconnect/main_counselor.dart';
import 'package:chatconnect/models/appointment.dart';
import 'package:chatconnect/models/crisis_alert.dart';
import 'package:chatconnect/models/office.dart';
import 'package:chatconnect/models/user_profile.dart';
import 'package:chatconnect/services/crisis_alert_reporter.dart';
import 'package:chatconnect/services/demo/demo_store.dart';
import 'package:chatconnect/services/mock_auth_service.dart';
import 'package:chatconnect/services/office_report.dart';
import 'package:chatconnect/services/office_service.dart';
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
        expect(find.text('This week'), findsOneWidget);
        await nav('Reports');
        expect(find.text('Median time to first response'), findsOneWidget);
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
    await tester.tap(find.text('Confirm').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm & create Meet'));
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
