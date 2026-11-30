import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/crisis_alert.dart';

/// A new id for one crisis message. The app and the Kai backend both report
/// it under the same id, and the database keeps only one.
String newAlertRef() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

/// Raises a crisis alert for the Guidance Office when a student's message
/// shows signs of a crisis. Called from the student's chat screens.
///
/// Keyword (hard) hits are always sent. AI (soft) flags are limited to one
/// per 10 minutes so a single hard conversation doesn't flood the inbox.
abstract class CrisisAlertReporter {
  DateTime? _lastAiAlert;

  static const _aiCooldown = Duration(minutes: 10);
  static const _maxExcerpt = 500;

  Future<void> report({
    required CrisisSource source,
    required String studentMessage,
    String? ref,
  }) async {
    if (source == CrisisSource.ai) {
      final last = _lastAiAlert;
      if (last != null && DateTime.now().difference(last) < _aiCooldown) {
        return;
      }
      _lastAiAlert = DateTime.now();
    }
    final excerpt = studentMessage.length > _maxExcerpt
        ? studentMessage.substring(0, _maxExcerpt)
        : studentMessage;
    await save(source: source, excerpt: excerpt, ref: ref ?? newAlertRef());
  }

  @protected
  Future<void> save({
    required CrisisSource source,
    required String excerpt,
    required String ref,
  });

  void dispose() {}
}

/// Saves each alert on the phone first and removes it once the server has
/// it, so an alert raised without a connection is still delivered later
/// (retried every 30 seconds, and on the next app start or sign-in).
class SupabaseCrisisAlertReporter extends CrisisAlertReporter {
  SupabaseCrisisAlertReporter(this._client) {
    _authSub = _client.auth.onAuthStateChange.listen((_) => flush());
    flush();
  }

  final SupabaseClient _client;
  late final StreamSubscription<AuthState> _authSub;
  Timer? _retry;
  bool _flushing = false;
  bool _flushAgain = false;

  /// Fallback when the phone's storage can't be used.
  final _memory = <Map<String, dynamic>>[];

  static const _key = 'pending_crisis_alerts';

  Future<List<Map<String, dynamic>>> _load() async {
    final prefs = await SharedPreferences.getInstance();
    return [
      for (final s in prefs.getStringList(_key) ?? const <String>[])
        jsonDecode(s) as Map<String, dynamic>,
    ];
  }

  Future<void> _store(List<Map<String, dynamic>> rows) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, rows.map(jsonEncode).toList());
  }

  // One storage change at a time, so none is overwritten.
  Future<void> _lock = Future.value();
  Future<void> _edit(void Function(List<Map<String, dynamic>> rows) change) {
    final next = _lock.then((_) async {
      final rows = await _load();
      change(rows);
      await _store(rows);
    });
    _lock = next.catchError((_) {});
    return next;
  }

  @override
  Future<void> save({
    required CrisisSource source,
    required String excerpt,
    required String ref,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    final row = {
      'alert_ref': ref,
      'student_id': userId,
      'source': source.name,
      'excerpt': excerpt,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    try {
      await _edit((rows) => rows.add(row));
    } catch (_) {
      _memory.add(row);
    }
    await flush();
  }

  /// Sends every alert still waiting for the signed-in student.
  Future<void> flush() async {
    if (_flushing) {
      _flushAgain = true;
      return;
    }
    _flushing = true;
    var left = false;
    try {
      do {
        _flushAgain = false;
        left = await _sendPending();
      } while (_flushAgain);
    } finally {
      _flushing = false;
    }
    _retry?.cancel();
    if (left) _retry = Timer(const Duration(seconds: 30), flush);
  }

  /// True if some alerts are still waiting.
  Future<bool> _sendPending() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return false;
    var stored = <Map<String, dynamic>>[];
    try {
      stored = await _load();
    } catch (_) {}
    var left = false;
    for (final row in [...stored, ..._memory]) {
      // Another student's alert on a shared phone waits for their sign-in.
      if (row['student_id'] != userId) continue;
      if (!await _send(row)) {
        left = true;
        continue;
      }
      _memory.removeWhere((r) => r['alert_ref'] == row['alert_ref']);
      try {
        await _edit(
          (rows) => rows.removeWhere((r) => r['alert_ref'] == row['alert_ref']),
        );
      } catch (_) {
        // Sent again later; the server ignores the repeat.
      }
    }
    return left;
  }

  Future<bool> _send(Map<String, dynamic> row) async {
    try {
      await _client.from('crisis_alerts').insert(row);
      return true;
    } on PostgrestException catch (e) {
      if (e.code == '23505') return true; // the backend already reported it
      if (e.code == 'PGRST204' || e.code == '42703') {
        // Server without the alert_ref column yet: send without it.
        try {
          await _client
              .from('crisis_alerts')
              .insert(Map.of(row)..remove('alert_ref'));
          return true;
        } catch (_) {
          return false;
        }
      }
      debugPrint('Crisis alert not saved yet: ${e.code}');
      return false;
    } catch (e) {
      debugPrint('Crisis alert not saved yet: ${e.runtimeType}');
      return false;
    }
  }

  @override
  void dispose() {
    _authSub.cancel();
    _retry?.cancel();
  }
}
