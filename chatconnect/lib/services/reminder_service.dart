import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Color, TimeOfDay;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// One of Kai's daily messages. [link] is where a tap takes the student
/// (handled by the same router code as the home screen widget).
class _KaiMessage {
  const _KaiMessage(this.title, this.body, this.link);

  final String title;
  final String body;
  final String link;
}

/// Kai's daily check-in reminder: one gentle local notification a day at
/// the student's chosen time, with the mascot, a rotating message, and
/// "Check in" / "Breathe with me" buttons. Nothing is sent to a server.
///
/// Notifications are scheduled [_daysAhead] days ahead and refreshed every
/// time the app opens, so the messages rotate and today's is skipped once
/// the student has already checked in.
class ReminderService {
  ReminderService._();

  static final _plugin = FlutterLocalNotificationsPlugin();
  static final _taps = StreamController<String>.broadcast();

  static const _daysAhead = 30;
  static const _idBase = 7100;
  static const _testId = 7099;

  static const _enabledKey = 'reminders_enabled';
  static const _hourKey = 'reminders_hour';
  static const _minuteKey = 'reminders_minute';
  static const _askedKey = 'reminders_permission_asked';

  static const defaultTime = TimeOfDay(hour: 9, minute: 0);

  /// Android fixes a channel's importance when it's first created, so the
  /// id changes whenever importance does; older channels are deleted.
  static const _channelId = 'kai_daily_checkin_v2';
  static const _oldChannelIds = ['kai_daily_checkin'];

  static const _messages = [
    _KaiMessage(
      'How are you today? 💜',
      "It's Kai! Tap to check in. It only takes a minute.",
      'chatconnect://checkin',
    ),
    _KaiMessage(
      'Feeling a lot right now?',
      "If you're feeling something heavy, let's do a breathing exercise "
          'together.',
      'chatconnect://breathe',
    ),
    _KaiMessage(
      "Hi, it's Kai! 👋",
      "How's your heart today? I'm here if you want to talk.",
      'chatconnect://kai',
    ),
    _KaiMessage(
      'Quick check-in 🌿',
      'Pause for a moment. How are you feeling right now?',
      'chatconnect://checkin',
    ),
    _KaiMessage(
      'Take a breath with me 🫧',
      'One slow minute of breathing can make the day feel lighter.',
      'chatconnect://breathe',
    ),
    _KaiMessage(
      'You matter 💛',
      'Small steps still count. How did today go?',
      'chatconnect://checkin',
    ),
    _KaiMessage(
      'Thinking of you',
      "Whatever today brings, you don't have to face it alone. Want to chat?",
      'chatconnect://kai',
    ),
  ];

  static bool get _supported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Links from tapped reminders while the app is running.
  static Stream<String> get taps => _taps.stream;

  /// The link of the reminder that launched the app, if any. Read once.
  static String? takeLaunchLink() {
    final link = _launchLink;
    _launchLink = null;
    return link;
  }

  static String? _launchLink;
  static String? _lastScheduleKey;

  static String _linkFor(NotificationResponse r) => switch (r.actionId) {
    'breathe' => 'chatconnect://breathe',
    'checkin' => 'chatconnect://checkin',
    _ => r.payload ?? 'chatconnect://home',
  };

