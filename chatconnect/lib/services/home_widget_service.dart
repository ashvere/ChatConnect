import 'package:flutter/foundation.dart';
import 'dart:io';

import 'package:home_widget/home_widget.dart';

import '../constants/mental_health_quotes.dart';

/// Pushes data to the Android/iOS Home Screen Widget and resolves the deep
/// links it can launch the app with. The widget itself is native code
/// (`android/.../ChatConnectWidgetProvider.kt` on Android, a WidgetKit
/// extension on iOS) — this class is only the Flutter-side half of the
/// handshake `home_widget` provides.
class HomeWidgetService {
  HomeWidgetService._();

  /// Must match the Kotlin class name in
  /// `android/.../ChatConnectWidgetProvider.kt`.
  static const _androidProviderName = 'ChatConnectWidgetProvider';

  /// Must match the `kind` string the iOS Widget declares in its
  /// `WidgetConfiguration` (see the iOS setup notes).
  static const _iOSWidgetName = 'ChatConnectWidget';

  /// Must match the App Group ID shared between the Runner app target and
  /// the Widget Extension target in Xcode — only meaningful on iOS.
  static const _iOSAppGroupId = 'group.ph.edu.wvsu.chatconnect';

  static const _quoteTextKey = 'quote_text';
  static const _quoteAuthorKey = 'quote_author';
  static const _moodLabelKey = 'mood_label';
  static const _moodDateKey = 'mood_date';
  static const _firstNameKey = 'first_name';
  static const _streakKey = 'streak_days';

  static String? _lastProfileSync;

  /// Call once at app startup, before any other [HomeWidgetService] method —
  /// iOS needs the App Group ID to read/write the storage it shares with the
  /// Widget Extension. No-op on Android.
  static Future<void> initialize() async {
    if (kIsWeb) return; // No home screen widgets on the web.
    if (Platform.isIOS) {
      await HomeWidget.setAppGroupId(_iOSAppGroupId);
    }
  }

  /// Writes today's quote to widget storage and asks the OS to redraw the
  /// widget. Call this whenever the in-app quote could have changed —
  /// currently just once, from [AppRouterProvider]'s `initState`, since
  /// there's no background refresh wired up yet (see README note on daily
  /// refresh).
  static Future<void> pushQuoteOfTheDay() async {
    if (kIsWeb) return;
    final quote = MentalHealthQuotes.quoteOfTheDay();
    await HomeWidget.saveWidgetData<String>(_quoteTextKey, quote.text);
    await HomeWidget.saveWidgetData<String>(
      _quoteAuthorKey,
      '— ${quote.author}',
    );
    await HomeWidget.updateWidget(
      androidName: _androidProviderName,
      iOSName: _iOSWidgetName,
    );
  }

  /// Writes the most recently logged mood label (e.g. "Happy", "Anxious")
  /// so the native widget can tint its background to match — see the
  /// `moodLabel` switch in `ChatConnectWidgetProvider.kt`. Call this
  /// whenever [MoodService.logMood] records a new entry.
  static Future<void> pushLatestMood(String label) async {
    if (kIsWeb) return;
    await HomeWidget.saveWidgetData<String>(_moodLabelKey, label);
    // The widget only highlights the mood if it was logged today.
    await HomeWidget.saveWidgetData<String>(_moodDateKey, _today());
    await HomeWidget.updateWidget(
      androidName: _androidProviderName,
      iOSName: _iOSWidgetName,
    );
  }

  /// Whether the app can ask the launcher to add the widget itself
  /// (Android 8+, and only on launchers that support pinning). Otherwise the
  /// student adds it by hand from the home screen's widget picker.
  static Future<bool> canRequestPin() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      return await HomeWidget.isRequestPinWidgetSupported() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Asks the launcher to add the widget. The launcher shows its own
  /// confirmation; nothing is added unless the student accepts it.
  static Future<void> requestPin() =>
      HomeWidget.requestPinWidget(androidName: _androidProviderName);

  /// Whether at least one ChatConnect widget is on the home screen.
  /// Android only; returns false where it can't be checked.
  static Future<bool> isOnHomeScreen() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      final widgets = await HomeWidget.getInstalledWidgets();
      return widgets.any(
        (w) => w.androidClassName?.endsWith(_androidProviderName) ?? false,
      );
    } catch (_) {
      return false;
    }
  }

  /// Writes the greeting name and check-in streak. Pass a null
  /// [firstName] on sign-out so the widget stops greeting the last user and
  /// forgets their mood. Skips the write when nothing changed.
  static Future<void> syncProfile({
    required String? firstName,
    required int streakDays,
  }) async {
    if (kIsWeb) return;
    final key = '$firstName|$streakDays';
    if (key == _lastProfileSync) return;
    _lastProfileSync = key;
    await HomeWidget.saveWidgetData<String>(_firstNameKey, firstName);
    await HomeWidget.saveWidgetData<String>(
      _streakKey,
      firstName == null ? null : '$streakDays',
    );
    if (firstName == null) {
      await HomeWidget.saveWidgetData<String>(_moodLabelKey, null);
      await HomeWidget.saveWidgetData<String>(_moodDateKey, null);
    }
    await HomeWidget.updateWidget(
      androidName: _androidProviderName,
      iOSName: _iOSWidgetName,
    );
  }

  static String _today() {
    final d = DateTime.now();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  /// What a tap on the widget asked for — see the `chatconnect://` links in
  /// `ChatConnectWidgetProvider.kt`. Null for anything unrecognized.
  static WidgetLink? parseLink(Uri? uri) {
    if (uri == null || uri.scheme != 'chatconnect') return null;
    switch (uri.host) {
      case 'sos':
        return const WidgetLink(WidgetLinkKind.sos);
      case 'kai':
        return const WidgetLink(WidgetLinkKind.kai);
      case 'breathe':
        return const WidgetLink(WidgetLinkKind.breathe);
      case 'home':
        return const WidgetLink(WidgetLinkKind.home);
      case 'checkin':
        return const WidgetLink(WidgetLinkKind.checkin);
      case 'mood':
        final label = uri.pathSegments.isEmpty ? null : uri.pathSegments.first;
        const valid = {'Happy', 'Okay', 'Sad', 'Angry', 'Anxious'};
        return valid.contains(label)
            ? WidgetLink(WidgetLinkKind.mood, moodLabel: label)
            : null;
    }
    return null;
  }
}

enum WidgetLinkKind { home, mood, kai, breathe, sos, checkin }

class WidgetLink {
  const WidgetLink(this.kind, {this.moodLabel});

  final WidgetLinkKind kind;

  /// Set for [WidgetLinkKind.mood]: one of Happy/Okay/Sad/Angry/Anxious.
  final String? moodLabel;
}
