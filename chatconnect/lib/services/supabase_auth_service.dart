import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/user_profile.dart';
import 'auth_service.dart';

/// Real sign-in backed by Supabase Auth plus the `profiles` table (which
/// holds the student/counselor role — see supabase/migrations/).
///
/// Each app accepts one role only: the student app ([UserRole.student]) and
/// the Guidance Office web app ([UserRole.counselor]). Signing in with the
/// other kind of account is refused.
class SupabaseAuthService extends AuthService {
  SupabaseAuthService(this._client, {required this.appRole}) {
    _sub = _client.auth.onAuthStateChange.listen(
      (state) => _syncSession(state.session),
    );
    // Restores a session saved from a previous launch.
    _syncSession(_client.auth.currentSession);
  }

  final SupabaseClient _client;
  final UserRole appRole;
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
    if (_currentUser?.id == session.user.id ||
        _pendingIdUser?.id == session.user.id) {
      return;
    }
    try {
      final profile = await _loadProfile(session.user.id);
      if (profile.role != appRole) {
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

  @override
  Future<void> signIn({
    required String identifier,
    required String password,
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
      if (profile.role != appRole) {
        await _client.auth.signOut();
        throw Exception(wrongAppMessage(appRole));
      }
      if (appRole == UserRole.counselor) {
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

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
    _currentUser = null;
    _pendingIdUser = null;
    notifyListeners();
  }

  /// Kept on-device only for now (no column for it yet).
  @override
  void toggleKaiCompanion(bool active) {
    if (_currentUser == null) return;
    _currentUser = _currentUser!.copyWith(kaiCompanionActive: active);
    notifyListeners();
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
    final kai = user.kaiCompanionActive;
    _currentUser = (await _loadProfile(
      user.id,
    )).copyWith(kaiCompanionActive: kai);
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

  String _friendly(AuthException e) {
    final msg = e.message.toLowerCase();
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
