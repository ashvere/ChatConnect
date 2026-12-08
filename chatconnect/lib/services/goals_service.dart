import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';

/// One small wellbeing goal the student set for themselves.
class Goal {
  const Goal({
    required this.id,
    required this.title,
    required this.createdAt,
    this.doneAt,
  });

  final String id;
  final String title;
  final DateTime createdAt;

  /// When it was checked off; null while still open.
  final DateTime? doneAt;

  bool get done => doneAt != null;

  Goal copyWith({required DateTime? doneAt}) =>
      Goal(id: id, title: title, createdAt: createdAt, doneAt: doneAt);

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'created_at': createdAt.toUtc().toIso8601String(),
    'done_at': doneAt?.toUtc().toIso8601String(),
  };

  factory Goal.fromJson(Map<String, dynamic> j) => Goal(
    id: j['id'] as String,
    title: j['title'] as String,
    createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
    doneAt: j['done_at'] == null
        ? null
        : DateTime.parse(j['done_at'] as String).toLocal(),
  );
}

/// The student's personal goals (Kai Hub → Goals). Kept on this phone only,
/// separately for each account, like the journal.
class GoalsService extends ChangeNotifier {
  GoalsService(this._auth) {
    _auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  final AuthService _auth;
  String? _userId;
  List<Goal> _goals = [];

  /// Ideas shown when the list is empty or when adding a goal.
  static const suggestions = [
    'Drink 8 glasses of water',
    'Take a 10-minute walk',
    'Sleep before 11 PM',
    'Do a 1-minute breathing exercise',
    'Message a friend',
    'Study for 25 minutes, then rest',
    'Write 3 things I am grateful for',
    'Stretch for 5 minutes',
  ];

  /// Open goals first (newest first), then finished ones (latest first).
  List<Goal> get goals {
    final open = _goals.where((g) => !g.done).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final done = _goals.where((g) => g.done).toList()
      ..sort((a, b) => b.doneAt!.compareTo(a.doneAt!));
    return [...open, ...done];
  }

  /// How many goals the student has checked off, ever.
  int get doneCount => _goals.where((g) => g.done).length;

  static String _key(String userId) => 'goals_$userId';

  Future<void> _onAuthChanged() async {
    final id = _auth.currentUser?.id;
    if (id == _userId) return;
    _userId = id;
    _goals = [];
    notifyListeners();
    if (id == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_key(id));
      if (_userId != id || saved == null) return;
      _goals = [
        for (final row in jsonDecode(saved) as List)
          Goal.fromJson(row as Map<String, dynamic>),
      ];
      notifyListeners();
    } catch (e) {
      debugPrint('Goals not loaded: ${e.runtimeType}');
    }
  }

  void add(String title) {
    final t = title.trim();
    if (t.isEmpty) return;
    _goals = [
      ..._goals,
      Goal(
        id: 'goal-${DateTime.now().microsecondsSinceEpoch}',
        title: t,
        createdAt: DateTime.now(),
      ),
    ];
    _save();
  }

  void toggle(String id) {
    _goals = [
      for (final g in _goals)
        if (g.id == id)
          g.copyWith(doneAt: g.done ? null : DateTime.now())
        else
          g,
    ];
    _save();
  }

  void remove(String id) {
    _goals = _goals.where((g) => g.id != id).toList();
    _save();
  }

  Future<void> _save() async {
    notifyListeners();
    final id = _userId;
    if (id == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key(id),
        jsonEncode([for (final g in _goals) g.toJson()]),
      );
    } catch (e) {
      debugPrint('Goals not saved: ${e.runtimeType}');
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }
}
