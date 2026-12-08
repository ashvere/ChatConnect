import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../models/journal_entry.dart';
import '../../services/crisis_keyword_detector.dart';
import '../../services/journal_service.dart';
import '../chat/widgets/sos_overlay.dart';
import '../../theme/app_colors.dart';
import '../../widgets/apple_emoji.dart';
import '../../widgets/clay.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/gradient_background.dart';

class JournalScreen extends StatelessWidget {
  const JournalScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    // Opened with go() (e.g. a deep link) there is nothing to pop back
    // to, so both the arrow and the system back button fall back to home.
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
                _JournalHeader(onBack: goBack),
                Expanded(
                  child: Consumer<JournalService>(
                    builder: (context, journal, _) {
                      final entries = journal.entries;
                      if (entries.isEmpty) {
                        return Center(
                          child: Text(
                            'No entries yet. Tap + to write your first one.',
                            style: textTheme.bodyMedium,
                            textAlign: TextAlign.center,
                          ),
                        );
                      }
                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                        itemCount: entries.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 16),
                        itemBuilder: (context, i) => _JournalEntryCard(
                          key: ValueKey(entries[i].id),
                          entry: entries[i],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        floatingActionButton: FloatingActionButton(
          backgroundColor: AppColors.primaryContainer,
          onPressed: () => _openComposer(context),
          child: const Icon(
            PhosphorIconsBold.plus,
            color: AppColors.onPrimaryContainer,
          ),
        ),
      ),
    );
  }

  Future<void> _openComposer(BuildContext context) async {
    final savedWithCrisisLanguage = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _JournalComposerSheet(),
    );
    // Checked on-device only — the entry is not sent anywhere and no
    // counselor alert is raised, so the journal stays private. The student
    // just gets the same SOS contacts the chat shows.
    if (savedWithCrisisLanguage == true && context.mounted) {
      await SosOverlay.show(
        context,
        onConnectCounselor: () => context.go('/chat/session-counselor-1'),
      );
    }
  }
}

class _JournalHeader extends StatelessWidget {
  const _JournalHeader({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            icon: const Icon(
              PhosphorIconsBold.arrowLeft,
              color: AppColors.primary,
            ),
          ),
          const Icon(PhosphorIconsFill.notePencil, color: AppColors.primary),
          const SizedBox(width: 8),
          Text('Journal', style: textTheme.headlineSmall),
        ],
      ),
    );
  }
}

/// A journal entry in the list. Entries with crisis language (the same
/// on-device check that shows the SOS pop-up on save) start covered, so
/// they aren't on display to anyone glancing at the phone or to the
/// student every time they open the journal. The title is covered too.
class _JournalEntryCard extends StatefulWidget {
  const _JournalEntryCard({super.key, required this.entry});

  final JournalEntry entry;

  @override
  State<_JournalEntryCard> createState() => _JournalEntryCardState();
}

class _JournalEntryCardState extends State<_JournalEntryCard> {
  late final bool _sensitive = CrisisKeywordDetector.hasCrisisLanguage(
    '${widget.entry.title}\n${widget.entry.content}',
  );
  bool _revealed = false;

