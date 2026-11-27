import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../theme/app_colors.dart';
import 'clay.dart';

/// One step of a breathing pattern. [size] is where the guide circle ends
/// up by the end of the step: 1 = full lungs, 0 = empty.
class _Phase {
  const _Phase(this.label, this.seconds, this.size);

  final String label;
  final int seconds;
  final double size;
}

class _Technique {
  const _Technique({
    required this.name,
    required this.tag,
    required this.summary,
    required this.steps,
    required this.phases,
    required this.rounds,
    required this.color,
    required this.ink,
    required this.icon,
  });

  final String name;

  /// What it's good for, shown as a small chip.
  final String tag;
  final String summary;

  /// Plain-language how-to, shown before starting.
  final List<String> steps;
  final List<_Phase> phases;

  /// Rounds for about a minute of practice.
  final int rounds;
  final Color color;
  final Color ink;
  final IconData icon;

  int get roundSeconds => phases.fold(0, (sum, p) => sum + p.seconds);
}

const _techniques = [
  _Technique(
    name: 'Box breathing',
    tag: 'Focus',
    summary: 'Four equal counts. Steadies your mind before an exam or talk.',
    steps: [
      'Breathe in through your nose for 4.',
      'Hold your breath for 4.',
      'Breathe out slowly through your mouth for 4.',
      'Hold, lungs empty, for 4.',
    ],
    phases: [
      _Phase('Breathe in', 4, 1),
      _Phase('Hold', 4, 1),
      _Phase('Breathe out', 4, 0),
      _Phase('Hold', 4, 0),
    ],
    rounds: 4,
    color: AppColors.claySky,
    ink: AppColors.claySkyInk,
    icon: PhosphorIconsFill.square,
  ),
  _Technique(
    name: '4-7-8 breathing',
    tag: 'Sleep',
    summary: 'A long hold and longer exhale. Helps you relax and fall asleep.',
    steps: [
      'Breathe in quietly through your nose for 4.',
      'Hold your breath for 7.',
      'Breathe out through your mouth with a soft "whoosh" for 8.',
    ],
    phases: [
      _Phase('Breathe in', 4, 1),
      _Phase('Hold', 7, 1),
      _Phase('Breathe out', 8, 0),
    ],
    rounds: 4,
    color: AppColors.clayLavender,
    ink: AppColors.clayLavenderInk,
    icon: PhosphorIconsFill.moon,
  ),
  _Technique(
    name: 'Calm breathing',
    tag: 'Anxiety',
    summary: 'Breathe out longer than you breathe in. A quick reset.',
    steps: [
      'Breathe in through your nose for 4, letting your belly rise.',
      'Breathe out slowly through your mouth for 6.',
      'Keep your shoulders relaxed and let the out-breath be gentle.',
    ],
    phases: [_Phase('Breathe in', 4, 1), _Phase('Breathe out', 6, 0)],
    rounds: 6,
    color: AppColors.clayMint,
    ink: AppColors.clayMintInk,
    icon: PhosphorIconsFill.leaf,
  ),
];

/// Pop-up breathing exercise: shows ways to breathe with simple steps,
/// then guides the student through the one they pick.
class BreathingExercise extends StatefulWidget {
  const BreathingExercise({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      barrierColor: AppColors.ink.withValues(alpha: 0.45),
      builder: (_) => const BreathingExercise(),
    );
  }

  @override
  State<BreathingExercise> createState() => _BreathingExerciseState();
}

