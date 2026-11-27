import 'package:flutter/foundation.dart';

import '../models/user_profile.dart';

abstract class AuthService extends ChangeNotifier {
  UserProfile? get currentUser;
  bool get isSignedIn => currentUser != null;

  Future<void> signIn({required String identifier, required String password});

  /// Creates a student account. Returns true when the student is signed in
  /// right away, false when they must confirm their email before logging in.
  /// [acceptedTermsVersion] is the Terms of Care version the student agreed
  /// to on the Terms screen; it's saved on their profile.
  Future<bool> signUp({
    required String fullName,
    required String studentId,
    required String email,
    required String password,
    Gender? gender,
    DateTime? birthday,
    String? acceptedTermsVersion,
  });

  /// Records that the signed-in user agreed to Terms of Care [version].
  /// Throws with a readable message if it couldn't be saved.
  Future<void> acceptTerms(String version);

  /// Sends the sign-up confirmation email to [email] again. Throws with a
  /// readable message when it can't be sent (e.g. asked again too soon).
  Future<void> resendConfirmation(String email);

  Future<void> signOut();

  /// Turns the Kai companion on or off for the signed-in user.
  void toggleKaiCompanion(bool active);

  /// Saves the editable parts of the signed-in user's profile. School ID,
  /// email and role can't be changed here. Throws with a readable message
  /// if it couldn't be saved.
  Future<void> updateProfile({
    required String fullName,
    String? course,
    Gender? gender,
    DateTime? birthday,
  });

  /// A counselor who passed email + password but hasn't entered their staff
  /// school ID yet (second sign-in step). [currentUser] stays null until then.
  /// Always null in the student app.
  UserProfile? get pendingStaffIdUser => null;
  bool get awaitingStaffId => pendingStaffIdUser != null;

  /// Second sign-in step for counselors. Throws with a readable message
  /// when the staff ID is wrong or entry is locked.
  Future<void> verifyStaffId(String staffId) async => throw UnsupportedError(
    'Staff ID check is only used in the counselor app.',
  );
}

/// Thrown by [AuthService.signIn] when the account's email isn't confirmed
/// yet, so the login screen can offer to resend the confirmation email.
class EmailNotConfirmedException implements Exception {
  const EmailNotConfirmedException(this.email);

  final String email;

  @override
  String toString() => 'Please confirm your email first, then log in.';
}

/// Shown when someone signs in to the app meant for the other role.
String wrongAppMessage(UserRole appRole) => appRole == UserRole.counselor
    ? 'This app is for Guidance Office staff only. Students, please use the '
          'ChatConnect mobile app.'
    : 'Counselor accounts sign in through the ChatConnect Guidance Office '
          'web app.';
