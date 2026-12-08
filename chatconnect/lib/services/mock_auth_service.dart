import '../models/user_profile.dart';
import 'auth_service.dart';
import 'demo/demo_store.dart';

/// Offline sign-in used when Supabase isn't configured. Any email/password
/// works. In the student app ([UserRole.student]) you become a sample
/// student; in the Guidance Office app ([UserRole.counselor]) you become the
/// sample counselor from [DemoStore].
class MockAuthService extends AuthService {
  MockAuthService({DemoStore? demoStore, this.appRole = UserRole.student})
    : _store = demoStore;

  /// Staff school ID for the sample counselor in offline demo mode.
  static const demoStaffSchoolId = '001325';

  final DemoStore? _store;
  final UserRole appRole;
  UserProfile? _pendingIdUser;

  /// Terms version the demo student agreed to, kept across demo logins.
  String? _termsVersion;
  int _wrongIds = 0;
  DateTime? _idLockedUntil;

  @override
  UserProfile? get pendingStaffIdUser => _pendingIdUser;
  UserProfile? _currentUser;

  @override
  UserProfile? get currentUser => _currentUser;

  @override
  Future<void> signIn({
    required String identifier,
    required String password,
    bool? asPeer,
  }) async {
    await Future.delayed(const Duration(milliseconds: 500));
    if (asPeer == true) {
      throw Exception(
        'Peer Facilitator sign-in needs the online server. In the offline '
        'demo, choose Guidance Counselor.',
      );
    }
    final id = identifier.trim().toLowerCase();
    if (id.isEmpty || password.trim().isEmpty) {
      throw Exception('Please enter your student ID/email and password.');
    }
    if (appRole == UserRole.counselor) {
      final store = _store;
      if (store == null) throw Exception('Demo data is not available.');
      _pendingIdUser = store.counselor; // step 2: staff school ID
      notifyListeners();
      return;
    }
    _setStudent(
      UserProfile(
        id: 'mock-user-1',
        fullName: 'User',
        studentId: '2025-12345',
        course: 'BS Information Technology',
        email: identifier.contains('@')
            ? identifier.trim()
            : '${identifier.trim()}@wvsu.edu.ph',
        termsVersion: _termsVersion,
      ),
    );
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
    await Future.delayed(const Duration(milliseconds: 500));
    _termsVersion = acceptedTermsVersion ?? _termsVersion;
    _setStudent(
      UserProfile(
        id: 'mock-user-1',
        fullName: fullName.trim(),
        studentId: studentId.trim().toUpperCase(),
        course: '',
        email: email.trim().toLowerCase(),
        gender: gender,
        birthday: birthday,
        termsVersion: _termsVersion,
      ),
    );
    return true;
  }

  @override
  bool get googleLoginAvailable => appRole == UserRole.student;

  /// Demo: a new Google student who hasn't given their school ID yet.
  @override
  Future<bool> signInWithGoogle() async {
    await Future.delayed(const Duration(milliseconds: 300));
    _setStudent(
      UserProfile(
        id: 'mock-google-user',
        fullName: 'Google User',
        studentId: '',
        course: '',
        email: 'google.user@gmail.com',
        termsVersion: _termsVersion,
      ),
    );
    return true;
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
    _setStudent(
      UserProfile(
        id: user.id,
        fullName: fullName.trim(),
        studentId: studentId.trim().toUpperCase(),
        course: user.course,
        email: user.email,
        gender: gender,
        birthday: birthday,
        termsVersion: user.termsVersion,
      ),
    );
  }

  @override
  Future<void> acceptTerms(String version) async {
    final user = _currentUser;
    if (user == null) throw Exception('Please log in again.');
    await Future.delayed(const Duration(milliseconds: 300));
    _termsVersion = version;
    _currentUser = user.copyWith(termsVersion: version);
    notifyListeners();
  }

  @override
  Future<void> resendConfirmation(String email) async {
    // Demo mode never asks for email confirmation; nothing to send.
    await Future.delayed(const Duration(milliseconds: 300));
  }

  @override
  Future<void> confirmEmail({
    required String email,
    required String code,
  }) async {
    // Demo mode never asks for email confirmation.
    await Future.delayed(const Duration(milliseconds: 300));
  }

  void _setStudent(UserProfile profile) {
    _currentUser = profile;
    // So the demo counselor sees this student's name on alerts/requests.
    _store?.upsertProfile(profile);
    notifyListeners();
  }

  @override
  Future<void> verifyStaffId(String staffId) async {
    await Future.delayed(const Duration(milliseconds: 400));
    final pending = _pendingIdUser;
    if (pending == null) throw Exception('Please sign in again.');
    final lockedUntil = _idLockedUntil;
    if (lockedUntil != null && DateTime.now().isBefore(lockedUntil)) {
      throw Exception(
        'Too many wrong tries. Verification is locked for 15 minutes.',
      );
    }
    if (staffId.trim().toUpperCase() != demoStaffSchoolId) {
      _wrongIds += 1;
      if (_wrongIds >= 5) {
        _wrongIds = 0;
        _idLockedUntil = DateTime.now().add(const Duration(minutes: 15));
        throw Exception(
          'Too many wrong tries. Verification is locked for 15 minutes.',
        );
      }
      throw Exception('Staff school ID does not match. Please try again.');
    }
    _wrongIds = 0;
    _currentUser = pending;
    _pendingIdUser = null;
    notifyListeners();
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _pendingIdUser = null;
    notifyListeners();
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    // Demo mode: no email is sent.
    await Future.delayed(const Duration(milliseconds: 300));
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await Future.delayed(const Duration(milliseconds: 300));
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
    _currentUser = user.copyWith(
      fullName: fullName.trim(),
      course: course?.trim() ?? '',
      gender: gender,
      clearGender: gender == null,
      birthday: birthday,
      clearBirthday: birthday == null,
    );
    notifyListeners();
  }
}
