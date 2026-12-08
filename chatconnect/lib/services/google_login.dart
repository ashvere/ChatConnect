import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'backend_config.dart';

/// Google's account picker for the student app (Android and iOS). Returns an
/// ID token that Supabase checks. Setup: docs/GOOGLE_LOGIN_SETUP.md.
class GoogleLogin {
  GoogleLogin._();

  static Future<void>? _ready;

  /// False hides the Google button.
  static bool get available {
    if (kIsWeb || BackendConfig.googleLoginClientId.isEmpty) return false;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => true,
      TargetPlatform.iOS => BackendConfig.googleIosClientId.isNotEmpty,
      _ => false,
    };
  }

  static Future<void> _initialize() async {
    try {
      await (_ready ??= GoogleSignIn.instance.initialize(
        clientId: defaultTargetPlatform == TargetPlatform.iOS
            ? BackendConfig.googleIosClientId
            : null,
        serverClientId: BackendConfig.googleLoginClientId,
      ));
    } catch (_) {
      _ready = null;
      rethrow;
    }
  }

  /// Null when the student closes the picker.
  static Future<String?> idToken() async {
    try {
      await _initialize();
      final account = await GoogleSignIn.instance.authenticate();
      final token = account.authentication.idToken;
      if (token == null) throw Exception('Google login failed. Try again.');
      return token;
    } on GoogleSignInException catch (e) {
      // Android reports a missing Android client (wrong SHA-1 or package
      // name) as cancelled, so it would look like nothing happened.
      final notSetUp = e.description?.contains('reauth failed') ?? false;
      if (!notSetUp &&
          (e.code == GoogleSignInExceptionCode.canceled ||
              e.code == GoogleSignInExceptionCode.interrupted)) {
        debugPrint('Google login closed: ${e.description}');
        return null;
      }
      debugPrint('Google login failed: ${e.code.name} ${e.description}');
      throw Exception('Google login is not working right now.');
    }
  }

  /// So the next student on this phone chooses their own account.
  static Future<void> signOut() async {
    if (!available) return;
    try {
      await _initialize();
      await GoogleSignIn.instance.signOut();
    } catch (e) {
      debugPrint('Google sign-out failed: ${e.runtimeType}');
    }
  }
}
