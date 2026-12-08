import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../constants/mental_health_quotes.dart';
import '../../models/chat_session.dart';
import '../../services/auth_service.dart';
import '../../services/chat_repository.dart';
import '../../services/goals_service.dart';
import '../../services/home_widget_service.dart';
import '../../services/mood_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/apple_emoji.dart';
import '../../widgets/breathing_exercise.dart';
import '../../widgets/clay.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/gradient_background.dart';
import '../../widgets/interactive_mascot.dart';
import '../../widgets/speech_bubble.dart';
import '../chat/widgets/sos_overlay.dart';
import 'widgets/check_in_sheet.dart';
import 'widgets/dashboard_fab.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  /// Opens the check-in sheet from outside this screen, e.g. when a daily
  /// reminder is tapped.
  static Future<void> openCheckIn(BuildContext context) {
    final mood = context.read<MoodService>();
    final current = mood.entries.isEmpty ? null : mood.entries.first.moodLabel;
    return _openCheckIn(context, mood, current);
  }

  /// Opens the check-in sheet; the saved check-in is logged like an emoji
  /// tap (plus its note), then routes to whatever next step was picked.
  static Future<void> _openCheckIn(
    BuildContext context,
    MoodService mood,
    String? currentMood,
  ) async {
    final result = await CheckInSheet.show(
      context,
      initialMood: currentMood,
      onSave: (m, note) {
        mood.logMood(m.emoji, m.label, note: note);
        HomeWidgetService.pushLatestMood(m.label);
        _mascotKey.currentState?.reactToMood(m.label);
      },
    );
    if (result == null || !context.mounted) return;
    if (result.crisisLanguage) {
      // On-device only, like the journal: no alert is sent; the student
      // gets the same SOS contacts the chat shows.
      await SosOverlay.show(
        context,
        onConnectCounselor: () => context.go('/chat/session-counselor-1'),
      );
      return;
    }
    switch (result.nextStep) {
      case CheckInNextStep.kai:
        context.go('/chat/session-kai-main');
      case CheckInNextStep.journal:
        context.push('/journal');
      case CheckInNextStep.breathing:
        BreathingExercise.show(context);
      case CheckInNextStep.counselor:
        context.go('/chat/session-counselor-1');
      case null:
        break;
    }
  }

  /// Lets the dashboard drive the mascot imperatively — e.g.
  /// `_mascotKey.currentState?.playSuccessAnimation();` after a journal
  /// entry saves, or `.startBreathingExercise()` from a calm-down action.
  /// Static (rather than an instance field) so it survives this being a
  /// `const` widget rebuilt by `context.watch` without becoming a new key
  /// each time.
  static final _mascotKey = GlobalKey<InteractiveMascotState>();

  /// Starts the mascot's breathing-exercise animation from outside this
  /// screen — e.g. when Kai hands off a "START_BREATHING" action from chat.
  /// Call shortly after navigating here so the mascot's state has attached.
  static void triggerBreathingExercise() {
    _mascotKey.currentState?.startBreathingExercise();
  }

  /// Time-of-day greeting; matches the home screen widget's.
  static String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 5) return 'Hi';
    if (hour < 12) return 'Good morning';
    if (hour < 18) return 'Good afternoon';
    return 'Good evening';
  }

  /// Plays the mascot's reaction to [label] from outside this screen — e.g.
  /// when a mood is logged from the home screen widget.
  static void reactToMood(String label) {
    _mascotKey.currentState?.reactToMood(label);
  }

  /// Maps the dashboard's 5-way mood log onto the mascot's coarser motion
  /// register: Angry reads as wound-up/tense like Anxious rather than the
  /// slow stillness of Heavy, which is reserved for Sad.
  static MascotMood _mascotMoodFor(String? label) => switch (label) {
    'Happy' => MascotMood.peaceful,
    'Sad' => MascotMood.heavy,
    'Angry' || 'Anxious' => MascotMood.anxious,
    _ => MascotMood.neutral,
  };

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final user = context.watch<AuthService>().currentUser;
    final mood = context.watch<MoodService>();
    final moodLabel = mood.entries.isEmpty
        ? null
        : mood.entries.first.moodLabel;

    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          bottom: false,
          // Translucent so it never steals taps/swipes from the content
          // below — it only observes them, to make the mascot (see
          // InteractiveMascotState.lookAt) tilt toward wherever the user
          // touches the screen, simulating it "watching" them.
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (event) =>
                _mascotKey.currentState?.lookAt(event.position),
            onPointerMove: (event) =>
                _mascotKey.currentState?.lookAt(event.position),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 140),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_greeting()}, ${user?.fullName ?? 'friend'}!',
                            style: textTheme.headlineSmall,
                          ),
                          Text(
                            'How are you feeling today?',
                            style: textTheme.labelMedium,
                          ),
                        ],
                      ),
                    ),
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: Colors.white,
                      backgroundImage: user?.avatarUrl != null
                          ? NetworkImage(user!.avatarUrl!)
                          : null,
                      child: user?.avatarUrl == null
                          ? const Icon(
                              PhosphorIconsFill.user,
                              color: AppColors.onSurfaceVariant,
                            )
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _QuoteOfTheDayCard(
                  mascotKey: _mascotKey,
                  moodLabel: moodLabel,
                  moodState: _mascotMoodFor(moodLabel),
                ),
                const SizedBox(height: 24),
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'How are you feeling right now?',
                        style: textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 16),
                      // All moods fit inside the card: buttons shrink on
                      // narrow phones instead of spilling past its edge.
                      LayoutBuilder(
                        builder: (context, box) => Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (final m in moodOptions)
                              _MoodButton(
                                size:
                                    ((box.maxWidth -
                                                8 * (moodOptions.length - 1)) /
                                            moodOptions.length)
                                        .clamp(40.0, 56.0),
                                emoji: m.emoji,
                                label: m.label,
                                color: m.color,
                                selected: moodLabel == m.label,
                                onTap: () {
                                  // A light tap for upbeat moods, a softer
                                  // click for low ones.
                                  if (m.label == 'Happy' || m.label == 'Okay') {
                                    HapticFeedback.lightImpact();
                                  } else {
                                    HapticFeedback.selectionClick();
                                  }
                                  mood.logMood(m.emoji, m.label);
                                  HomeWidgetService.pushLatestMood(m.label);
                                  _mascotKey.currentState?.reactToMood(m.label);
                                },
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Take 1 minute to check in',
                              style: textTheme.labelMedium,
                            ),
                          ),
                          ElevatedButton.icon(
                            onPressed: () =>
                                _openCheckIn(context, mood, moodLabel),
                            icon: const Icon(
                              PhosphorIconsBold.arrowRight,
                              size: 16,
                            ),
                            label: const Text('Check-in!'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                GlassCard(
                  color: AppColors.clayLavender,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const CircleAvatar(
                            backgroundColor: AppColors.claySurface,
                            backgroundImage: AssetImage('assets/pfp.png'),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Kai', style: textTheme.headlineSmall),
                              Row(
                                children: [
                                  const CircleAvatar(
                                    radius: 3,
                                    backgroundColor: AppColors.clayMintInk,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Online - ready to help',
                                    style: textTheme.labelMedium?.copyWith(
                                      color: AppColors.clayMintInk,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.claySurface,
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: clayShadows(
                            0.4,
                            AppColors.primaryContainer,
                          ),
                        ),
                        child: Text(
                          '"Hi! I\'m here to listen and support you. Is '
                          'there something on your mind today?"',
                          style: textTheme.bodyMedium?.copyWith(
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () => context.go('/chat/session-kai-main'),
                          icon: const Icon(PhosphorIconsFill.chatCircle),
                          label: const Text('Start Chatting'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        icon: PhosphorIconsFill.fire,
                        color: AppColors.clayPeach,
                        iconColor: AppColors.clayPeachInk,
                        value: '${mood.streakDays}',
                        label: 'Days Streak',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StatCard(
                        icon: PhosphorIconsFill.checkCircle,
                        color: AppColors.clayMint,
                        iconColor: AppColors.clayMintInk,
                        value: '${context.watch<GoalsService>().doneCount}',
                        label: 'Goals Done',
                        onTap: () => context.push('/goals'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StatCard(
                        icon: PhosphorIconsFill.heart,
                        color: AppColors.clayRose,
                        iconColor: AppColors.clayRoseInk,
                        // "–" until the first check-in of the week.
                        value: mood.moodScorePercent == null
                            ? '–'
                            : '${mood.moodScorePercent}%',
                        label: 'Mood Score',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Recent Conversations',
                      style: textTheme.headlineSmall,
                    ),
                    TextButton(
                      onPressed: () => context.go('/chat'),
                      child: const Text('View All'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                FutureBuilder(
                  future: context.read<ChatRepository>().getSessions(),
                  builder: (context, snapshot) {
                    final sessions = snapshot.data ?? const [];
                    return Column(
                      children: [
                        for (final s in sessions)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _ConversationTile(session: s),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      // This screen is nested inside AppShell's own Scaffold, so a default-
      // positioned FAB lands at the absolute screen bottom — underneath
      // AppShell's persistent bottom nav bar. Push it up to clear that bar.
      floatingActionButton: const Padding(
        padding: EdgeInsets.only(bottom: 96),
        child: DashboardFab(),
      ),
    );
  }
}

class _QuoteOfTheDayCard extends StatelessWidget {
  const _QuoteOfTheDayCard({
    this.mascotKey,
    this.moodLabel,
    this.moodState = MascotMood.neutral,
  });

  final GlobalKey<InteractiveMascotState>? mascotKey;
  final String? moodLabel;
  final MascotMood moodState;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final quote = MentalHealthQuotes.forMood(moodLabel);
    return GlassCard(
      color: AppColors.clayPeach,
      padding: const EdgeInsets.fromLTRB(20, 20, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                PhosphorIconsFill.quotes,
                color: AppColors.clayPeachInk,
              ),
              const SizedBox(width: 8),
              Text(
                moodLabel == null ? 'Quote of the day' : 'A quote for you',
                style: textTheme.labelMedium?.copyWith(
                  color: AppColors.clayPeachInk,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // The capybara "says" the quote: the bubble's tail points right
          // into the half-body mascot, which peeks up from the card's
          // bottom edge and changes its face with the logged mood.
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        child: SpeechBubble(
                          key: ValueKey(quote.text),
                          text: quote.text,
                          tailSide: BubbleTailSide.right,
                          maxWidth: double.infinity,
                          fontSize: 14,
                          premium: true,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          '— ${quote.author}',
                          style: textTheme.labelMedium?.copyWith(
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InteractiveMascot(
                key: mascotKey,
                size: 104,
                halfBody: true,
                moodLabel: moodLabel,
                moodState: moodState,
                enableSpeechBubble: false,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MoodButton extends StatelessWidget {
  const _MoodButton({
    required this.emoji,
    required this.label,
    required this.color,
    required this.onTap,
    this.selected = false,
    this.size = 56,
  });

  final String emoji;
  final String label;
  final Color color;
  final VoidCallback onTap;

  /// Width and height of the button; the emoji scales with it.
  final double size;

  /// The mood logged most recently — shown pressed into the card.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox.square(
          dimension: size,
          child: Clay(
            borderRadius: size * 0.4,
            depth: 0.7,
            inset: selected,
            color: color,
            padding: EdgeInsets.all(size * 0.2),
            child: AnimatedScale(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              scale: selected ? 0.9 : 1,
              child: Center(child: AppleEmoji(emoji, size: size * 0.57)),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.color,
    required this.iconColor,
    required this.value,
    required this.label,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final Color iconColor;
  final String value;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final card = GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 16),
      borderRadius: 24,
      child: Column(
        children: [
          ClayIconBadge(
            icon: icon,
            color: color,
            iconColor: iconColor,
            size: 40,
          ),
          const SizedBox(height: 8),
          Text(value, style: textTheme.headlineSmall),
          Text(
            label.toUpperCase(),
            textAlign: TextAlign.center,
            style: textTheme.labelMedium?.copyWith(fontSize: 9),
          ),
        ],
      ),
    );
    final tap = onTap;
    return tap == null
        ? card
        : GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: tap,
            child: card,
          );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({required this.session});

  final ChatSession session;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isAi = session.type == ChatSessionType.ai;
    return GlassCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(14),
      child: InkWell(
        onTap: () => context.go('/chat/${session.id}'),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: isAi
                  ? AppColors.clayLavender
                  : AppColors.verifiedContainer,
              backgroundImage: isAi ? const AssetImage('assets/pfp.png') : null,
              child: isAi
                  ? null
                  : const Icon(
                      PhosphorIconsFill.user,
                      color: AppColors.verified,
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    session.title,
                    style: textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.onSurface,
                    ),
                  ),
                  Text(
                    session.lastMessagePreview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: isAi
                    ? AppColors.clayLavender
                    : AppColors.verifiedContainer,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                isAi ? 'AI' : 'Counselor',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: isAi ? AppColors.clayLavenderInk : AppColors.verified,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
