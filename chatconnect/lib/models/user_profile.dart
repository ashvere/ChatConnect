enum UserRole { student, counselor }

/// Gender options on the Create Account screen. [dbValue] is what the
/// `profiles.gender` column stores.
enum Gender {
  female('female', 'Female'),
  male('male', 'Male'),
  preferNotToSay('prefer_not_to_say', 'Prefer not to say');

  const Gender(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static Gender? fromDb(String? value) {
    for (final g in Gender.values) {
      if (g.dbValue == value) return g;
    }
    return null;
  }
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.fullName,
    required this.studentId,
    required this.course,
    required this.email,
    this.avatarUrl,
    this.kaiCompanionActive = true,
    this.role = UserRole.student,
    this.gender,
    this.birthday,
    this.termsVersion,
  });

  final String id;
  final String fullName;
  final String studentId;
  final String course;
  final String email;
  final String? avatarUrl;
  final bool kaiCompanionActive;
  final UserRole role;
  final Gender? gender;
  final DateTime? birthday;

  /// Version of the Terms of Care this user last agreed to
  /// ([TermsOfCare.version]), or null if never.
  final String? termsVersion;

  bool get isCounselor => role == UserRole.counselor;

  /// Builds a profile from a row of the Supabase `profiles` table.
  factory UserProfile.fromRow(Map<String, dynamic> row) {
    return UserProfile(
      id: row['id'] as String,
      fullName: (row['full_name'] as String?) ?? '',
      studentId: (row['student_id'] as String?) ?? '',
      course: (row['course'] as String?) ?? '',
      email: (row['email'] as String?) ?? '',
      role: row['role'] == 'counselor' ? UserRole.counselor : UserRole.student,
      gender: Gender.fromDb(row['gender'] as String?),
      birthday: DateTime.tryParse((row['birthday'] as String?) ?? ''),
      termsVersion: row['terms_version'] as String?,
    );
  }

  /// Copies with changes. Pass [clearGender]/[clearBirthday] to remove
  /// those optional fields (a null argument means "keep").
  UserProfile copyWith({
    bool? kaiCompanionActive,
    String? fullName,
    String? course,
    Gender? gender,
    bool clearGender = false,
    DateTime? birthday,
    bool clearBirthday = false,
    String? termsVersion,
  }) {
    return UserProfile(
      id: id,
      fullName: fullName ?? this.fullName,
      studentId: studentId,
      course: course ?? this.course,
      email: email,
      avatarUrl: avatarUrl,
      kaiCompanionActive: kaiCompanionActive ?? this.kaiCompanionActive,
      role: role,
      gender: clearGender ? null : (gender ?? this.gender),
      birthday: clearBirthday ? null : (birthday ?? this.birthday),
      termsVersion: termsVersion ?? this.termsVersion,
    );
  }
}
