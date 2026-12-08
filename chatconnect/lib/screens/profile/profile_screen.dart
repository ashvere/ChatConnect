import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../services/auth_service.dart';
import '../../services/kai_settings.dart';
import '../../services/student_support_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/clay.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/gradient_background.dart';
import 'danger_actions.dart';
import 'edit_profile_sheet.dart';
import 'home_widget_setting.dart';
import 'reminder_setting.dart';
import 'settings_pages.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final user = context.watch<AuthService>().currentUser;
    final kai = context.watch<KaiSettings>();
    final deletionAsked =
        context.watch<StudentSupportService>().deletionRequestedAt != null;

    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 140),
            children: [
              GlassCard(
                borderRadius: 32,
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 44,
                      backgroundColor: Colors.white,
                      backgroundImage: user?.avatarUrl != null
                          ? NetworkImage(user!.avatarUrl!)
                          : null,
                      child: user?.avatarUrl == null
                          ? const Icon(
                              PhosphorIconsFill.user,
                              size: 40,
                              color: AppColors.onSurfaceVariant,
                            )
                          : null,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      user?.fullName ?? 'User',
                      style: textTheme.headlineMedium,
                    ),
                    Text(user?.studentId ?? '', style: textTheme.labelMedium),
                    Text(user?.course ?? '', style: textTheme.bodyMedium),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.clayLavender,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            PhosphorIconsFill.robot,
                            size: 16,
                            color: AppColors.clayLavenderInk,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            kai.chatOn
                                ? '🤖 KAI COMPANION: ACTIVE'
                                : '🤖 KAI COMPANION: OFF',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.clayLavenderInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: user == null
                            ? null
                            : () async {
                                final saved = await EditProfileSheet.show(
                                  context,
                                  user,
                                );
                                if (saved == true && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Profile updated.'),
                                    ),
                                  );
                                }
                              },
                        icon: const Icon(PhosphorIconsBold.pencilSimple),
                        label: const Text('Edit Profile'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              GlassCard(
                color: AppColors.clayLavender,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const ClayIconBadge(
                          icon: PhosphorIconsFill.robot,
                          color: AppColors.claySurface,
                          iconColor: AppColors.clayLavenderInk,
                          size: 38,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Kai Companion Settings',
                          style: textTheme.headlineSmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Enable Kai Chat'),
                      value: kai.chatOn,
                      activeThumbColor: AppColors.primary,
                      onChanged: kai.setChatOn,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('AI Mood Insights'),
                      subtitle: const Text("Kai's cards on the Insights tab"),
                      value: kai.insightsOn,
                      activeThumbColor: AppColors.primary,
                      onChanged: kai.setInsightsOn,
                    ),
                    // Not a switch: the Terms of Care say messages are
                    // always checked.
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('AI Crisis Detection'),
                      subtitle: Text('Always on, to keep you safe'),
                      trailing: Icon(
                        PhosphorIconsFill.shieldCheck,
                        color: AppColors.verified,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _SettingsGroup(
                title: 'Account',
                items: const [
                  _SettingsItem(
                    icon: PhosphorIconsFill.gearSix,
                    label: 'Account Settings',
                    onTap: showAccountSettings,
                  ),
                  _SettingsItem(
                    icon: PhosphorIconsFill.shield,
                    label: 'Privacy Controls',
                    onTap: showPrivacyControls,
                  ),
                  _SettingsItem(
                    icon: PhosphorIconsFill.bell,
                    label: 'Notification Preferences',
                    onTap: showNotificationPreferences,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'HOME SCREEN',
                style: textTheme.labelMedium?.copyWith(letterSpacing: 1.5),
              ),
              const SizedBox(height: 8),
              const HomeWidgetSetting(),
              const SizedBox(height: 16),
              Text(
                'REMINDERS',
                style: textTheme.labelMedium?.copyWith(letterSpacing: 1.5),
              ),
              const SizedBox(height: 8),
              const ReminderSetting(),
              const SizedBox(height: 16),
              _SettingsGroup(
                title: 'Therapy',
                items: const [
                  _SettingsItem(
                    icon: PhosphorIconsFill.heart,
                    label: 'Counseling Options',
                    onTap: showCounselingOptions,
                  ),
                  _SettingsItem(
                    icon: PhosphorIconsFill.phoneCall,
                    label: 'Emergency Contact',
                    onTap: showEmergencyContact,
                  ),
                  _SettingsItem(
                    icon: PhosphorIconsFill.warning,
                    label: 'Crisis Resources',
                    danger: true,
                    route: '/sos',
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _SettingsGroup(
                title: 'AI Features',
                items: const [
                  _SettingsItem(
                    icon: PhosphorIconsFill.brain,
                    label: 'Kai Chat History',
                    go: '/chat/session-kai-main',
                  ),
                  _SettingsItem(
                    icon: PhosphorIconsFill.heartbeat,
                    label: 'AI Mood Analysis',
                    go: '/insights',
                  ),
                  _SettingsItem(
                    icon: PhosphorIconsFill.lightbulb,
                    label: 'AI Recommendations',
                    go: '/insights?section=recommendations',
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _SettingsGroup(
                title: 'Support',
                items: const [
                  _SettingsItem(
                    icon: PhosphorIconsFill.question,
                    label: 'Help & Support',
                    onTap: showHelpAndSupport,
                  ),
                  _SettingsItem(
                    icon: PhosphorIconsFill.info,
                    label: 'About ChatConnect',
                    onTap: showAboutChatConnect,
                  ),
                  _SettingsItem(
                    icon: PhosphorIconsFill.lockKey,
                    label: 'AI Privacy Policy',
                    onTap: showAiPrivacyPolicy,
                  ),
                  _SettingsItem(
                    icon: PhosphorIconsFill.scroll,
                    label: 'Terms of Care',
                    route: '/terms?review=1',
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'DANGER ZONE',
                style: textTheme.labelMedium?.copyWith(
                  letterSpacing: 1.5,
                  color: AppColors.error,
                ),
              ),
              const SizedBox(height: 8),
              GlassCard(
                padding: EdgeInsets.zero,
                borderRadius: 16,
                child: Column(
                  children: [
                    _DangerTile(
                      icon: PhosphorIconsFill.signOut,
                      label: 'Log Out',
                      onTap: () => context.read<AuthService>().signOut(),
                    ),
                    _DangerTile(
                      icon: PhosphorIconsFill.trash,
                      label: deletionAsked
                          ? 'Deletion requested · Cancel'
                          : 'Delete Account',
                      onTap: () => deletionAsked
                          ? cancelAccountDeletion(context)
                          : requestAccountDeletion(context),
                    ),
                    _DangerTile(
                      icon: PhosphorIconsFill.database,
                      label: 'Clear AI Data',
                      onTap: () => clearAiData(context),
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

class _SettingsItem {
  const _SettingsItem({
    required this.icon,
    required this.label,
    this.danger = false,
    this.route,
    this.go,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final bool danger;

  /// Pushed on top of Profile on tap (a page outside the tabs).
  final String? route;

  /// Switched to on tap (another tab).
  final String? go;

  /// Opens a settings page.
  final void Function(BuildContext context)? onTap;

  void open(BuildContext context) {
    if (onTap != null) {
      onTap!(context);
    } else if (go != null) {
      context.go(go!);
    } else if (route != null) {
      context.push(route!);
    }
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.title, required this.items});

  final String title;
  final List<_SettingsItem> items;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: textTheme.labelMedium?.copyWith(letterSpacing: 1.5),
        ),
        const SizedBox(height: 8),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GlassCard(
              borderRadius: 16,
              padding: EdgeInsets.zero,
              borderColor: item.danger
                  ? AppColors.tertiaryFixedDim.withValues(alpha: 0.4)
                  : null,
              child: ListTile(
                leading: Icon(
                  item.icon,
                  color: item.danger ? AppColors.tertiary : AppColors.ink,
                ),
                title: Text(
                  item.label,
                  style: TextStyle(
                    color: item.danger ? AppColors.tertiary : null,
                  ),
                ),
                trailing: Icon(
                  PhosphorIconsBold.caretRight,
                  color: item.danger ? AppColors.tertiary : AppColors.outline,
                ),
                onTap: () => item.open(context),
              ),
            ),
          ),
      ],
    );
  }
}

class _DangerTile extends StatelessWidget {
  const _DangerTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppColors.error),
      title: Text(
        label,
        style: const TextStyle(
          color: AppColors.error,
          fontWeight: FontWeight.w600,
        ),
      ),
      onTap: onTap,
    );
  }
}
