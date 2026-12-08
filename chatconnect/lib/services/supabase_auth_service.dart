import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/user_profile.dart';
import 'auth_service.dart';
import 'google_login.dart';

/// Real sign-in backed by Supabase Auth plus the `profiles` table (which
/// holds the student/counselor role — see supabase/migrations/).
///
/// Each app accepts one role only: the student app ([UserRole.student]) and
/// the Guidance Office web app ([UserRole.counselor]). Signing in with the
/// other kind of account is refused. With [allowPeers] (the web app), an
/// approved, active Peer Facilitator's student account is let in too, to a
/// peer-only view, without the staff ID step.
class SupabaseAuthService extends AuthService {
  SupabaseAuthService(
    this._client, {
    required this.appRole,
    this.allowPeers = false,
  }) {
    _sub = _client.auth.onAuthStateChange.listen(
      (state) => _syncSession(state.session),
    );
    // Restores a session saved from a previous launch.
    _syncSession(_client.auth.currentSession);
  }

  final SupabaseClient _client;
  final UserRole appRole;
  final bool allowPeers;
  late final StreamSubscription<AuthState> _sub;
  UserProfile? _currentUser;
  UserProfile? _pendingIdUser;

  @override
  UserProfile? get currentUser => _currentUser;

  @override
  UserProfile? get pendingStaffIdUser => _pendingIdUser;

  Future<void> _syncSession(Session? session) async {
    if (session == null) {
      if (_currentUser != null || _pendingIdUser != null) {
        _currentUser = null;
        _pendingIdUser = null;
        notifyListeners();
      }
      return;
    }
    if (_resetting) return;
    if (_currentUser?.id == session.user.id ||
        _pendingIdUser?.id == session.user.id) {
      return;
    }
    try {
      final profile = await _loadProfile(session.user.id);
      if (await _isPeerLogin(profile)) {
        // Like a counselor: ask for the school ID again only if this
        // session hasn't passed it yet.
        final verified = await _client.rpc('peer_school_id_verified') == true;
        _currentUser = verified ? profile : null;
        _pendingIdUser = verified ? null : profile;
      } else if (profile.role != appRole) {
        // A saved session for the wrong kind of account: drop it.
        await _client.auth.signOut();
        _currentUser = null;
      } else if (appRole == UserRole.counselor) {
        // A reload keeps the session; only ask for the staff ID again if this
        // session hasn't passed it yet.
        final verified = await _client.rpc('staff_id_verified') == true;
        _currentUser = verified ? profile : null;
        _pendingIdUser = verified ? null : profile;
      } else {
        _currentUser = profile;
      }
    } catch (_) {
      // Signed in but no readable profile row (e.g. the migration wasn't
      // run): treat as signed out rather than half-signed-in.
      _currentUser = null;
    }
    notifyListeners();
  }

  Future<UserProfile> _loadProfile(String userId) async {
    final row = await _client
        .from('profiles')
        .select()
        .eq('id', userId)
        .single();
    return UserProfile.fromRow(row);
  }

