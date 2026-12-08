import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../screens/chat/thread_chat_screen.dart';
import '../constants/counselor_quick_replies.dart';
import '../screens/counselor/calendar_screen.dart';
import '../screens/counselor/counselor_chats_screen.dart';
import '../screens/counselor/counselor_inbox_screen.dart';
import '../screens/counselor/counselor_login_screen.dart';
import '../screens/counselor/counselor_shell.dart';
import '../screens/chat/peers_screen.dart';
import '../screens/counselor/marks_chat_read.dart';
import '../screens/counselor/peer_inbox_screen.dart';
import '../screens/counselor/reports_screen.dart';
import '../screens/counselor/settings_screen.dart';
import '../screens/counselor/staff_id_screen.dart';
import '../screens/counselor/student_profile_screen.dart';
import '../screens/counselor/students_screen.dart';
import '../services/auth_service.dart';
import '../services/counselor_service.dart';
import '../services/office_service.dart';
import '../services/student_support_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Routes for the Guidance Office web app (lib/main_counselor.dart).
GoRouter buildCounselorRouter(AuthService authService) {
  return GoRouter(
    initialLocation: '/counselor',
    refreshListenable: authService,
    redirect: (context, state) {
      final location = state.matchedLocation;
      // Step 2 of sign-in: password OK, staff school ID still needed.
      if (authService.awaitingStaffId) {
        return location == '/verify-id' ? null : '/verify-id';
      }
      if (authService.currentUser == null) {
        return location == '/login' ? null : '/login';
      }
      // A Peer Facilitator only ever sees their own peer chats.
      final isPeer = !authService.currentUser!.isCounselor;
      final onPeerPage = location == '/peer' || location.startsWith('/peer/');
      if (isPeer) return onPeerPage ? null : '/peer';
      if (onPeerPage || location == '/login' || location == '/verify-id') {
        return '/counselor';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const CounselorLoginScreen(),
      ),
      GoRoute(
        path: '/verify-id',
        builder: (context, state) => const StaffIdScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => PeerShell(child: child),
        routes: [
          GoRoute(
            path: '/peer',
            builder: (context, state) => const PeerInboxScreen(),
          ),
          GoRoute(
            path: '/peer/:threadId',
            builder: (context, state) {
              final id = state.pathParameters['threadId']!;
              final thread = context.watch<StudentSupportService>().peerThread(
                id,
              );
              return ThreadChatScreen(
                key: ValueKey(id),
                threadId: id,
                repository: context.read<PeerChatRepository>(),
                title: thread?.studentName ?? 'Student',
                subtitle: 'Student',
                onBack: () => context.go('/peer'),
                checkCrisis: false,
                emptyText: 'No messages yet.',
                headerAction: IconButton(
                  tooltip: 'Alert the Guidance Office',
                  onPressed: () => escalatePeerChat(context, id),
                  icon: const Icon(
                    PhosphorIconsFill.warningCircle,
                    color: AppColors.error,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      ShellRoute(
        builder: (context, state, child) => CounselorShell(child: child),
        routes: [
          GoRoute(
            path: '/counselor',
            builder: (context, state) => const CounselorInboxScreen(),
          ),
          GoRoute(
            path: '/counselor/chats',
            builder: (context, state) => const CounselorChatsScreen(),
          ),
          GoRoute(
            path: '/counselor/students',
            builder: (context, state) => const StudentsScreen(),
          ),
          GoRoute(
            path: '/counselor/students/:id',
            builder: (context, state) => StudentProfileScreen(
              key: ValueKey(state.pathParameters['id']),
              studentId: state.pathParameters['id']!,
              showAppointments:
                  state.uri.queryParameters['tab'] == 'appointments',
            ),
          ),
          GoRoute(
            path: '/counselor/calendar',
            builder: (context, state) => const CounselorCalendarScreen(),
          ),
          GoRoute(
            path: '/counselor/reports',
            builder: (context, state) => const ReportsScreen(),
          ),
          GoRoute(
            path: '/counselor/settings',
            builder: (context, state) => const CounselorSettingsScreen(),
          ),
          GoRoute(
            path: '/counselor/chats/:threadId',
            builder: (context, state) {
              final studentId = state.uri.queryParameters['student'];
              final service = context.read<CounselorService>();
              final student = studentId == null
                  ? null
                  : service.student(studentId);
              if (studentId != null) {
                context.read<OfficeService>().logAccess(
                  studentId,
                  'Opened chat',
                );
              }
              return MarksChatRead(
                threadId: state.pathParameters['threadId']!,
                child: ThreadChatScreen(
                  key: ValueKey(state.pathParameters['threadId']),
                  quickReplies: [
                    for (final q in context.watch<OfficeService>().quickReplies)
                      q.body,
                    ...counselorQuickReplies,
                  ],
                  headerAction: studentId == null
                      ? null
                      : IconButton(
                          tooltip: 'Student profile',
                          onPressed: () =>
                              context.go('/counselor/students/$studentId'),
                          icon: const Icon(
                            PhosphorIconsFill.user,
                            color: AppColors.primary,
                          ),
                        ),
                  threadId: state.pathParameters['threadId'],
                  title: studentId == null
                      ? 'Student'
                      : service.studentName(studentId),
                  subtitle: [
                    student?.studentId ?? '',
                    student?.course ?? '',
                  ].where((s) => s.isNotEmpty).join(' · '),
                  viewerIsCounselor: true,
                  onBack: () => context.go('/counselor/chats'),
                ),
              );
            },
          ),
        ],
      ),
    ],
  );
}

/// Builds the router once and keeps it for the app's lifetime.
class CounselorRouterProvider extends StatefulWidget {
  const CounselorRouterProvider({super.key});

  @override
  State<CounselorRouterProvider> createState() =>
      _CounselorRouterProviderState();
}

class _CounselorRouterProviderState extends State<CounselorRouterProvider> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _router = buildCounselorRouter(context.read<AuthService>());
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      routerConfig: _router,
      title: 'ChatConnect Guidance Office',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
    );
  }
}
