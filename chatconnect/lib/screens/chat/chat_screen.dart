import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../models/chat_message.dart';
import '../../models/chat_session.dart';
import '../../models/crisis_alert.dart';
import '../../services/crisis_alert_reporter.dart';
import '../../services/crisis_keyword_detector.dart';
import '../../services/kai_settings.dart';
import '../../services/student_support_service.dart';
import '../../services/chat_repository.dart';
import '../../theme/app_colors.dart';
import '../../widgets/clay.dart';
import '../../widgets/gradient_background.dart';
import '../../widgets/breathing_exercise.dart';
import 'widgets/chat_bubble.dart';
import 'widgets/crisis_alert_card.dart';
import 'widgets/sos_overlay.dart';
import 'widgets/typing_indicator.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _messages = <ChatMessage>[];
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  bool _kaiTyping = false;
  bool _loading = true;
  ChatSession? _session;

  late final ChatRepository _repo;

  static const _quickReplies = [
    'I feel anxious',
    "Can't sleep",
    'Family issues',
    'Academic stress',
  ];

  @override
  void initState() {
    super.initState();
    _repo = context.read<ChatRepository>();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final sessions = await _repo.getSessions();
    final history = await _repo.getMessages(widget.sessionId);
    if (!mounted) return;
    setState(() {
      for (final s in sessions) {
        if (s.id == widget.sessionId) {
          _session = s;
          break;
        }
      }
      _messages.addAll(history);
      _loading = false;
    });
    _scrollToBottom();
  }

  bool get _isCounselorSession => _session?.type == ChatSessionType.counselor;

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  /// Paused for a human, or switched off in Profile.
  bool get _kaiUnavailable =>
      !_isCounselorSession &&
      ((context.read<StudentSupportService?>()?.kaiPaused ?? false) ||
          !(context.read<KaiSettings?>()?.chatOn ?? true));

  Future<void> _send(String text) async {
    if (text.trim().isEmpty || _kaiUnavailable) return;
    _textController.clear();
    setState(() {
      _messages.add(
        ChatMessage(
          id: 'local-${DateTime.now().microsecondsSinceEpoch}',
          sessionId: widget.sessionId,
          sender: MessageSender.user,
          text: text,
          createdAt: DateTime.now(),
        ),
      );
      _kaiTyping = true;
    });
    _scrollToBottom();

    // Checked on the phone first, so help shows right away and the Guidance
    // Office is told even when Kai's server is slow or down. The server
    // reports the same message under the same ref; only one alert is kept.
    final alertRef = newAlertRef();
    final reporter = context.read<CrisisAlertReporter?>();
    final localHit = CrisisKeywordDetector.hasCrisisLanguage(text);
    if (localHit) {
      reporter?.report(
        source: CrisisSource.keyword,
        studentMessage: text,
        ref: alertRef,
      );
      _showSos();
    }

    final reply = await _repo.sendMessage(
      sessionId: widget.sessionId,
      text: text,
      alertRef: alertRef,
    );

    // Let the Guidance Office know (even if the student left this screen).
    if (!localHit && (reply.sosTriggered || reply.isCrisisAlert)) {
      reporter?.report(
        source: reply.sosTriggered ? CrisisSource.keyword : CrisisSource.ai,
        studentMessage: text,
        ref: alertRef,
      );
    }

    if (!mounted) return;
    setState(() {
      _kaiTyping = false;
      _messages.add(reply);
    });
    _scrollToBottom();

    if (localHit) {
      // SOS is already showing.
    } else if (reply.sosTriggered) {
      _showSos();
    } else if (reply.action != 'NONE') {
      _handleAction(reply.action);
    }
  }

  void _showSos() => SosOverlay.show(
    context,
    onConnectCounselor: () {
      if (!_isCounselorSession) context.go('/chat/session-counselor-1');
    },
  );

  /// Pauses Kai and asks the Guidance Office for a person.
  Future<void> _talkToHuman() async {
    final support = context.read<StudentSupportService>();
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Talk to a human?'),
        content: const Text(
          'Kai will pause and the Guidance Office will be asked to chat with '
          "you. Counselors reply during office hours, so it may not be right "
          'away. You can go back to Kai any time.\n\n'
          'If you are in danger right now, use the SOS button instead.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Talk to a human'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    try {
      await support.requestHuman();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Couldn't send the request. You can still message the Guidance "
            'Office, or use SOS.',
          ),
        ),
      );
      return;
    }
    if (mounted) context.go('/chat/session-counselor-1');
  }

  Future<void> _resumeKai() async {
    try {
      await context.read<StudentSupportService>().resumeKai();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't resume Kai. Try again.")),
      );
    }
  }

  /// Hands off to an app feature Kai decided the student explicitly asked
  /// for (see kai-backend's KaiAction). Skipped entirely when sosTriggered —
  /// the SOS overlay takes priority over any feature hand-off.
  void _handleAction(String action) {
    switch (action) {
      case 'START_BREATHING':
        // Opens the guided pop-up right here in the chat, so the student
        // can come back to Kai afterwards.
        BreathingExercise.show(context);
      case 'OPEN_JOURNAL':
        context.push('/journal');
      case 'BOOK_APPOINTMENT':
        context.push('/appointment');
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final support = context.watch<StudentSupportService?>();
    final paused = !_isCounselorSession && (support?.kaiPaused ?? false);
    final settings = context.watch<KaiSettings?>();
    final off = !_isCounselorSession && !(settings?.chatOn ?? true);
    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Column(
            children: [
              _ChatHeader(
                session: _session,
                paused: paused,
                off: off,
                onTalkToHuman: support == null || _isCounselorSession || paused
                    ? null
                    : _talkToHuman,
                onBack: () => context.go('/chat'),
                onSos: _showSos,
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                        itemCount: _messages.length + (_kaiTyping ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index >= _messages.length) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: TypingIndicator(
                                isCounselor: _isCounselorSession,
                              ),
                            );
                          }
                          final message = _messages[index];
                          // Only the most recent message's suggestions stay
                          // tappable — older ones would just clutter the
                          // scroll once the conversation has moved on.
                          final isLatest =
                              index == _messages.length - 1 &&
                              !_kaiTyping &&
                              !paused &&
                              !off;
                          if (message.isCrisisAlert) {
                            // Show Kai's actual reply *and* the alert card —
                            // flagging a crisis shouldn't erase what Kai said.
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ChatBubble(
                                    message: message,
                                    onQuickReply: _send,
                                    showQuickReplies: isLatest,
                                  ),
                                  const SizedBox(height: 8),
                                  CrisisAlertCard(
                                    onConnect: () {
                                      if (!_isCounselorSession) {
                                        context.go('/chat/session-counselor-1');
                                      }
                                    },
                                    onContinue: () {},
                                  ),
                                ],
                              ),
                            );
                          }
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: ChatBubble(
                              message: message,
                              onQuickReply: _send,
                              showQuickReplies: isLatest,
                            ),
                          );
                        },
                      ),
              ),
              if (paused)
                _KaiPausedBar(
                  accepted: support!.handoff!.isAccepted,
                  onOpenChat: () => context.go('/chat/session-counselor-1'),
                  onResume: _resumeKai,
                )
              else if (off)
                _KaiOffBar(onTurnOn: () => settings!.setChatOn(true))
              else
                _ChatInputBar(
                  controller: _textController,
                  quickReplies: _quickReplies,
                  onSend: _send,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Replaces the input while Kai is paused for a human.
class _KaiPausedBar extends StatelessWidget {
  const _KaiPausedBar({
    required this.accepted,
    required this.onOpenChat,
    required this.onResume,
  });

  final bool accepted;
  final VoidCallback onOpenChat;
  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      decoration: BoxDecoration(
        color: AppColors.verifiedContainer,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: clayShadows(0.5),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            accepted
                ? 'A counselor is here for you. Kai is paused.'
                : 'Kai is paused. The Guidance Office has been asked to chat '
                      'with you.',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.verified,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              ElevatedButton(
                onPressed: onOpenChat,
                child: const Text('Open Guidance chat'),
              ),
              TextButton(
                onPressed: onResume,
                child: const Text('Go back to Kai'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Replaces the input while Kai is switched off in Profile.
class _KaiOffBar extends StatelessWidget {
  const _KaiOffBar({required this.onTurnOn});

  final VoidCallback onTurnOn;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
    decoration: BoxDecoration(
      color: AppColors.clayLavender,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      boxShadow: clayShadows(0.5),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Kai is off. You turned it off in Profile. SOS still works.',
          style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink),
        ),
        const SizedBox(height: 12),
        ElevatedButton(onPressed: onTurnOn, child: const Text('Turn Kai on')),
      ],
    ),
  );
}

class _ChatHeader extends StatelessWidget {
  const _ChatHeader({
    required this.session,
    required this.onBack,
    required this.onSos,
    this.paused = false,
    this.off = false,
    this.onTalkToHuman,
  });

  final bool paused;
  final bool off;
  final VoidCallback? onTalkToHuman;
  final ChatSession? session;
  final VoidCallback onBack;
  final VoidCallback onSos;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isCounselor = session?.type == ChatSessionType.counselor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.claySurface,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
        boxShadow: clayShadows(0.5),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            icon: const Icon(
              PhosphorIconsFill.arrowLeft,
              color: AppColors.primary,
            ),
          ),
          Stack(
            children: [
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.kaiHalo,
                      blurRadius: 16,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: CircleAvatar(
                  radius: 26,
                  backgroundColor: isCounselor
                      ? AppColors.primaryContainer
                      : AppColors.kaiHalo,
                  backgroundImage: isCounselor
                      ? null
                      : const AssetImage('assets/pfp.png'),
                  child: isCounselor
                      ? const Icon(
                          PhosphorIconsFill.user,
                          color: AppColors.onPrimaryContainer,
                        )
                      : null,
                ),
              ),
              if (!isCounselor)
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: paused || off ? AppColors.outline : Colors.green,
                      shape: BoxShape.circle,
                      border: const Border.fromBorderSide(
                        BorderSide(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isCounselor ? (session?.title ?? 'Counselor') : 'Kai',
                  style: textTheme.headlineSmall,
                ),
                Text(
                  isCounselor
                      ? 'Usually responds within a few hours'
                      : paused
                      ? 'PAUSED'
                      : off
                      ? 'OFF'
                      : 'ONLINE · 24/7',
                  style: textTheme.labelMedium?.copyWith(
                    color: AppColors.primary.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: isCounselor
                  ? AppColors.verifiedContainer
                  : AppColors.surfaceTint,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: (isCounselor ? AppColors.verified : AppColors.primary)
                    .withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isCounselor
                      ? PhosphorIconsFill.sealCheck
                      : PhosphorIconsFill.robot,
                  size: 12,
                  color: isCounselor ? AppColors.verified : AppColors.primary,
                ),
                const SizedBox(width: 4),
                Text(
                  isCounselor ? 'Human Counselor' : 'AI',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: isCounselor ? AppColors.verified : AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          if (onTalkToHuman != null)
            IconButton(
              onPressed: onTalkToHuman,
              tooltip: 'Talk to a human',
              visualDensity: VisualDensity.compact,
              icon: const Icon(
                PhosphorIconsFill.userSwitch,
                color: AppColors.verified,
              ),
            ),
          IconButton(
            onPressed: onSos,
            tooltip: 'Emergency SOS',
            icon: const Icon(
              PhosphorIconsFill.firstAidKit,
              color: AppColors.error,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatInputBar extends StatelessWidget {
  const _ChatInputBar({
    required this.controller,
    required this.quickReplies,
    required this.onSend,
  });

  final TextEditingController controller;
  final List<String> quickReplies;
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.claySurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: clayShadows(0.5),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: quickReplies.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                return ActionChip(
                  label: Text(
                    quickReplies[i],
                    style: const TextStyle(fontSize: 12),
                  ),
                  backgroundColor: AppColors.surfaceTint,
                  shape: const StadiumBorder(
                    side: BorderSide(color: AppColors.borderSubtle),
                  ),
                  onPressed: () => onSend(quickReplies[i]),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  decoration: const InputDecoration(
                    hintText: 'Type your message...',
                  ),
                  onSubmitted: onSend,
                ),
              ),
              const SizedBox(width: 8),
              CircleAvatar(
                backgroundColor: AppColors.primary,
                child: IconButton(
                  icon: const Icon(
                    PhosphorIconsFill.paperPlaneRight,
                    color: AppColors.onPrimary,
                  ),
                  onPressed: () => onSend(controller.text),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
