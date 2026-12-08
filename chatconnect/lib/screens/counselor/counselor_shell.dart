import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../services/auth_service.dart';
import '../../models/office.dart';
import '../../services/counselor_service.dart';
import '../../services/office_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/clay.dart';
import '../../widgets/gradient_background.dart';
import '../../widgets/readable_width.dart';
import 'alert_watcher.dart';
import 'counselor_widgets.dart';

/// Desktop layout for the Guidance Office web app: a sidebar on the left, the selected page on the right. On narrow windows the
/// sidebar shrinks to icons only.
class CounselorShell extends StatelessWidget {
  const CounselorShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    bool on(String path) => location.startsWith(path);
    final office = context.watch<OfficeService>();
    final service = context.watch<CounselorService>();
    final me = context.watch<AuthService>().currentUser;
    final wide = MediaQuery.sizeOf(context).width >= 900;

    return AlertWatcher(
      onOpen: () => context.go('/counselor'),
      child: Scaffold(
        body: GradientBackground(
          child: SafeArea(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 0, 16),
                  child: Clay(
                    borderRadius: 28,
                    padding: EdgeInsets.symmetric(
                      vertical: 20,
                      horizontal: wide ? 16 : 10,
                    ),
                    child: SizedBox(
                      width: wide ? 220 : 56,
                      child: Column(
                        crossAxisAlignment: wide
                            ? CrossAxisAlignment.stretch
                            : CrossAxisAlignment.center,
                        children: [
                          _Brand(wide: wide),
                          const SizedBox(height: 28),
                          Expanded(
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: wide
                                    ? CrossAxisAlignment.stretch
                                    : CrossAxisAlignment.center,
                                children: [
                                  _NavItem(
                                    icon: PhosphorIconsFill.tray,
                                    label: 'Inbox',
                                    badge:
                                        service.inboxBadge +
                                        office.openHandoffCount,
                                    urgent: service.newAlertCount > 0,
                                    selected: location == '/counselor',
                                    wide: wide,
                                    onTap: () => context.go('/counselor'),
                                  ),
                                  const SizedBox(height: 8),
                                  _NavItem(
                                    icon: PhosphorIconsFill.chatsCircle,
                                    label: 'Chats',
                                    badge: service.threadsAwaitingReply,
                                    selected: on('/counselor/chats'),
                                    wide: wide,
                                    onTap: () => context.go('/counselor/chats'),
                                  ),
                                  for (final (icon, label, path) in const [
                                    (
                                      PhosphorIconsFill.users,
                                      'Students',
                                      '/counselor/students',
                                    ),
                                    (
                                      PhosphorIconsFill.calendarDots,
                                      'Calendar',
                                      '/counselor/calendar',
                                    ),
                                    (
                                      PhosphorIconsFill.chartBar,
                                      'Reports',
                                      '/counselor/reports',
                                    ),
                                    (
                                      PhosphorIconsFill.gearSix,
                                      'Settings',
                                      '/counselor/settings',
                                    ),
                                  ]) ...[
                                    const SizedBox(height: 8),
                                    _NavItem(
                                      icon: icon,
                                      label: label,
                                      badge: 0,
                                      selected: on(path),
                                      wide: wide,
                                      onTap: () => context.go(path),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          PopupMenuButton<Presence>(
                            tooltip: 'My status',
                            onSelected: (p) => runCounselorAction(
                              context,
                              () => office.saveStatus(presence: p),
                              done: 'You are now: ${p.label}',
                            ),
                            itemBuilder: (_) => [
                              for (final p in Presence.values)
                                PopupMenuItem(
                                  value: p,
                                  child: Row(
                                    children: [
                                      PresenceDot(p),
                                      const SizedBox(width: 10),
                                      Text(p.label),
                                    ],
                                  ),
                                ),
                            ],
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Row(
                                mainAxisSize: wide
                                    ? MainAxisSize.max
                                    : MainAxisSize.min,
                                children: [
                                  PresenceDot(office.myStatus.presence),
                                  if (wide) ...[
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        office.myStatus.presence.label,
                                      ),
                                    ),
                                    const Icon(
                                      PhosphorIconsBold.caretUpDown,
                                      size: 14,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          if (wide && me != null) ...[
                            Text(
                              me.fullName.isNotEmpty
                                  ? me.fullName
                                  : 'Counselor',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.onSurface,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const Text(
                              'Guidance Counselor',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          wide
                              ? OutlinedButton.icon(
                                  onPressed: () =>
                                      context.read<AuthService>().signOut(),
                                  icon: const Icon(
                                    PhosphorIconsBold.signOut,
                                    size: 18,
                                  ),
                                  label: const Text('Sign out'),
                                )
                              : IconButton(
                                  tooltip: 'Sign out',
                                  onPressed: () =>
                                      context.read<AuthService>().signOut(),
                                  icon: const Icon(PhosphorIconsBold.signOut),
                                  color: AppColors.primary,
                                ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(child: ReadableWidth(maxWidth: 1100, child: child)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The same portal for a Peer Facilitator: same sidebar and layout, but only
/// their own peer chats. Peers never see alerts, records, notes,
/// appointments, reports or settings.
class PeerShell extends StatelessWidget {
  const PeerShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final me = context.watch<AuthService>().currentUser;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    void signOut() => context.read<AuthService>().signOut();

    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 0, 16),
                child: Clay(
                  borderRadius: 28,
                  padding: EdgeInsets.symmetric(
                    vertical: 20,
                    horizontal: wide ? 16 : 10,
                  ),
                  child: SizedBox(
                    width: wide ? 220 : 56,
                    child: Column(
                      crossAxisAlignment: wide
                          ? CrossAxisAlignment.stretch
                          : CrossAxisAlignment.center,
                      children: [
                        _Brand(wide: wide),
                        const SizedBox(height: 28),
                        _NavItem(
                          icon: PhosphorIconsFill.chatsCircle,
                          label: 'Chats',
                          badge: 0,
                          selected: location.startsWith('/peer'),
                          wide: wide,
                          onTap: () => context.go('/peer'),
                        ),
                        const Spacer(),
                        if (wide && me != null) ...[
                          Text(
                            me.fullName.isNotEmpty ? me.fullName : 'Student',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.onSurface,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const Text(
                            'Peer Facilitator',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        wide
                            ? OutlinedButton.icon(
                                onPressed: signOut,
                                icon: const Icon(
                                  PhosphorIconsBold.signOut,
                                  size: 18,
                                ),
                                label: const Text('Sign out'),
                              )
                            : IconButton(
                                tooltip: 'Sign out',
                                onPressed: signOut,
                                icon: const Icon(PhosphorIconsBold.signOut),
                                color: AppColors.primary,
                              ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(child: ReadableWidth(maxWidth: 1100, child: child)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    if (!wide) return Image.asset('assets/logo_icon.png', height: 36);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Image.asset('assets/logo.png', height: 36),
        const SizedBox(height: 6),
        const Text(
          'GUIDANCE OFFICE',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
            color: AppColors.verified,
          ),
        ),
      ],
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.badge,
    required this.selected,
    required this.wide,
    required this.onTap,
    this.urgent = false,
  });

  final IconData icon;
  final String label;
  final int badge;
  final bool selected;
  final bool wide;
  final bool urgent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : AppColors.onSurfaceVariant;
    final badgeChip = badge > 0
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: urgent ? AppColors.error : AppColors.tertiary,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: Text(
              badge > 99 ? '99+' : '$badge',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        : null;

    final tile = Clay(
      borderRadius: 18,
      depth: selected ? 0.6 : 0,
      color: selected ? AppColors.primaryContainer : Colors.transparent,
      padding: EdgeInsets.symmetric(horizontal: wide ? 14 : 12, vertical: 12),
      child: Row(
        mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Icon(icon, color: fg, size: 22),
          if (wide) ...[
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(color: fg, fontWeight: FontWeight.w700),
              ),
            ),
            ?badgeChip,
          ],
        ],
      ),
    );

    return Tooltip(
      message: wide ? '' : label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: wide || badgeChip == null
              ? tile
              : Stack(
                  clipBehavior: Clip.none,
                  children: [
                    tile,
                    Positioned(right: -6, top: -6, child: badgeChip),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Green, red or grey, with the status as its tooltip.
class PresenceDot extends StatelessWidget {
  const PresenceDot(this.presence, {super.key});

  final Presence presence;

  @override
  Widget build(BuildContext context) => Icon(
    switch (presence) {
      Presence.online => PhosphorIconsFill.checkCircle,
      Presence.dnd => PhosphorIconsFill.minusCircle,
      Presence.offline => PhosphorIconsFill.moon,
    },
    size: 16,
    semanticLabel: presence.label,
    color: switch (presence) {
      Presence.online => AppColors.verified,
      Presence.dnd => AppColors.error,
      Presence.offline => AppColors.outline,
    },
  );
}
