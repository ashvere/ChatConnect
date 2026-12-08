import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../router/app_router.dart' show counselorSessionId;
import '../../services/auth_service.dart';
import '../../services/emergency_contact_service.dart';
import '../../services/kai_settings.dart';
import '../../theme/app_colors.dart';
import '../../widgets/clay.dart';
import 'danger_actions.dart';
import 'edit_profile_sheet.dart';
import 'reminder_setting.dart';

/// The pages behind the Profile tab's settings rows. Each is a bottom
/// sheet so the student stays on Profile. Keep the text to what the app
/// actually does (see TermsOfCare).

Future<void> _sheet(
  BuildContext context, {
  required String title,
  required IconData icon,
  required Color color,
  required Color ink,
  required List<Widget> Function(BuildContext sheetContext) children,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AppColors.background,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (sheetContext) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.75,
    minChildSize: 0.4,
    maxChildSize: 0.95,
    builder: (context, scroll) => ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        Center(
          child: Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.outlineVariant,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            ClayIconBadge(icon: icon, color: color, iconColor: ink, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ...children(sheetContext),
      ],
    ),
  ),
);

/// A labelled fact, e.g. "Email · ana@wvsu.edu.ph".
class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: const TextStyle(color: AppColors.inkSoft, fontSize: 13),
          ),
        ),
        Expanded(
          child: Text(
            value.isEmpty ? 'Not set' : value,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
        ),
      ],
    ),
  );
}

/// A ticked point in an explanation.
class _Point extends StatelessWidget {
  const _Point(this.text, {this.icon = PhosphorIconsFill.checkCircle});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.verified),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(height: 1.35))),
      ],
    ),
  );
}

/// A tappable action row inside a sheet.
class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.error : AppColors.ink;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Clay(
        borderRadius: 16,
        padding: EdgeInsets.zero,
        child: ListTile(
          leading: Icon(icon, color: color),
          title: Text(
            label,
            style: TextStyle(color: color, fontWeight: FontWeight.w600),
          ),
          subtitle: subtitle == null ? null : Text(subtitle!),
          trailing: Icon(PhosphorIconsBold.caretRight, color: color),
          onTap: onTap,
        ),
      ),
    );
  }
}

/// Closes the sheet, then runs [then] with the Profile page's context.
VoidCallback _closeThen(BuildContext sheetContext, void Function() then) => () {
  Navigator.pop(sheetContext);
  then();
};

// ------------------------------------------------------------------ Account

Future<void> showAccountSettings(BuildContext context) {
  final auth = context.read<AuthService>();
  return _sheet(
    context,
    title: 'Account Settings',
    icon: PhosphorIconsFill.gearSix,
    color: AppColors.claySky,
    ink: AppColors.claySkyInk,
    children: (sheet) {
      final user = auth.currentUser;
      if (user == null) return [const Text('You are not signed in.')];
      return [
        Clay(
          borderRadius: 20,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              _InfoRow('Full name', user.fullName),
              _InfoRow('Email', user.email),
              _InfoRow('School ID', user.studentId),
              _InfoRow('Course', user.course),
              _InfoRow('Gender', user.gender?.label ?? ''),
              _InfoRow(
                'Birthday',
                user.birthday == null
                    ? ''
                    : DateFormat.yMMMMd().format(user.birthday!),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _Action(
          icon: PhosphorIconsBold.pencilSimple,
          label: 'Edit profile',
          subtitle: 'Name, course, gender and birthday',
          onTap: _closeThen(sheet, () async {
            final saved = await EditProfileSheet.show(context, user);
            if (saved == true && context.mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('Profile updated.')));
            }
          }),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 4, 4, 12),
          child: Text(
            'Your email and school ID can only be changed by the WVSU '
            'Guidance Office.',
            style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
          ),
        ),
        _Action(
          icon: PhosphorIconsFill.signOut,
          label: 'Log out',
          danger: true,
          onTap: _closeThen(sheet, auth.signOut),
        ),
      ];
    },
  );
}

// ------------------------------------------------------------------ Privacy

