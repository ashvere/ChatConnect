import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/counselor_chat_repository.dart';
import '../../services/counselor_service.dart';

/// Clears a chat's unread mark while a counselor has it open.
class MarksChatRead extends StatefulWidget {
  const MarksChatRead({super.key, required this.threadId, required this.child});

  final String threadId;
  final Widget child;

  @override
  State<MarksChatRead> createState() => _MarksChatReadState();
}

class _MarksChatReadState extends State<MarksChatRead> {
  late final CounselorService _service = context.read<CounselorService>();
  DateTime? _marked;

  @override
  void initState() {
    super.initState();
    _service.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    if (!mounted) return;
    for (final t in _service.threads) {
      if (t.id != widget.threadId || !t.unread) continue;
      // Once per new message, even if the server's clock is behind.
      if (_marked == t.lastMessageAt) return;
      _marked = t.lastMessageAt;
      context
          .read<CounselorChatRepository>()
          .markRead(t.id)
          .catchError((Object e) => debugPrint('Mark read failed: $e'));
    }
  }

  @override
  void dispose() {
    _service.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
