import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/counselor_thread.dart';
import '../models/office.dart';
import 'auth_service.dart';
import 'counselor_chat_repository.dart';
import 'table_store.dart';

/// Student side of the human support features: "Talk to a human" (pauses
/// Kai), the out-of-office notice, free session times, and Peer
/// Facilitators.
class StudentSupportService extends ChangeNotifier {
  StudentSupportService(this._db, this._auth) {
    _auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  final TableStore _db;
  final AuthService _auth;
  final _subs = <StreamSubscription<dynamic>>[];
  String? _activeFor;

  OfficeSettings office = const OfficeSettings();
  List<PeerFacilitator> peers = [];
  List<PeerThread> peerThreads = [];
  List<HandoffRequest> _handoffs = [];

  /// Set when this student asked for their account to be deleted.
  DateTime? deletionRequestedAt;

  String? get me => _activeFor;

  /// The request that is keeping Kai paused, if any.
  HandoffRequest? get handoff {
    for (final h in _handoffs) {
      if (h.isActive) return h;
    }
    return null;
  }

  bool get kaiPaused => handoff != null;
  bool get amPeer => peers.any((p) => p.userId == me && p.active);

  /// Active Peer Facilitators other than me.
  List<PeerFacilitator> get directory =>
      peers.where((p) => p.active && p.userId != me).toList()
        ..sort((a, b) => a.displayName.compareTo(b.displayName));

  void _onAuthChanged() {
    final user = _auth.currentUser;
    final id = (user == null || user.isCounselor) ? null : user.id;
    if (id == _activeFor) return;
    _activeFor = id;
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    office = const OfficeSettings();
    peers = [];
    peerThreads = [];
    _handoffs = [];
    deletionRequestedAt = null;
    if (id != null) _subscribe(id);
    notifyListeners();
  }

  void _subscribe(String id) {
    void listen(
      String table,
      void Function(List<Row> rows) apply, {
      List<String> key = const ['id'],
      String? column,
    }) {
      _subs.add(
        _db
            .watch(
              table,
              key: key,
              column: column,
              value: column == null ? null : id,
            )
            .listen(
              (rows) {
                apply(rows);
                notifyListeners();
              },
              onError: (Object e) =>
                  debugPrint('StudentSupport $table stream error: $e'),
            ),
      );
    }

    listen('office_settings', (rows) {
      if (rows.isNotEmpty) office = OfficeSettings.fromRow(rows.first);
    });
    listen(
      'handoff_requests',
      (rows) => _handoffs = rows.map(HandoffRequest.fromRow).toList(),
      column: 'student_id',
    );
    listen(
      'account_deletion_requests',
      (rows) => deletionRequestedAt = rows.isEmpty
          ? null
          : DateTime.parse(rows.first['requested_at'] as String).toLocal(),
      key: const ['student_id'],
      column: 'student_id',
    );
    listen(
      'peer_facilitators',
      (rows) => peers = rows.map(PeerFacilitator.fromRow).toList(),
      key: const ['user_id'],
    );
    listen(
      'peer_threads',
      (rows) =>
          peerThreads = rows.map(PeerThread.fromRow).toList()
            ..sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt)),
    );
  }

  /// Asks the Guidance Office for a person and pauses Kai.
  Future<void> requestHuman() async {
    final id = me;
    if (id == null) throw Exception('Please log in again.');
    if (kaiPaused) return;
    await _db.insert('handoff_requests', {'student_id': id, 'status': 'open'});
  }

  /// Back to Kai.
  Future<void> resumeKai() => _db.rpc('close_my_handoff');

  Future<void> requestAccountDeletion() => _db.rpc('request_account_deletion');

  Future<void> cancelAccountDeletion() => _db.rpc('cancel_account_deletion');

  /// Free session times on [day], or null when no counselor has set office
  /// hours (any time can then be requested).
  Future<List<DateTime>?> availableSlots(DateTime day) async {
    final result = await _db.rpc('available_slots', {
      'p_day':
          '${day.year}-${day.month.toString().padLeft(2, '0')}-'
          '${day.day.toString().padLeft(2, '0')}',
    });
    if (result is! Map || result['configured'] != true) return null;
    return [
      for (final s in result['slots'] as List)
        DateTime.parse(s as String).toLocal(),
    ];
  }

  /// My conversation with a peer, opened on first use.
  Future<String> openPeerThread(PeerFacilitator peer) async {
    final id = me;
    if (id == null) throw Exception('Please log in again.');
    Future<String?> find() async {
      final rows = await _db.select(
        'peer_threads',
        match: {'student_id': id, 'peer_id': peer.userId},
      );
      return rows.isEmpty ? null : rows.first['id'] as String;
    }

    final existing = await find();
    if (existing != null) return existing;
    await _db.insert('peer_threads', {
      'student_id': id,
      'peer_id': peer.userId,
      // The server uses the profile names instead.
      'student_name': _auth.currentUser?.fullName ?? 'Student',
      'peer_name': peer.displayName,
    });
    return (await find())!;
  }

  PeerThread? peerThread(String id) {
    for (final t in peerThreads) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// A peer tells the Guidance Office they're worried about a student.
  Future<void> peerEscalate(String threadId, String note) =>
      _db.rpc('peer_escalate', {'p_thread': threadId, 'p_note': note.trim()});

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}

/// Peer chat messages, in the shape ThreadChatScreen uses.
class PeerChatRepository extends CounselorChatRepository {
  PeerChatRepository(this._db);

  final TableStore _db;

  @override
  String? get currentUserId => _db.uid;

  @override
  Future<String> threadIdForStudent(String studentId) =>
      throw UnsupportedError('Peer threads are opened from the directory.');

  @override
  Stream<List<ThreadMessage>> messages(String threadId) => _db
      .watch('peer_messages', column: 'thread_id', value: threadId)
      .map(
        (rows) =>
            rows.map(ThreadMessage.fromRow).toList()
              ..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
      );

  @override
  Future<void> send({required String threadId, required String body}) async {
    final id = currentUserId;
    if (id == null) throw Exception('Please log in again.');
    await _db.insert('peer_messages', {
      'thread_id': threadId,
      'sender_id': id,
      'body': body,
    });
  }
}
