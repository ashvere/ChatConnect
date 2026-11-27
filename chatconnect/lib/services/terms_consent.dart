import 'package:flutter/foundation.dart';

import '../constants/terms_of_care.dart';

/// Remembers that a signed-out student agreed to the Terms of Care on this
/// visit, so the Create Account screen can open. The agreement itself is
/// saved to the student's profile when the account is created (see
/// [AuthService.signUp]'s `acceptedTermsVersion`).
///
/// Kept in memory only: closing the app before signing up means reading
/// and agreeing again.
class TermsConsent extends ChangeNotifier {
  String? _acceptedVersion;

  /// The version agreed to before sign-up, or null.
  String? get acceptedVersion => _acceptedVersion;

  bool get hasAcceptedCurrent => _acceptedVersion == TermsOfCare.version;

  void accept() {
    _acceptedVersion = TermsOfCare.version;
    notifyListeners();
  }

  void clear() {
    if (_acceptedVersion == null) return;
    _acceptedVersion = null;
    notifyListeners();
  }
}
