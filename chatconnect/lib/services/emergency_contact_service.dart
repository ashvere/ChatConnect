import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/crisis_contacts.dart';
import 'auth_service.dart';

/// A person the student trusts (Profile → Emergency Contact), shown with
/// the crisis contacts on the SOS screens so they can call them in one tap.
/// Kept on this phone only, separately for each account; it is not sent to
/// the Guidance Office.
class EmergencyContactService extends ChangeNotifier {
  EmergencyContactService(this._auth) {
    _auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  final AuthService _auth;
  String? _userId;
  String? _name;
  String? _phone;

  String? get name => _name;
  String? get phone => _phone;

  /// The contact as a call button, or null if none is saved.
  CrisisContact? get contact => _phone == null
      ? null
      : CrisisContact(label: '${_name ?? 'My contact'} (yours)', phone: _phone);

  String _key(String field) => 'emergency_${field}_$_userId';

  Future<void> _onAuthChanged() async {
    final id = _auth.currentUser?.id;
    if (id == _userId) return;
    _userId = id;
    _name = null;
    _phone = null;
    notifyListeners();
    if (id == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_userId != id) return;
      _name = prefs.getString(_key('name'));
      _phone = prefs.getString(_key('phone'));
      notifyListeners();
    } catch (e) {
      debugPrint('Emergency contact not loaded: ${e.runtimeType}');
    }
  }

  /// Saves the contact; an empty [phone] removes it.
  Future<void> save({required String name, required String phone}) async {
    final n = name.trim();
    final p = phone.trim();
    _name = p.isEmpty || n.isEmpty ? null : n;
    _phone = p.isEmpty ? null : p;
    notifyListeners();
    if (_userId == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final (field, value) in [('name', _name), ('phone', _phone)]) {
        value == null
            ? await prefs.remove(_key(field))
            : await prefs.setString(_key(field), value);
      }
    } catch (e) {
      debugPrint('Emergency contact not saved: ${e.runtimeType}');
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }
}