  /// A student account signing in to the web app as a Peer Facilitator.
  Future<bool> _isPeerLogin(UserProfile profile) async {
    if (!allowPeers || profile.role != UserRole.student) return false;
    try {
      return await _client.rpc(
            'is_active_peer',
            params: {'p_user': profile.id},
          ) ==
          true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> signIn({
    required String identifier,
    required String password,
    bool? asPeer,
  }) async {
    final email = identifier.trim();
    if (email.isEmpty || password.isEmpty) {
      throw Exception('Please enter your email and password.');
    }
    if (!email.contains('@')) {
      throw Exception('Please sign in with your WVSU email address.');
    }
    try {
      final res = await _client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      final user = res.user;
      if (user == null) throw Exception('Sign-in failed. Please try again.');
      final profile = await _loadProfile(user.id);
      final isPeer = await _isPeerLogin(profile);
      // The portal asked who is signing in; the account must match.
      if (asPeer == true && !isPeer) {
        await _client.auth.signOut();
        throw Exception(
          profile.role == UserRole.counselor
              ? 'This is a counselor account. Choose Guidance Counselor.'
              : 'This account is not an approved Peer Facilitator. Ask the '
                    'Guidance Office to approve you first.',
        );
      }
      if (asPeer == false && isPeer) {
        await _client.auth.signOut();
        throw Exception(
          'This is a Peer Facilitator account. Choose Peer Facilitator.',
        );
      }
      if (isPeer) {
        // Step 2: their school ID (see verifyStaffId).
        _currentUser = null;
        _pendingIdUser = profile;
      } else if (profile.role != appRole) {
        await _client.auth.signOut();
        throw Exception(wrongAppMessage(appRole));
      } else if (appRole == UserRole.counselor) {
        // Step 2: the staff school ID screen (see verifyStaffId).
        _currentUser = null;
        _pendingIdUser = profile;
      } else {
        _currentUser = profile;
      }
      notifyListeners();
    } on AuthException catch (e) {
      if (e.message.toLowerCase().contains('email not confirmed')) {
        throw EmailNotConfirmedException(email.toLowerCase());
      }
      throw Exception(_friendly(e));
    } on PostgrestException {
      await _client.auth.signOut();
      throw Exception(
        "Your account exists but has no profile yet. Ask the Guidance "
        'Office to finish setting it up.',
      );
    }
  }

  @override
  Future<bool> signUp({
    required String fullName,
    required String studentId,
    required String email,
    required String password,
    Gender? gender,
    DateTime? birthday,
    String? acceptedTermsVersion,
  }) async {
    final cleanId = studentId.trim().toUpperCase();
    try {
      final taken = await _client.rpc(
        'student_id_taken',
        params: {'p_student_id': cleanId},
      );
      if (taken == true) {
        throw Exception(
          'This school ID already has an account. Try logging in instead.',
        );
      }
    } on PostgrestException {
      // Check not available (migration not run yet): the unique index
      // still stops duplicates when the account is created.
    }
    try {
      final res = await _client.auth.signUp(
        email: email.trim().toLowerCase(),
        password: password,
        // Read by the handle_new_user trigger. Role is never taken from here.
        data: {
          'full_name': fullName.trim(),
          'student_id': cleanId,
          if (gender != null) 'gender': gender.dbValue,
          if (birthday != null)
            'birthday':
                '${birthday.year.toString().padLeft(4, '0')}-'
                '${birthday.month.toString().padLeft(2, '0')}-'
                '${birthday.day.toString().padLeft(2, '0')}',
          'terms_version': ?acceptedTermsVersion,
        },
      );
      // Email confirmation is on: the student logs in after confirming.
      if (res.session == null) return false;
      final profile = await _loadProfile(res.user!.id);
      if (profile.role != appRole) {
        await _client.auth.signOut();
        throw Exception(wrongAppMessage(appRole));
      }
      _currentUser = profile;
      notifyListeners();
      return true;
    } on AuthException catch (e) {
      throw Exception(_friendly(e));
    }
  }

  @override
  bool get googleLoginAvailable =>
      appRole == UserRole.student && GoogleLogin.available;

  @override
  Future<bool> signInWithGoogle() async {
    final token = await GoogleLogin.idToken();
    if (token == null) return false;
    try {
      final res = await _client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: token,
      );
      final user = res.user;
      if (user == null) throw Exception('Google login failed. Try again.');
      final profile = await _loadProfile(user.id);
      if (profile.role != appRole) {
        await signOut();
        throw Exception(wrongAppMessage(appRole));
      }
      _currentUser = profile;
      notifyListeners();
      return true;
    } on AuthException catch (e) {
      await GoogleLogin.signOut();
      throw Exception(
        e.message.toLowerCase().contains('provider')
            ? 'Google login is not turned on yet.'
            : _friendly(e),
      );
    } on PostgrestException {
      await signOut();
      throw Exception('Could not open your account. Please try again.');
    }
  }

  @override
  Future<void> completeProfile({
    required String fullName,
    required String studentId,
    required Gender gender,
    required DateTime birthday,
  }) async {
    final user = _currentUser;
    if (user == null) throw Exception('Please log in again.');
    try {
      // See supabase/migrations/20261203000000_google_login.sql.
      await _client.rpc(
        'complete_my_profile',
        params: {
          'p_full_name': fullName.trim(),
          'p_student_id': studentId.trim().toUpperCase(),
          'p_gender': gender.dbValue,
          'p_birthday':
              '${birthday.year.toString().padLeft(4, '0')}-'
              '${birthday.month.toString().padLeft(2, '0')}-'
              '${birthday.day.toString().padLeft(2, '0')}',
        },
      );
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202') {
        throw Exception(
          'This is not set up on the server yet. Ask the team to run the '
          'google_login migration.',
        );
      }
      if (e.message.contains('SCHOOL_ID_TAKEN')) {
        throw Exception(
          'This school ID already has an account. Log in with that account, '
          'or ask the Guidance Office for help.',
        );
      }
      // Already saved (e.g. the first reply was lost): just reload below.
      if (!e.message.contains('PROFILE_COMPLETE')) {
        throw Exception('Could not save your details. Please try again.');
      }
    } catch (_) {
      throw Exception('Could not connect. Please try again.');
    }
    try {
      _currentUser = await _loadProfile(user.id);
    } catch (_) {
      throw Exception('Could not connect. Please try again.');
    }
    notifyListeners();
  }

