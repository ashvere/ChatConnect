import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../models/appointment.dart';
import '../../services/auth_service.dart';
import '../../services/counselor_service.dart';
import '../../services/meet_scheduler.dart';
import '../../services/office_service.dart';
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

/// Creates the Google Meet (on the counselor's Google Calendar, student
/// invited by email), then marks the appointment confirmed with the link.
/// If the Meet can't be created, the appointment stays pending.
Future<void> confirmAppointment(BuildContext context, Appointment a) async {
  if (!await _checkTime(context, a.preferredDate, exceptId: a.id)) return;
  if (!context.mounted) return;
  final note = await askNote(
    context,
    title: 'Confirm appointment',
    confirmLabel: 'Confirm & create Meet',
    hint: 'Message to the student (optional)',
  );
  if (note == null || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  final service = context.read<CounselorService>();
  final scheduler = context.read<MeetScheduler>();
  final student = service.student(a.userId);

  final MeetBooking booking;
  try {
    booking = await scheduler.createMeeting(
      title: 'ChatConnect counseling: ${a.subject}',
      description: [
        '${a.type.label} appointment with the WVSU Guidance Office.',
        if (a.description != null && a.description!.isNotEmpty)
          'Student\'s note: ${a.description}',
        if (note.trim().isNotEmpty) 'Counselor\'s note: ${note.trim()}',
      ].join('\n\n'),
      start: a.preferredDate,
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

  try {
    await service.decideAppointment(
      a.id,
      AppointmentStatus.confirmed,
      note: note,
      meetLink: booking.meetLink,
      calendarEventLink: booking.calendarEventLink,
      calendarEventId: booking.eventId,
    );
  } catch (e) {
    // Don't leave an event (and the student's invitation) behind.
    final eventId = booking.eventId;
    var removed = eventId == null;
    if (eventId != null) {
      try {
        await scheduler.cancelMeeting(eventId);
        removed = true;
      } catch (e) {
        debugPrint('Could not remove the unused event: $e');
      }
    }
    _say(
      messenger,
      '${_isOverlap(e) ? 'You already have a session at that time, so this '
                'one was not confirmed.' : "The appointment couldn't be saved. "
                'Try confirming again.'}'
      '${removed ? '' : ' Please delete the event from your Google Calendar.'}',
    );
    return;
  }
  _say(
    messenger,
    scheduler.isDemo
        ? 'Confirmed with a demo Meet link.'
        : 'Confirmed. Google Meet created and the student was invited by '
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
  _say(messenger, 'Moved to ${_when.format(start)}.');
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
    _say(messenger, 'Session cancelled.');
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
    _say(messenger, 'Session cancelled. Google emailed the student.');
  } catch (e) {
    debugPrint('Deleting the calendar event failed: $e');
    _say(
      messenger,
      "Session cancelled, but the Google Calendar event couldn't be removed. "
      'Please delete it there.',
    );
  }
}