class _BreathingExerciseState extends State<BreathingExercise> {
  _Technique? _selected;
  bool _running = false;

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Clay(
          color: AppColors.background,
          borderRadius: 32,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: selected == null
                  ? _buildMenu(context)
                  : _running
                  ? _Guide(
                      key: ValueKey('guide-${selected.name}'),
                      technique: selected,
                      onClose: () => Navigator.pop(context),
                    )
                  : _buildSteps(context, selected),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, String title, {VoidCallback? onBack}) {
    return Row(
      children: [
        if (onBack != null)
          IconButton(
            onPressed: onBack,
            icon: const Icon(PhosphorIconsBold.arrowLeft),
            tooltip: 'Back',
          ),
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.headlineSmall),
        ),
        IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(PhosphorIconsBold.x, color: AppColors.inkSoft),
          tooltip: 'Close',
        ),
      ],
    );
  }

  Widget _buildMenu(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      key: const ValueKey('menu'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(context, 'Ways to breathe'),
        Text(
          'Pick one to try. Each takes about a minute.',
          style: textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              children: [
                for (final t in _techniques)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _TechniqueCard(
                      technique: t,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _selected = t);
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSteps(BuildContext context, _Technique t) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      key: ValueKey('steps-${t.name}'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(
          context,
          t.name,
          onBack: () => setState(() => _selected = null),
        ),
        Text(t.summary, style: textTheme.bodyMedium),
        const SizedBox(height: 16),
        Clay(
          inset: true,
          depth: 0.6,
          color: AppColors.clayWell,
          borderRadius: 22,
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              for (var i = 0; i < t.steps.length; i++)
                Padding(
                  padding: EdgeInsets.only(
                    bottom: i == t.steps.length - 1 ? 0 : 12,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: t.color,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: t.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            t.steps[i],
                            style: textTheme.bodyLarge?.copyWith(fontSize: 15),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Repeat ${t.rounds} times. If you feel dizzy, stop and breathe normally.',
          style: textTheme.bodyMedium?.copyWith(fontSize: 13),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () {
              HapticFeedback.lightImpact();
              setState(() => _running = true);
            },
            icon: const Icon(PhosphorIconsFill.play),
            label: const Text('Start'),
          ),
        ),
      ],
    );
  }
}

class _TechniqueCard extends StatelessWidget {
  const _TechniqueCard({required this.technique, required this.onTap});

  final _Technique technique;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = technique;
    final textTheme = Theme.of(context).textTheme;
    final pattern = t.phases
        .map((p) => '${p.label.replaceFirst('Breathe ', '')} ${p.seconds}')
        .map((s) => s[0].toUpperCase() + s.substring(1))
        .join(' · ');
    return Clay(
      borderRadius: 24,
      depth: 0.7,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClayIconBadge(
                icon: t.icon,
                color: t.color,
                iconColor: t.ink,
                size: 44,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            t.name,
                            style: textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: t.color,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            t.tag,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: t.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(t.summary, style: textTheme.bodyMedium),
                    const SizedBox(height: 6),
                    Text(
                      pattern,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: t.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Animated guide for one technique: a clay circle that fills on the
/// in-breath and empties on the out-breath, with the phase name and a
/// seconds countdown.
class _Guide extends StatefulWidget {
  const _Guide({super.key, required this.technique, required this.onClose});

  final _Technique technique;
  final VoidCallback onClose;

  @override
  State<_Guide> createState() => _GuideState();
}

class _GuideState extends State<_Guide> with SingleTickerProviderStateMixin {
  late final _Technique t = widget.technique;
  late final AnimationController _controller =
      AnimationController(
          vsync: this,
          duration: Duration(seconds: t.roundSeconds),
        )
        ..addStatusListener(_onStatus)
        ..forward();
  int _round = 1;
  bool _finished = false;
  int _lastPhase = -1;

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    if (_round >= t.rounds) {
      HapticFeedback.mediumImpact();
      setState(() => _finished = true);
      return;
    }
    setState(() => _round++);
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Current phase index, seconds left in it, and the circle size (0..1).
  ({int index, int secondsLeft, double size}) _state(double value) {
    final elapsed = value * t.roundSeconds;
    var start = 0.0;
    var from = t.phases.last.size;
    for (var i = 0; i < t.phases.length; i++) {
      final p = t.phases[i];
      final end = start + p.seconds;
      if (elapsed < end || i == t.phases.length - 1) {
        final progress = ((elapsed - start) / p.seconds).clamp(0.0, 1.0);
        final size =
            from + (p.size - from) * Curves.easeInOutSine.transform(progress);
        return (
          index: i,
          secondsLeft: (end - elapsed).ceil().clamp(1, p.seconds),
          size: size,
        );
      }
      from = p.size;
      start = end;
    }
    return (index: 0, secondsLeft: 0, size: 0);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: Text(t.name, style: textTheme.headlineSmall)),
            IconButton(
              onPressed: widget.onClose,
              icon: const Icon(PhosphorIconsBold.x, color: AppColors.inkSoft),
              tooltip: 'Close',
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 240,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final s = _state(_controller.value);
              if (s.index != _lastPhase) {
                // A soft tick at each change of phase, so it can be followed
                // with eyes closed.
                if (_lastPhase != -1 && !_finished) {
                  HapticFeedback.selectionClick();
                }
                _lastPhase = s.index;
              }
              final scale = _finished ? 0.7 : 0.45 + 0.55 * s.size;
              return Center(
                child: Clay(
                  shape: BoxShape.circle,
                  color: t.color,
                  child: SizedBox(
                    width: 220 * scale,
                    height: 220 * scale,
                    child: Center(
                      child: Text(
                        _finished ? '✓' : '${s.secondsLeft}',
                        style: TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.w700,
                          color: t.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Text(
            _finished
                ? 'Nice work.'
                : '${t.phases[_state(_controller.value).index].label}…',
            style: textTheme.headlineSmall,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _finished
              ? 'Notice how your body feels now.'
              : 'Round $_round of ${t.rounds}',
          style: textTheme.bodyMedium,
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: _finished
              ? ElevatedButton(
                  onPressed: widget.onClose,
                  child: const Text('Done'),
                )
              : TextButton(
                  onPressed: widget.onClose,
                  child: const Text('Stop'),
                ),
        ),
      ],
    );
  }
}
