import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../models/appointment.dart';
import '../../services/auth_service.dart';
import '../../services/counselor_service.dart';
import '../../services/meet_scheduler.dart';
import '../../services/office_service.dart';
import 'accept_dialog.dart';
import 'counselor_widgets.dart';

// Confirm, reschedule and cancel: each keeps the appointment and the
// counselor's Google Calendar event in step.

final _when = DateFormat('EEE, MMM d · h:mm a');

bool _isOverlap(Object e) =>
    e is PostgrestException &&
    (e.code == '23P01' || e.message.contains('SESSION_OVERLAP'));

void _say(ScaffoldMessengerState messenger, String text) =>
    messenger.showSnackBar(SnackBar(content: Text(text)));

/// True if [start] is free for the signed-in counselor. Explains a clash,
/// and asks before going outside their own hours.
Future<bool> _checkTime(
  BuildContext context,
  DateTime start, {
  String? exceptId,
}) async {
  final service = context.read<CounselorService>();
  final me = context.read<AuthService>().currentUser?.id;
  final clash = me == null
      ? null
      : service.conflict(me, start, exceptId: exceptId);
  if (clash != null) {
    _say(
      ScaffoldMessenger.of(context),
      'You already have a session with ${service.studentName(clash.userId)} '
      'at ${_when.format(clash.preferredDate)}.',
    );
    return false;
  }
  final warning = context.read<OfficeService>().availabilityWarning(start);
  if (warning == null) return true;
  return confirmDialog(
    context,
    title: 'Use this time anyway?',
    text: '$warning\n\n${_when.format(start)}',
    confirmLabel: 'Use this time',
  );
}