  @override
  Future<void> acceptTerms(String version) async {
    final user = _currentUser;
    if (user == null) throw Exception('Please log in again.');
    try {
      // See supabase/migrations/20261126020000_terms_acceptance.sql.
      await _client.rpc('accept_terms', params: {'p_version': version});
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202') {
        throw Exception(
          'Terms agreement is not set up on the server yet. Ask the team to '
          'run the terms_acceptance migration.',
        );
      }
      throw Exception('Could not save your agreement. Please try again.');
    }
    _currentUser = user.copyWith(termsVersion: version);
    notifyListeners();
  }

  @override
  Future<void> verifyStaffId(String staffId) async {
    final pending = _pendingIdUser;
    if (pending == null) throw Exception('Please sign in again.');
    if (!pending.isCounselor) return _verifyPeerSchoolId(pending, staffId);
    final String result;
    try {
      result =
          await _client.rpc(
                'verify_staff_id',
                params: {'p_staff_id': staffId.trim()},
              )
              as String;
    } on PostgrestException {
      throw Exception('Could not check your staff ID. Please try again.');
    }
    switch (result) {
      case 'ok':
        _currentUser = pending;
        _pendingIdUser = null;
        notifyListeners();
      case 'wrong':
        throw Exception('Staff school ID does not match. Please try again.');
      case 'locked':
        throw Exception(
          'Too many wrong tries. Verification is locked for 15 minutes.',
        );
      case 'no_id':
        throw Exception(
          'No staff school ID is on file for this account yet. Ask the '
          'system administrator to add it.',
        );
      default:
        throw Exception('Please sign in again.');
    }
  }

  /// Step 2 for a Peer Facilitator: the school ID on their profile.
  Future<void> _verifyPeerSchoolId(UserProfile pending, String schoolId) async {
    final String result;
    try {
      result =
          await _client.rpc(
                'verify_peer_school_id',
                params: {'p_school_id': schoolId.trim()},
              )
              as String;
    } on PostgrestException {
      throw Exception('Could not check your school ID. Please try again.');
    }
    switch (result) {
      case 'ok':
        _currentUser = pending;
        _pendingIdUser = null;
        notifyListeners();
      case 'wrong':
        throw Exception('School ID does not match. Please try again.');
      case 'locked':
        throw Exception(
          'Too many wrong tries. Verification is locked for 15 minutes.',
        );
      case 'no_id':
        throw Exception(
          'Your profile has no school ID yet. Add it in the ChatConnect '
          'app first, or ask the Guidance Office.',
        );
      default:
        throw Exception(
          'This account is no longer an approved Peer Facilitator.',
        );
    }
  }

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
    if (appRole == UserRole.student) await GoogleLogin.signOut();
    _currentUser = null;
    _pendingIdUser = null;
    notifyListeners();
  }

  /// Email whose reset code was accepted but whose password isn't set yet.
  String? _resetEmail;

  /// True while a reset is running: its temporary session is not a sign-in.
  bool _resetting = false;

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _client.auth.resetPasswordForEmail(email.trim().toLowerCase());
    } on AuthException catch (e) {
      throw Exception(_resetMessage(e));
    }
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final address = email.trim().toLowerCase();
    _resetting = true;
    try {
      // The code works once; if only the new password was refused, keep going
      // with the session it gave.
      if (_resetEmail != address) {
        await _client.auth.verifyOTP(
          type: OtpType.recovery,
          email: address,
          token: code.trim(),
        );
        _resetEmail = address;
      }
      await _client.auth.updateUser(UserAttributes(password: newPassword));
    } on AuthException catch (e) {
      if (_resetEmail == null) _resetting = false;
      throw Exception(_resetMessage(e));
    } catch (_) {
      if (_resetEmail == null) _resetting = false;
      throw Exception('Could not connect. Please try again.');
    }
    await _endReset(everywhere: true);
  }

  @override
  Future<void> cancelPasswordReset() async {
    if (_resetEmail != null) await _endReset(everywhere: false);
  }

  Future<void> _endReset({required bool everywhere}) async {
    _resetEmail = null;
    try {
      await _client.auth.signOut(
        scope: everywhere ? SignOutScope.global : SignOutScope.local,
      );
    } catch (_) {
      // The local session is gone either way.
    } finally {
      _resetting = false;
    }
  }

  /// Problems that come back as raw JSON or network errors.
  String? _serverMessage(AuthException e) {
    final msg = e.message.toLowerCase();
    if (msg.contains('error sending')) {
      // The SMTP sender in Supabase refused or failed. Debug builds show the
      // server's own words so the SMTP setting at fault can be found.
      debugPrint('Supabase email error (${e.statusCode}): ${e.message}');
      return kDebugMode
          ? 'Email failed: ${e.message} (${e.statusCode})'
          : 'We could not send the email right now. Please try again later.';
    }
    if (e is AuthRetryableFetchException ||
        msg.contains('unexpected_failure')) {
      return 'Could not connect to the server. Please try again.';
    }
    return null;
  }

  String _resetMessage(AuthException e) {
    final msg = e.message.toLowerCase();
    final server = _serverMessage(e);
    if (server != null) return server;
    if (msg.contains('rate limit') ||
        msg.contains('security purposes') ||
        e.statusCode == '429') {
      return 'Please wait a minute before trying again.';
    }
    if (msg.contains('expired') || msg.contains('invalid')) {
      return 'That code is wrong or expired. Cancel and ask for a new one.';
    }
    return e.message;
  }

  @override
  Future<void> updateProfile({
    required String fullName,
    String? course,
    Gender? gender,
    DateTime? birthday,
  }) async {
    final user = _currentUser;
    if (user == null) throw Exception('Please log in again.');
    try {
      // Only this function may change a profile; see
      // supabase/migrations/20261126010000_edit_own_profile.sql.
      await _client.rpc(
        'update_my_profile',
        params: {
          'p_full_name': fullName.trim(),
          'p_course': course?.trim(),
          'p_gender': gender?.dbValue,
          'p_birthday': birthday == null
              ? null
              : '${birthday.year.toString().padLeft(4, '0')}-'
                    '${birthday.month.toString().padLeft(2, '0')}-'
                    '${birthday.day.toString().padLeft(2, '0')}',
        },
      );
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202') {
        throw Exception(
          'Profile editing isn\'t set up on the server yet. Ask the team to '
          'run the edit_own_profile migration.',
        );
      }
      throw Exception(e.message);
    }
    _currentUser = await _loadProfile(user.id);
    notifyListeners();
  }

  @override
  Future<void> resendConfirmation(String email) async {
    try {
      await _client.auth.resend(
        type: OtpType.signup,
        email: email.trim().toLowerCase(),
      );
    } on AuthException catch (e) {
      final msg = e.message.toLowerCase();
      if (msg.contains('rate limit') ||
          msg.contains('security purposes') ||
          e.statusCode == '429') {
        throw Exception(
          'Please wait a minute before asking for another email.',
        );
      }
      throw Exception(_friendly(e));
    }
  }

  @override
  Future<void> confirmEmail({
    required String email,
    required String code,
  }) async {
    final address = email.trim().toLowerCase();
    final User? user;
    try {
      final res = await _client.auth.verifyOTP(
        type: OtpType.signup,
        email: address,
        token: code.trim(),
      );
      user = res.user;
    } on AuthException catch (e) {
      final msg = e.message.toLowerCase();
      if (msg.contains('expired') || msg.contains('invalid')) {
        throw Exception(
          'That code is wrong or expired. Tap "Resend" for a new one.',
        );
      }
      throw Exception(_resetMessage(e));
    } catch (_) {
      throw Exception('Could not connect. Please try again.');
    }
    if (user == null) throw Exception('Please try again.');
    try {
      final profile = await _loadProfile(user.id);
      if (profile.role != appRole) {
        await _client.auth.signOut();
        throw Exception(wrongAppMessage(appRole));
      }
      _currentUser = profile;
      notifyListeners();
    } on PostgrestException {
      // Confirmed, but the profile didn't load: logging in will work.
      await _client.auth.signOut();
      throw Exception('Your email is confirmed. Please log in.');
    }
  }

  String _friendly(AuthException e) {
    final msg = e.message.toLowerCase();
    final server = _serverMessage(e);
    if (server != null) return server;
    if (msg.contains('invalid login')) return 'Wrong email or password.';
    if (msg.contains('already registered') || msg.contains('already exists')) {
      return 'This email already has an account. Try logging in instead.';
    }
    if (msg.contains('database error')) {
      // The unique school ID index or another profile rule refused it.
      return 'Could not create the account. This school ID may already be '
          'registered.';
    }
    if (msg.contains('rate limit')) {
      return 'Too many sign-ups right now. Please try again in a few minutes.';
    }
    if (msg.contains('email not confirmed')) {
      return 'Please confirm your email first, then log in.';
    }
    return e.message;
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