Future<void> showPrivacyControls(BuildContext context) => _sheet(
  context,
  title: 'Privacy Controls',
  icon: PhosphorIconsFill.shield,
  color: AppColors.clayMint,
  ink: AppColors.clayMintInk,
  children: (sheet) => [
    const _Point('Your journal stays on this phone. No one else can read it.'),
    const _Point(
      'Counselors cannot see your mood check-ins or your chats with Kai. '
      'They only see the short excerpt in a crisis alert.',
    ),
    const _Point(
      'A Peer Facilitator only sees your name and the messages you send them.',
    ),
    const _Point('Other students cannot see your information.'),
    const _Point('Your information is not sold or used for ads.'),
    const SizedBox(height: 4),
    Consumer<KaiSettings>(
      builder: (context, kai, _) => Clay(
        borderRadius: 16,
        padding: EdgeInsets.zero,
        child: SwitchListTile(
          title: const Text('AI Mood Insights'),
          subtitle: const Text("Show Kai's cards on the Insights tab"),
          value: kai.insightsOn,
          activeThumbColor: AppColors.primary,
          onChanged: kai.setInsightsOn,
        ),
      ),
    ),
    const SizedBox(height: 8),
    const Clay(
      borderRadius: 16,
      padding: EdgeInsets.zero,
      child: ListTile(
        title: Text('AI Crisis Detection'),
        subtitle: Text('Always on, to keep you safe'),
        trailing: Icon(
          PhosphorIconsFill.shieldCheck,
          color: AppColors.verified,
        ),
      ),
    ),
    const SizedBox(height: 8),
    _Action(
      icon: PhosphorIconsFill.database,
      label: 'Clear my Kai conversation',
      onTap: _closeThen(sheet, () => clearAiData(context)),
    ),
    _Action(
      icon: PhosphorIconsFill.scroll,
      label: 'Read the Terms of Care',
      onTap: _closeThen(sheet, () => context.push('/terms?review=1')),
    ),
  ],
);

// ------------------------------------------------------------ Notifications

Future<void> showNotificationPreferences(BuildContext context) => _sheet(
  context,
  title: 'Notification Preferences',
  icon: PhosphorIconsFill.bell,
  color: AppColors.clayButter,
  ink: AppColors.clayButterInk,
  children: (sheet) => const [
    ReminderSetting(),
    SizedBox(height: 16),
    _Point(
      "Kai sends one gentle message a day at your chosen time, with "
      'different wording each day. Tap Preview to see one now.',
      icon: PhosphorIconsFill.chatCircleDots,
    ),
    _Point(
      'If you already checked in today, Kai skips that day.',
      icon: PhosphorIconsFill.calendarCheck,
    ),
    _Point(
      'Notifications are made on this phone. Nothing is sent to a server.',
      icon: PhosphorIconsFill.deviceMobile,
    ),
  ],
);

// ----------------------------------------------------------------- Therapy

Future<void> showCounselingOptions(BuildContext context) => _sheet(
  context,
  title: 'Counseling Options',
  icon: PhosphorIconsFill.heart,
  color: AppColors.clayRose,
  ink: AppColors.clayRoseInk,
  children: (sheet) => [
    const Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: Text('Choose the kind of support that feels right today.'),
    ),
    _Action(
      icon: PhosphorIconsFill.calendarPlus,
      label: 'Book a counselor session',
      subtitle: 'A video session over Google Meet',
      onTap: _closeThen(sheet, () => context.push('/appointment')),
    ),
    _Action(
      icon: PhosphorIconsFill.chatsCircle,
      label: 'Message the Guidance Office',
      subtitle: 'Counselors reply during office hours',
      onTap: _closeThen(sheet, () => context.go('/chat/$counselorSessionId')),
    ),
    _Action(
      icon: PhosphorIconsFill.usersThree,
      label: 'Talk to a Peer Facilitator',
      subtitle: 'A trained fellow student, not a counselor',
      onTap: _closeThen(sheet, () => context.go('/peers')),
    ),
    _Action(
      icon: PhosphorIconsFill.robot,
      label: 'Talk to Kai',
      subtitle: 'Your AI companion, any time',
      onTap: _closeThen(sheet, () => context.go('/chat/session-kai-main')),
    ),
  ],
);

// -------------------------------------------------------- Emergency contact

Future<void> showEmergencyContact(BuildContext context) async {
  final service = context.read<EmergencyContactService>();
  final messenger = ScaffoldMessenger.of(context);
  final result = await showDialog<(String, String)>(
    context: context,
    builder: (context) =>
        _EmergencyContactDialog(name: service.name, phone: service.phone),
  );
  if (result == null) return;
  await service.save(name: result.$1, phone: result.$2);
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        result.$2.trim().isEmpty
            ? 'Emergency contact removed.'
            : 'Saved. They now appear on your SOS screen.',
      ),
    ),
  );
}

class _EmergencyContactDialog extends StatefulWidget {
  const _EmergencyContactDialog({this.name, this.phone});

  final String? name;
  final String? phone;

  @override
  State<_EmergencyContactDialog> createState() =>
      _EmergencyContactDialogState();
}