  JournalEntry get entry => widget.entry;

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this entry?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (!await context.read<JournalService>().deleteEntry(entry.id)) {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't delete the entry. Try again.")),
      );
    }
  }

  void _getSupport() => SosOverlay.show(
    context,
    onConnectCounselor: () => context.go('/chat/session-counselor-1'),
  );

  @override
  Widget build(BuildContext context) {
    if (_sensitive && !_revealed) return _buildHidden(context);
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (entry.moodEmoji != null) ...[
                AppleEmoji(entry.moodEmoji!, size: 22),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  entry.title,
                  style: textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.onSurface,
                  ),
                ),
              ),
              Text(
                _formatDate(entry.createdAt),
                style: textTheme.labelMedium?.copyWith(
                  color: AppColors.outline,
                ),
              ),
              IconButton(
                tooltip: 'Delete entry',
                visualDensity: VisualDensity.compact,
                onPressed: _delete,
                icon: const Icon(
                  PhosphorIconsBold.trash,
                  size: 16,
                  color: AppColors.outline,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            entry.content,
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
          ),
          if (_sensitive) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () => setState(() => _revealed = false),
                  icon: const Icon(PhosphorIconsBold.eyeSlash, size: 16),
                  label: const Text('Hide again'),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _getSupport,
                  icon: const Icon(PhosphorIconsFill.heart, size: 16),
                  label: const Text('Get support'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHidden(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    Widget bar(double widthFactor) => FractionallySizedBox(
      widthFactor: widthFactor,
      child: Container(
        height: 10,
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const ClayIconBadge(
                icon: PhosphorIconsFill.lock,
                color: AppColors.clayLavender,
                iconColor: AppColors.clayLavenderInk,
                size: 32,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Hidden entry',
                  style: textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.onSurface,
                  ),
                ),
              ),
              Text(
                _formatDate(entry.createdAt),
                style: textTheme.labelMedium?.copyWith(
                  color: AppColors.outline,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Soft placeholder lines where the text would be.
          bar(1),
          bar(0.85),
          bar(0.55),
          const SizedBox(height: 4),
          Text(
            'This entry is hidden for your privacy.',
            style: textTheme.bodyMedium?.copyWith(fontSize: 13),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => setState(() => _revealed = true),
                  icon: const Icon(PhosphorIconsBold.eye, size: 16),
                  label: const Text('Tap to show'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Clay(
                  color: AppColors.clayRose,
                  borderRadius: 20,
                  depth: 0.5,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: _getSupport,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 13),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            PhosphorIconsFill.heart,
                            size: 16,
                            color: AppColors.clayRoseInk,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Get support',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.clayRoseInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return '$diff days ago';
  }
}

class _JournalComposerSheet extends StatefulWidget {
  const _JournalComposerSheet();

  @override
  State<_JournalComposerSheet> createState() => _JournalComposerSheetState();
}

class _JournalComposerSheetState extends State<_JournalComposerSheet> {
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  String? _selectedMood;
  bool _saving = false;
  String? _error;

  static const _moods = ['😊', '😐', '😔', '😡', '😰'];

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();
    if (title.isEmpty || content.isEmpty || _saving) return;
    setState(() => _saving = true);
    final crisis = CrisisKeywordDetector.hasCrisisLanguage('$title\n$content');
    final saved = await context.read<JournalService>().addEntry(
      title: title,
      content: content,
      moodEmoji: _selectedMood,
    );
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop(crisis);
      return;
    }
    // Keep the text so it isn't lost, and still offer help.
    setState(() {
      _saving = false;
      _error = "Couldn't save this entry on your phone. Please try again.";
    });
    if (crisis) {
      await SosOverlay.show(
        context,
        onConnectCounselor: () => context.go('/chat/session-counselor-1'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        decoration: const BoxDecoration(
          color: AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'New journal entry',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(hintText: 'Title'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _contentController,
              minLines: 4,
              maxLines: 8,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText:
                    "What's on your mind? Write in English, Filipino, "
                    'Hiligaynon — or mix them, any way that feels natural.',
                hintMaxLines: 3,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                for (final mood in _moods)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _MoodPickerChip(
                      emoji: mood,
                      selected: _selectedMood == mood,
                      onTap: () => setState(() => _selectedMood = mood),
                    ),
                  ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppColors.error)),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                child: const Text('Save entry'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MoodPickerChip extends StatelessWidget {
  const _MoodPickerChip({
    required this.emoji,
    required this.selected,
    required this.onTap,
  });

  final String emoji;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primaryContainer.withValues(alpha: 0.3)
              : Colors.white.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.primaryContainer : Colors.transparent,
          ),
        ),
        child: AppleEmoji(emoji, size: 26),
      ),
    );
  }
}