/// Accepts a request. For a video call, creates the Google Meet first (on
/// the counselor's Google Calendar, student invited by email); if that
/// fails the request stays pending. [newTime] asks for another time first.
Future<void> confirmAppointment(
  BuildContext context,
  Appointment a, {
  bool newTime = false,
}) async {
  var start = a.preferredDate;
  if (newTime) {
    final picked = await pickDateTime(context, initial: start);
    if (picked == null || !context.mounted) return;
    start = picked;
  }
  final choice = await askAccept(context, a, start);
  if (choice == null || !context.mounted) return;
  start = choice.start;
  final moved = start != a.preferredDate;
  if (moved && start.isBefore(DateTime.now())) {
    _say(ScaffoldMessenger.of(context), 'Choose a time later than now.');
    return;
  }
  if (!await _checkTime(context, start, exceptId: a.id)) return;
  if (!context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  final service = context.read<CounselorService>();
  final scheduler = context.read<MeetScheduler>();
  final student = service.student(a.userId);
  final video = choice.mode == SessionMode.video;

  MeetBooking? booking;
  if (video) {
    try {
      booking = await scheduler.createMeeting(
        title: 'ChatConnect counseling: ${a.subject}',
        description: [
          '${a.type.label} appointment with the WVSU Guidance Office.',
          if (a.description != null && a.description!.isNotEmpty)
            'Student\'s note: ${a.description}',
          if (choice.note.isNotEmpty) 'Counselor\'s note: ${choice.note}',
        ].join('\n\n'),
        start: start,
        studentEmail: student?.email,
      );
    } catch (e) {
      debugPrint('Google Meet creation failed: $e');
      _say(
        messenger,
        "Couldn't create the Google Meet, so the appointment is still "
        'pending. Check the Google sign-in pop-up and try again.',
      );
      return;
    }
  }

  // The student app shows this message with the session.
  final note = [
    if (choice.mode == SessionMode.inPerson)
      'In-person session at the Guidance Office (no video link).',
    if (choice.mode == SessionMode.chat)
      'Chat session: message the Guidance Office in ChatConnect at this time '
          '(no video link).',
    if (moved) 'Moved to ${_when.format(start)}.',
    if (choice.note.isNotEmpty) choice.note,
  ].join(' ');

  try {
    await service.decideAppointment(
      a.id,
      AppointmentStatus.confirmed,
      note: note,
      meetLink: booking?.meetLink,
      calendarEventLink: booking?.calendarEventLink,
      calendarEventId: booking?.eventId,
      start: moved ? start : null,
      mode: choice.mode,
    );
  } catch (e) {
    // Don't leave an event (and the student's invitation) behind.
    final eventId = booking?.eventId;
    var removed = eventId == null;
    if (eventId != null) {
      try {
        await scheduler.cancelMeeting(eventId);
        removed = true;
      } catch (e) {
        debugPrint('Could not remove the unused event: $e');
      }
    }
    final reason = _isOverlap(e)
        ? 'You already have a session at that time, so this one was not '
              'accepted.'
        : "The appointment couldn't be saved. Try again.";
    _say(
      messenger,
      removed
          ? reason
          : '$reason Please delete the event from your Google Calendar.',
    );
    return;
  }
  showDone(
    messenger,
    !video
        ? 'Accepted: ${choice.mode.label}, ${_when.format(start)}'
        : scheduler.isDemo
        ? 'Accepted with a demo Meet link.'
        : 'Accepted. Google Meet created and the student was invited by '
              'email.',
  );
}

Future<void> rescheduleAppointment(BuildContext context, Appointment a) async {
  final start = await pickDateTime(context, initial: a.preferredDate);
  if (start == null || !context.mounted) return;
  if (start.isBefore(DateTime.now())) {
    _say(ScaffoldMessenger.of(context), 'Choose a time later than now.');
    return;
  }
  if (!await _checkTime(context, start, exceptId: a.id)) return;
  if (!context.mounted) return;
  final note = await askNote(
    context,
    title: 'Move to ${_when.format(start)}?',
    confirmLabel: 'Reschedule',
    hint: 'Message to the student (optional)',
  );
  if (note == null || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  final service = context.read<CounselorService>();
  final scheduler = context.read<MeetScheduler>();
  final eventId = scheduler.isDemo ? null : a.googleEventId;
  if (eventId != null) {
    try {
      await scheduler.moveMeeting(eventId: eventId, start: start);
    } catch (e) {
      debugPrint('Moving the calendar event failed: $e');
      _say(
        messenger,
        "Couldn't move the Google Calendar event, so nothing was changed. "
        'Check the Google sign-in pop-up and try again.',
      );
      return;
    }
  }
  try {
    await service.rescheduleAppointment(a.id, start, note: note);
  } catch (e) {
    var restored = eventId == null;
    if (eventId != null) {
      try {
        await scheduler.moveMeeting(eventId: eventId, start: a.preferredDate);
        restored = true;
      } catch (e) {
        debugPrint('Could not move the event back: $e');
      }
    }
    _say(
      messenger,
      '${_isOverlap(e) ? 'You already have a session at that time.' : "The new time couldn't be saved."}'
      '${restored ? ' Nothing was changed.' : ' Please move the Google Calendar event back to ${_when.format(a.preferredDate)}.'}',
    );
    return;
  }
  showDone(messenger, 'Moved to ${_when.format(start)}.');
}

Future<void> cancelAppointment(BuildContext context, Appointment a) async {
  final note = await askNote(
    context,
    title: 'Cancel this session?',
    confirmLabel: 'Cancel session',
    hint: 'Reason (shown to the student)',
  );
  if (note == null || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  final service = context.read<CounselorService>();
  final scheduler = context.read<MeetScheduler>();
  final me = context.read<AuthService>().currentUser?.id;
  try {
    await service.cancelAppointment(a.id, note: note);
  } catch (_) {
    _say(messenger, "Couldn't cancel the session. Try again.");
    return;
  }
  final eventId = scheduler.isDemo ? null : a.googleEventId;
  if (eventId == null) {
    showDone(messenger, 'Session cancelled.');
    return;
  }
  // The event is on the calendar of whoever confirmed it.
  if (a.handledBy != null && a.handledBy != me) {
    _say(
      messenger,
      'Session cancelled. Ask ${service.personName(a.handledBy)} to delete '
      'the event from their Google Calendar.',
    );
    return;
  }
  try {
    await scheduler.cancelMeeting(eventId);
    showDone(messenger, 'Session cancelled. Google emailed the student.');
  } catch (e) {
    debugPrint('Deleting the calendar event failed: $e');
    _say(
      messenger,
      "Session cancelled, but the Google Calendar event couldn't be removed. "
      'Please delete it there.',
    );
  }
}