class _EmergencyContactDialogState extends State<_EmergencyContactDialog> {
  late final _name = TextEditingController(text: widget.name);
  late final _phone = TextEditingController(text: widget.phone);
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Emergency contact'),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Someone you trust, like a parent or a friend. They appear on '
              'your SOS screen so you can call them in one tap. Saved on '
              'this phone only.',
              style: TextStyle(fontSize: 13, color: AppColors.inkSoft),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Name'),
              validator: (v) =>
                  _phone.text.trim().isNotEmpty && (v ?? '').trim().isEmpty
                  ? 'Enter their name'
                  : null,
            ),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9+\- ]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Phone number',
                hintText: '09XX-XXX-XXXX',
              ),
              validator: (v) {
                final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                if (digits.isEmpty) return null; // removes the contact
                return digits.length < 7 ? 'Enter a full phone number' : null;
              },
            ),
          ],
        ),
      ),
      actions: [
        if (widget.phone != null)
          TextButton(
            onPressed: () => Navigator.pop(context, ('', '')),
            child: const Text(
              'Remove',
              style: TextStyle(color: AppColors.error),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () {
            if (_form.currentState!.validate()) {
              Navigator.pop(context, (_name.text, _phone.text));
            }
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ Support

Future<void> showHelpAndSupport(BuildContext context) => _sheet(
  context,
  title: 'Help & Support',
  icon: PhosphorIconsFill.question,
  color: AppColors.claySky,
  ink: AppColors.claySkyInk,
  children: (sheet) => [
    for (final (q, a) in const [
      (
        'How do I talk to a real counselor?',
        'On Home, tap + then "Book Counselor" for a Google Meet session, or '
            'message the WVSU Guidance Office from Chats. Counselors reply '
            'during office hours.',
      ),
      (
        'Who can read my journal?',
        'No one. Your journal is saved only on this phone.',
      ),
      (
        'Is Kai a counselor?',
        'No. Kai is an AI companion. It can listen and suggest coping '
            'ideas, but it can make mistakes and is not a professional.',
      ),
      (
        'How do I change my daily reminder?',
        'Profile → Notification Preferences. You can turn it off or pick '
            'another time.',
      ),
      (
        'I need help right now.',
        'Tap SOS. It shows crisis numbers you can call at once, and a '
            'button to reach a counselor.',
      ),
    ])
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Clay(
          borderRadius: 16,
          padding: EdgeInsets.zero,
          child: ExpansionTile(
            shape: const Border(),
            title: Text(q, style: const TextStyle(fontWeight: FontWeight.w600)),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            expandedAlignment: Alignment.centerLeft,
            children: [Text(a)],
          ),
        ),
      ),
    const SizedBox(height: 8),
    _Action(
      icon: PhosphorIconsFill.chatsCircle,
      label: 'Message the Guidance Office',
      onTap: _closeThen(sheet, () => context.go('/chat/$counselorSessionId')),
    ),
    _Action(
      icon: PhosphorIconsFill.firstAidKit,
      label: 'Crisis resources (SOS)',
      danger: true,
      onTap: _closeThen(sheet, () => context.push('/sos')),
    ),
  ],
);

Future<void> showAboutChatConnect(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    icon: ClipOval(child: Image.asset('assets/pfp.png', width: 64, height: 64)),
    title: const Column(
      children: [
        Text('ChatConnect'),
        Text(
          'Version 1.0.0',
          style: TextStyle(fontSize: 13, color: AppColors.inkSoft),
        ),
      ],
    ),
    content: const SingleChildScrollView(
      child: Text(
        'ChatConnect is a mental wellbeing app for WVSU students. It gives '
        'you Kai, an AI companion, along with mood check-ins, a journal, '
        'goals, wellbeing insights, and a way to reach the WVSU Guidance '
        'Office and Peer Facilitators.\n\nIt is not an emergency service. '
        'If you are in danger, use SOS.\n\nMade for WVSU students with the '
        'WVSU Guidance Office.',
        textAlign: TextAlign.center,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  ),
);

Future<void> showAiPrivacyPolicy(BuildContext context) => _sheet(
  context,
  title: 'AI Privacy Policy',
  icon: PhosphorIconsFill.lockKey,
  color: AppColors.clayLavender,
  ink: AppColors.clayLavenderInk,
  children: (sheet) => [
    const _Point(
      "Kai is an AI. Its replies are generated by Google Gemini. It is not a "
      'counselor and can make mistakes.',
      icon: PhosphorIconsFill.robot,
    ),
    const _Point(
      'Messages you send to Kai go to the Kai service and to Google Gemini '
      'to make a reply.',
      icon: PhosphorIconsFill.paperPlaneTilt,
    ),
    const _Point(
      'Your messages are checked for signs of crisis. This is always on. '
      'If one is found, Kai shows crisis contacts and the Guidance Office '
      'gets an alert with your name, school ID and a short excerpt.',
      icon: PhosphorIconsFill.shieldCheck,
    ),
    const _Point(
      'Counselors cannot read your Kai conversation, except that excerpt.',
      icon: PhosphorIconsFill.eyeSlash,
    ),
    const _Point(
      'Your information is not sold or used for ads.',
      icon: PhosphorIconsFill.prohibit,
    ),
    const SizedBox(height: 4),
    _Action(
      icon: PhosphorIconsFill.database,
      label: 'Clear my Kai conversation',
      onTap: _closeThen(sheet, () => clearAiData(context)),
    ),
    _Action(
      icon: PhosphorIconsFill.scroll,
      label: 'Read the full Terms of Care',
      onTap: _closeThen(sheet, () => context.push('/terms?review=1')),
    ),
  ],
);
