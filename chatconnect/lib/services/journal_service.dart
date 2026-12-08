import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/journal_entry.dart';
import 'auth_service.dart';

/// The student's private journal. Entries are saved on this phone only,
/// separately for each account, and never sent anywhere (the Terms of Care
/// promise this).
class JournalService extends ChangeNotifier {
  /// [withSamples] adds two example entries for the offline demo until
  /// something is saved. Real accounts start with an empty journal.
  JournalService(this._auth, {this.withSamples = false}) {
    _auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  final AuthService _auth;
  final bool withSamples;
  String? _userId;
  bool _loadFailed = false;
  Future<void> _loaded = Future.value();
  Future<void> _lastSave = Future.value();
  List<JournalEntry> _entries = [];

  /// Newest first.
  List<JournalEntry> get entries => List.unmodifiable(_entries);

  static String _key(String userId) => 'journal_$userId';

  void _onAuthChanged() {
    final id = _auth.currentUser?.id;
    if (id == _userId) return;
    _userId = id;
    _entries = [];
    _loadFailed = false;
    notifyListeners();
    _loaded = id == null ? Future.value() : _load(id);
  }

  Future<void> _load(String id) async {
    try {
      await _lastSave;
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_key(id));
      if (_userId != id) return; // signed out meanwhile
      _entries = saved == null
          ? [if (withSamples) ..._samples(id)]
          : [
              for (final row in jsonDecode(saved) as List)
                JournalEntry.fromJson(row as Map<String, dynamic>),
            ];
    } catch (e) {
      // Never overwrite a journal that couldn't be read.
      if (_userId == id) _loadFailed = true;
      debugPrint('Journal not loaded: ${e.runtimeType}');
    }
    if (_userId == id) notifyListeners();
  }

  /// False if the entry couldn't be saved on this phone; it is then not kept.
  Future<bool> addEntry({
    required String title,
    required String content,
    String? moodEmoji,
  }) async {
    final id = _userId;
    await _loaded;
    if (id == null || _userId != id) return false;
    final now = DateTime.now();
    final entry = JournalEntry(
      id: 'journal-${now.microsecondsSinceEpoch}',
      userId: id,
      title: title,
      content: content,
      createdAt: now,
      moodEmoji: moodEmoji,
    );
    return _change(id, [entry, ..._entries]);
  }

  Future<bool> deleteEntry(String entryId) async {
    final id = _userId;
    await _loaded;
    if (id == null || _userId != id) return false;
    return _change(id, _entries.where((e) => e.id != entryId).toList());
  }

  /// Erases this account's journal from the phone.
  Future<bool> clear() async {
    final id = _userId;
    await _loaded;
    if (id == null || _userId != id) return false;
    _loadFailed = false;
    return _change(id, []);
  }

  Future<bool> _change(String id, List<JournalEntry> next) async {
    if (_loadFailed) return false;
    final before = _entries;
    _entries = next;
    notifyListeners();
    final text = jsonEncode([for (final e in next) e.toJson()]);
    // One save at a time, so an older list can't replace a newer one.
    final save = _lastSave.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString(_key(id), text)) {
        throw StateError('Not saved');
      }
    });
    _lastSave = save.catchError((_) {});
    try {
      await save;
      return true;
    } catch (e) {
      debugPrint('Journal not saved: ${e.runtimeType}');
      if (_userId == id && identical(_entries, next)) {
        _entries = before;
        notifyListeners();
      }
      return false;
    }
  }

  static List<JournalEntry> _samples(String userId) => [
    JournalEntry(
      id: 'journal-seed-1',
      userId: userId,
      title: 'Exam week reflections',
      content:
          "Today was overwhelming but I used the 4-7-8 breathing "
          "exercise Kai suggested before my exam. It actually helped "
          "me calm down.",
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
      moodEmoji: '😔',
    ),
    JournalEntry(
      id: 'journal-seed-2',
      userId: userId,
      title: 'Grateful moments',
      content:
          'Had lunch with my roommates and it reminded me I have '
          'people around me who care. Feeling a little lighter.',
      createdAt: DateTime.now().subtract(const Duration(days: 3)),
      moodEmoji: '😊',
    ),
  ];

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }
}
