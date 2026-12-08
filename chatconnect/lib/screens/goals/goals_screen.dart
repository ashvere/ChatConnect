import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../services/goals_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/clay.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/gradient_background.dart';

/// Small personal wellbeing goals the student sets and checks off. The
/// dashboard's "Goals Done" counts the checked ones.
class GoalsScreen extends StatelessWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final service = context.watch<GoalsService>();
    final goals = service.goals;
    void goBack() =>
        context.canPop() ? context.pop() : context.go('/dashboard');

    return PopScope(
      canPop: context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/dashboard');
      },
      child: Scaffold(
        body: GradientBackground(
          child: SafeArea(
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      bottom: BorderSide(color: AppColors.borderSubtle),
                    ),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: goBack,
                        icon: const Icon(
                          PhosphorIconsBold.arrowLeft,
                          color: AppColors.primary,
                        ),
                      ),
                      const Icon(
                        PhosphorIconsFill.cursorClick,
                        color: AppColors.clayMintInk,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text('Goals', style: textTheme.headlineSmall),
                      ),
                      Text(
                        '${service.doneCount} done',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.clayMintInk,
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
                    children: [
                      GlassCard(
                        color: AppColors.clayMint,
                        child: Text(
                          'Set small, kind goals for yourself. Tick them off '
                          'when you finish. They stay on this phone.',
                          style: textTheme.bodyMedium,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (goals.isEmpty) ...[
                        Text(
                          'IDEAS TO START',
                          style: textTheme.labelMedium?.copyWith(
                            letterSpacing: 1.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final s in GoalsService.suggestions)
                              ActionChip(
                                avatar: const Icon(
                                  PhosphorIconsBold.plus,
                                  size: 14,
                                ),
                                label: Text(s),
                                onPressed: () => service.add(s),
                              ),
                          ],
                        ),
                      ],
                      for (final g in goals)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _GoalTile(goal: g),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: AppColors.primaryContainer,
          foregroundColor: AppColors.onPrimaryContainer,
          onPressed: () => _addGoal(context),
          icon: const Icon(PhosphorIconsBold.plus),
          label: const Text('New goal'),
        ),
      ),
    );
  }

  Future<void> _addGoal(BuildContext context) async {
    final service = context.read<GoalsService>();
    final title = await showDialog<String>(
      context: context,
      builder: (context) => const _NewGoalDialog(),
    );
    if (title != null) service.add(title);
  }
}

class _GoalTile extends StatelessWidget {
  const _GoalTile({required this.goal});

  final Goal goal;

  @override
  Widget build(BuildContext context) {
    final service = context.read<GoalsService>();
    return Dismissible(
      key: ValueKey(goal.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(PhosphorIconsFill.trash, color: AppColors.error),
      ),
      onDismissed: (_) => service.remove(goal.id),
      child: Clay(
        borderRadius: 18,
        color: goal.done ? AppColors.clayWell : AppColors.claySurface,
        padding: EdgeInsets.zero,
        child: CheckboxListTile(
          value: goal.done,
          onChanged: (_) => service.toggle(goal.id),
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: AppColors.clayMintInk,
          title: Text(
            goal.title,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: goal.done ? AppColors.inkSoft : AppColors.ink,
              decoration: goal.done ? TextDecoration.lineThrough : null,
            ),
          ),
          subtitle: goal.done ? const Text('Done 🎉') : null,
        ),
      ),
    );
  }
}

class _NewGoalDialog extends StatefulWidget {
  const _NewGoalDialog();

  @override
  State<_NewGoalDialog> createState() => _NewGoalDialogState();
}

class _NewGoalDialogState extends State<_NewGoalDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final t = _controller.text.trim();
    if (t.isNotEmpty) Navigator.pop(context, t);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New goal'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'e.g. Take a 10-minute walk',
            ),
            onSubmitted: (_) => _submit(),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in GoalsService.suggestions.take(4))
                ActionChip(
                  label: Text(s, style: const TextStyle(fontSize: 12)),
                  onPressed: () => Navigator.pop(context, s),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(onPressed: _submit, child: const Text('Add')),
      ],
    );
  }
}
