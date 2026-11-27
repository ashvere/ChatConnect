import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../services/crisis_keyword_detector.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/apple_emoji.dart';
import '../../../widgets/clay.dart';

typedef MoodOption = ({String emoji, String label, Color color});

/// The dashboard's 5-way mood set, shared by the emoji row and the
/// check-in sheet so both stay in sync.
const moodOptions = <MoodOption>[
  (emoji: '😊', label: 'Happy', color: AppColors.clayButter),
  (emoji: '😐', label: 'Okay', color: AppColors.clayMint),
  (emoji: '😔', label: 'Sad', color: AppColors.claySky),
  (emoji: '😡', label: 'Angry', color: AppColors.clayPeach),
  (emoji: '😰', label: 'Anxious', color: AppColors.clayLavender),
];

bool _isLowMood(String? label) =>
    label == 'Sad' || label == 'Angry' || label == 'Anxious';

/// Where the student chose to go after saving a check-in.
enum CheckInNextStep { kai, journal, breathing, counselor }

class CheckInResult {
  const CheckInResult({this.crisisLanguage = false, this.nextStep});

  /// The note matched [CrisisKeywordDetector]; the caller shows the SOS
  /// contacts (checked on-device only, like the journal).
  final bool crisisLanguage;
  final CheckInNextStep? nextStep;
}

/// "Take 1 minute to check in": pick a mood, optionally say what's behind
/// it, then choose a next step (Kai, journal, breathing, or the counselor).
class CheckInSheet extends StatefulWidget {
  const CheckInSheet({super.key, this.initialMood, required this.onSave});

  /// Pre-selects the mood the student last logged, if any.
  final String? initialMood;

  /// Logs the check-in. Called once, when the student taps Save.
  final void Function(MoodOption mood, String? note) onSave;

  static Future<CheckInResult?> show(
    BuildContext context, {
    String? initialMood,
    required void Function(MoodOption mood, String? note) onSave,
  }) {
    return showModalBottomSheet<CheckInResult>(
      context: context,
      // Above the shell's bottom nav bar, not inside the tab's navigator.
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CheckInSheet(initialMood: initialMood, onSave: onSave),
    );
  }

  @override
  State<CheckInSheet> createState() => _CheckInSheetState();
}

enum _Stage { form, nextSteps }

class _CheckInSheetState extends State<CheckInSheet> {
  final _note = TextEditingController();
  late String? _mood = widget.initialMood;
  _Stage _stage = _Stage.form;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _save() {
    final mood = moodOptions.firstWhere((m) => m.label == _mood);
    final note = _note.text.trim();
    widget.onSave(mood, note.isEmpty ? null : note);
    HapticFeedback.lightImpact();
    if (note.isNotEmpty && CrisisKeywordDetector.hasCrisisLanguage(note)) {
      Navigator.pop(context, const CheckInResult(crisisLanguage: true));
      return;
    }
    setState(() => _stage = _Stage.nextSteps);
  }

  void _finish(CheckInNextStep? step) =>
      Navigator.pop(context, CheckInResult(nextStep: step));

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: AppColors.outlineVariant,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text('Daily check-in', style: textTheme.headlineSmall),
                const SizedBox(height: 16),
                AnimatedSize(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: switch (_stage) {
                      _Stage.form => _buildForm(textTheme),
                      _Stage.nextSteps => _buildNextSteps(textTheme),
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildForm(TextTheme textTheme) {
    return Column(
      key: const ValueKey('form'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('How are you feeling?', style: textTheme.bodyLarge),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final m in moodOptions)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Tooltip(
                    message: m.label,
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _mood = m.label);
                      },
                      child: Clay(
                        borderRadius: 20,
                        depth: 0.6,
                        inset: _mood == m.label,
                        color: m.color,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Column(
                          children: [
                            AnimatedScale(
                              duration: const Duration(milliseconds: 200),
                              scale: _mood == m.label ? 0.9 : 1,
                              child: AppleEmoji(m.emoji, size: 30),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              m.label,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: _mood == m.label
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        Text("What's behind it? (optional)", style: textTheme.bodyLarge),
        const SizedBox(height: 10),
        TextField(
          controller: _note,
          minLines: 2,
          maxLines: 4,
          maxLength: 280,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'A few words about your day…',
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _mood == null ? null : _save,
            child: const Text('Save check-in'),
          ),
        ),
      ],
    );
  }

  Widget _buildNextSteps(TextTheme textTheme) {
    final low = _isLowMood(_mood);
    final kai = _StepTile(
      icon: PhosphorIconsFill.chatCircle,
      color: AppColors.clayLavender,
      iconColor: AppColors.clayLavenderInk,
      label: 'Talk to Kai',
      onTap: () => _finish(CheckInNextStep.kai),
    );
    final journal = _StepTile(
      icon: PhosphorIconsFill.notePencil,
      color: AppColors.clayButter,
      iconColor: AppColors.clayButterInk,
      label: 'Write in your journal',
      onTap: () => _finish(CheckInNextStep.journal),
    );
    final breathe = _StepTile(
      icon: PhosphorIconsFill.wind,
      color: AppColors.claySky,
      iconColor: AppColors.claySkyInk,
      label: 'Breathing exercise · 1 min',
      onTap: () => _finish(CheckInNextStep.breathing),
    );
    final counselor = _StepTile(
      icon: PhosphorIconsFill.user,
      color: AppColors.verifiedContainer,
      iconColor: AppColors.verified,
      label: 'Talk to Ms. Aurine',
      onTap: () => _finish(CheckInNextStep.counselor),
    );
    // Low moods lead with calming down and reaching out.
    final steps = low
        ? [breathe, kai, counselor, journal]
        : [kai, journal, breathe, counselor];

    return Column(
      key: const ValueKey('next'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const ClayIconBadge(
              icon: PhosphorIconsFill.checkCircle,
              color: AppColors.clayMint,
              iconColor: AppColors.clayMintInk,
              size: 36,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _thanksFor(_mood),
                style: textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text('Want to do something next?', style: textTheme.bodyMedium),
        const SizedBox(height: 12),
        for (final s in steps)
          Padding(padding: const EdgeInsets.only(bottom: 10), child: s),
        Center(
          child: TextButton(
            onPressed: () => _finish(null),
            child: const Text("I'm good for now"),
          ),
        ),
      ],
    );
  }

  static String _thanksFor(String? mood) => switch (mood) {
    'Happy' => 'Love that! Keep it going.',
    'Okay' => 'Thanks for checking in.',
    'Sad' => 'Thank you for sharing. That took courage.',
    'Angry' => "It's okay to feel that. Let's let some of it out.",
    'Anxious' => "Thanks for telling me. Let's slow things down.",
    _ => 'Check-in saved.',
  };
}

class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.icon,
    required this.color,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Clay(
      borderRadius: 22,
      depth: 0.6,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClayIconBadge(
                icon: icon,
                color: color,
                iconColor: iconColor,
                size: 38,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
              const Icon(
                PhosphorIconsBold.caretRight,
                color: AppColors.inkSoft,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