  /// Call once at startup, before [runApp].
  static Future<void> initialize() async {
    if (!_supported) return;
    tzdata.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Manila'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_kai'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) => _taps.add(_linkFor(r)),
    );
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    for (final id in _oldChannelIds) {
      await android?.deleteNotificationChannel(channelId: id);
    }
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final response = launch?.notificationResponse;
    if (launch?.didNotificationLaunchApp == true && response != null) {
      _launchLink = _linkFor(response);
    }
  }

  // ---------------------------------------------------------------- settings

  static Future<bool> isEnabled() async =>
      (await SharedPreferences.getInstance()).getBool(_enabledKey) ?? true;

  static Future<TimeOfDay> time() async {
    final prefs = await SharedPreferences.getInstance();
    return TimeOfDay(
      hour: prefs.getInt(_hourKey) ?? defaultTime.hour,
      minute: prefs.getInt(_minuteKey) ?? defaultTime.minute,
    );
  }

  /// Turns reminders on or off. Turning on asks for notification permission
  /// if needed; returns false (and stays off) if it's refused.
  static Future<bool> setEnabled(
    bool on, {
    required bool checkedInToday,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (on && !await _requestPermission()) {
      await prefs.setBool(_enabledKey, false);
      await _cancelScheduled();
      return false;
    }
    await prefs.setBool(_enabledKey, on);
    _lastScheduleKey = null;
    await reschedule(checkedInToday: checkedInToday);
    return on;
  }

  static Future<void> setTime(
    TimeOfDay time, {
    required bool checkedInToday,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_hourKey, time.hour);
    await prefs.setInt(_minuteKey, time.minute);
    _lastScheduleKey = null;
    await reschedule(checkedInToday: checkedInToday);
  }

  /// Asks for notification permission the first time a student signs in,
  /// then schedules reminders if it was granted.
  static Future<void> onSignedIn({required bool checkedInToday}) async {
    if (!_supported) return;
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_askedKey) ?? false)) {
      await prefs.setBool(_askedKey, true);
      if (await isEnabled() && !await _requestPermission()) {
        await prefs.setBool(_enabledKey, false);
      }
    }
    await reschedule(checkedInToday: checkedInToday);
  }

  static Future<void> onSignedOut() async {
    _lastScheduleKey = null;
    await _cancelScheduled();
  }

  static Future<bool> _requestPermission() async {
    if (Platform.isAndroid) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.requestNotificationsPermission() ??
          false;
    }
    return await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, sound: true) ??
        false;
  }

  // -------------------------------------------------------------- scheduling

  static NotificationDetails _details() => const NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      'Daily check-in from Kai',
      channelDescription: 'A gentle daily message from Kai, the mascot.',
      // High importance so it pops up as a banner over other apps, not just
      // in the notification shade. Android fixes a channel's importance the
      // first time it's created, so change the channel id if this changes.
      importance: Importance.high,
      priority: Priority.high,
      icon: 'ic_stat_kai',
      largeIcon: DrawableResourceAndroidBitmap('notif_mascot'),
      color: Color(0xFF7C5DAD),
      styleInformation: BigTextStyleInformation(''),
      category: AndroidNotificationCategory.reminder,
      actions: [
        AndroidNotificationAction(
          'checkin',
          'Check in',
          showsUserInterface: true,
        ),
        AndroidNotificationAction(
          'breathe',
          '🫧 Breathe with me',
          showsUserInterface: true,
        ),
      ],
    ),
    iOS: DarwinNotificationDetails(),
  );

  static Future<void> _cancelScheduled() async {
    if (!_supported) return;
    for (var d = 0; d < _daysAhead; d++) {
      await _plugin.cancel(id: _idBase + d);
    }
  }

  /// Schedules the next [_daysAhead] days of reminders (skipping today if
  /// the student already checked in). Cheap to call often: it only
  /// reschedules when the day, time, setting or check-in state changed.
  static Future<void> reschedule({required bool checkedInToday}) async {
    if (!_supported) return;
    final enabled = await isEnabled();
    final at = await time();
    final now = tz.TZDateTime.now(tz.local);
    final key =
        '$enabled|${at.hour}:${at.minute}|${now.year}-${now.month}-'
        '${now.day}|$checkedInToday';
    if (key == _lastScheduleKey) return;
    _lastScheduleKey = key;

    await _cancelScheduled();
    if (!enabled) return;

    // Rotate by calendar day so each day gets a different message.
    final epochDay = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime.utc(2026)).inDays;
    for (var d = 0; d < _daysAhead; d++) {
      final when = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day + d,
        at.hour,
        at.minute,
      );
      if (!when.isAfter(now)) continue;
      if (d == 0 && checkedInToday) continue;
      final m = _messages[(epochDay + d) % _messages.length];
      await _plugin.zonedSchedule(
        id: _idBase + d,
        scheduledDate: when,
        notificationDetails: _details(),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: m.title,
        body: m.body,
        payload: m.link,
      );
    }
  }

  /// Shows today's message right now, so the student can preview it.
  static Future<void> sendPreview() async {
    if (!_supported) return;
    if (!await _requestPermission()) return;
    final now = DateTime.now();
    final day = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime.utc(2026)).inDays;
    final m = _messages[day % _messages.length];
    await _plugin.show(
      id: _testId,
      title: m.title,
      body: m.body,
      notificationDetails: _details(),
      payload: m.link,
    );
  }
}
