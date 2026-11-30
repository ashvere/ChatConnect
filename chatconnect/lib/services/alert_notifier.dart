import 'alert_notifier_stub.dart'
    if (dart.library.js_interop) 'alert_notifier_web.dart'
    as platform;

/// Sound and browser notifications for the Guidance Office web app. Both do
/// nothing outside the browser.
///
/// Notification text never carries a student's name or message: it can show
/// on a locked or shared screen.
class AlertNotifier {
  AlertNotifier._();

  static bool get supported => platform.supported;

  /// 'granted', 'denied' or 'default' (not asked yet).
  static String get permission => platform.permission;

  static Future<void> requestPermission() => platform.requestPermission();

  static void chime() => platform.chime();

  static void notify(String title, String body) => platform.notify(title, body);
}
