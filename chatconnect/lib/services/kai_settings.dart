import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';

/// The student's Kai switches from the Profile tab. Kept on this phone,
/// separately for each account.
///
/// There is no switch for crisis checks: they are part of the Terms of Care
/// and always on.
class KaiSettings extends ChangeNotifier {
  KaiSettings(this._auth) {
    _auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  final AuthService _auth;
  String? _loadedFor;
  bool _chatOn = true;
  bool _insightsOn = true;

  /// Whether the student can message Kai.
  bool get chatOn => _chatOn;

  /// Whether Kai's insight and suggestions show on the Insights tab.
  bool get insightsOn => _insightsOn;

  String _key(String name) => 'kai_${name}_$_loadedFor';

  Future<void> _onAuthChanged() async {
    final id = _auth.currentUser?.id;
    if (id == _loadedFor) return;
    _loadedFor = id;
    _chatOn = true;
    _insightsOn = true;
    notifyListeners();
    if (id == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_loadedFor != id) return;
      _chatOn = prefs.getBool(_key('chat')) ?? true;
      _insightsOn = prefs.getBool(_key('insights')) ?? true;
      notifyListeners();
    } catch (e) {
      debugPrint('Kai settings not loaded: $e');
    }
  }

  void setChatOn(bool on) {
    _chatOn = on;
    _save('chat', on);
  }

  void setInsightsOn(bool on) {
    _insightsOn = on;
    _save('insights', on);
  }

  Future<void> _save(String name, bool on) async {
    notifyListeners();
    if (_loadedFor == null) return;
    final key = _key(name);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, on);
    } catch (e) {
      debugPrint('Kai setting not saved: $e');
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }
}
