import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:home_widget/home_widget.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../screens/appointment/appointment_screen.dart';
import '../screens/dashboard/widgets/check_in_sheet.dart';
import '../screens/chat/chat_screen.dart';
import '../screens/dashboard/dashboard_screen.dart';
import '../screens/insights/insights_screen.dart';
import '../screens/goals/goals_screen.dart';
import '../widgets/back_to_home.dart';
import '../screens/journal/journal_screen.dart';
import '../screens/chat/messages_screen.dart';
import '../screens/chat/office_notice.dart';
import '../screens/chat/peers_screen.dart';
import '../screens/chat/thread_chat_screen.dart';
import '../screens/chat/widgets/sos_overlay.dart';
import '../services/counselor_chat_repository.dart';
import '../screens/kai_hub/kai_hub_screen.dart';
import '../screens/login/login_screen.dart';
import '../screens/onboarding/onboarding_screen.dart';
import '../screens/profile/profile_screen.dart';
import '../screens/shell/app_shell.dart';
import '../screens/signup/complete_profile_screen.dart';
import '../screens/signup/signup_screen.dart';
import '../screens/sos/sos_screen.dart';
import '../screens/terms/terms_screen.dart';
import '../constants/terms_of_care.dart';
import '../services/auth_service.dart';
import '../services/chat_repository.dart';
import '../services/home_widget_service.dart';
import '../services/mood_service.dart';
import '../services/reminder_service.dart';
import '../services/student_support_service.dart';
import '../services/terms_consent.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/breathing_exercise.dart';

/// Id of the student's counselor chat in the Messages list.
const counselorSessionId = 'session-counselor-1';

GoRouter buildAppRouter(AuthService authService, TermsConsent termsConsent) {
  return GoRouter(
    initialLocation: '/onboarding',
    refreshListenable: Listenable.merge([authService, termsConsent]),
    redirect: (context, state) {
      final user = authService.currentUser;
      final location = state.matchedLocation;
      final isAuthRoute =
          location == '/onboarding' ||
          location == '/login' ||
          location == '/signup' ||
          location == '/terms';

      // Reading the terms (from login or Profile) is always allowed.
      if (location == '/terms' && state.uri.queryParameters['review'] == '1') {
        return null;
      }
      if (user == null) {
        // Create Account only opens after agreeing to the Terms of Care.
        if (location == '/signup' && !termsConsent.hasAcceptedCurrent) {
          return '/terms';
        }
        return isAuthRoute ? null : '/onboarding';
      }
      // Students who haven't agreed to the current terms (older accounts,
      // or the terms changed) must agree before using the app.
      if (!user.isCounselor && user.termsVersion != TermsOfCare.version) {
        return location == '/terms' ? null : '/terms';
      }
      // First Google login: the school ID and other details come next. SOS
      // stays reachable.
      if (authService.needsProfile) {
        return location == '/complete-profile' || location == '/sos'
            ? null
            : '/complete-profile';
      }
      if (isAuthRoute || location == '/complete-profile') return '/dashboard';
      return null;
    },
    routes: [
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/signup',
        builder: (context, state) => const SignupScreen(),
      ),
      GoRoute(
        path: '/complete-profile',
        builder: (context, state) => const CompleteProfileScreen(),
      ),
      GoRoute(
        path: '/terms',
        builder: (context, state) =>
            TermsScreen(reviewOnly: state.uri.queryParameters['review'] == '1'),
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(child: child),
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const DashboardScreen(),
          ),
          GoRoute(
            path: '/chat',
            builder: (context, state) => const MessagesScreen(),
          ),
          GoRoute(
            path: '/chat/:sessionId',
            builder: (context, state) {
              final sessionId = state.pathParameters['sessionId']!;
              // With Supabase on, the counselor session is the real
              // Guidance Office thread instead of the offline stand-in.
              final hasCounselorChat =
                  context.read<CounselorChatRepository?>() != null;
              final me = context.read<AuthService>().currentUser;
              if (sessionId == counselorSessionId &&
                  hasCounselorChat &&
                  me != null) {
                return ThreadChatScreen(
                  studentId: me.id,
                  title: 'WVSU Guidance Office',
                  subtitle: 'Counselors reply during office hours',
                  onBack: () => context.go('/chat'),
                  checkCrisis: true,
                  notice: const OfficeNotice(),
                );
              }
              return ChatScreen(sessionId: sessionId);
            },
          ),
          GoRoute(
            path: '/peers',
            builder: (context, state) => const PeersScreen(),
          ),
          GoRoute(
            path: '/peers/:threadId',
            builder: (context, state) {
              final id = state.pathParameters['threadId']!;
              final support = context.watch<StudentSupportService>();
              final thread = support.peerThread(id);
              final iAmPeer = thread != null && thread.peerId == support.me;
              return ThreadChatScreen(
                key: ValueKey(id),
                threadId: id,
                repository: context.read<PeerChatRepository>(),
                title: iAmPeer
                    ? thread.studentName
                    : thread?.peerName ?? 'Peer Facilitator',
                subtitle: iAmPeer
                    ? 'Student'
                    : 'Peer Facilitator · not a counselor',
                onBack: () => context.go('/peers'),
                checkCrisis: !iAmPeer,
                onConnectCounselor: () =>
                    context.go('/chat/$counselorSessionId'),
                emptyText: iAmPeer
                    ? 'No messages yet.'
                    : 'Say hello to start. Your Peer Facilitator is a fellow '
                          'student, not a counselor.\n\nIf you are in danger '
                          'right now, use SOS instead.',
                headerAction: iAmPeer
                    ? IconButton(
                        tooltip: 'Alert the Guidance Office',
                        onPressed: () => escalatePeerChat(context, id),
                        icon: const Icon(
                          PhosphorIconsFill.warningCircle,
                          color: AppColors.error,
                        ),
                      )
                    : IconButton(
                        tooltip: 'Emergency SOS',
                        onPressed: () => SosOverlay.show(
                          context,
                          onConnectCounselor: () =>
                              context.go('/chat/$counselorSessionId'),
                        ),
                        icon: const Icon(
                          PhosphorIconsFill.firstAidKit,
                          color: AppColors.error,
                        ),
                      ),
              );
            },
          ),
          GoRoute(
            path: '/insights',
            builder: (context, state) => InsightsScreen(
              key: ValueKey(state.uri.toString()),
              showRecommendations:
                  state.uri.queryParameters['section'] == 'recommendations',
            ),
          ),
          GoRoute(
            path: '/kai-hub',
            builder: (context, state) => const KaiHubScreen(),
          ),
          GoRoute(
            path: '/profile',
            builder: (context, state) => const ProfileScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/journal',
        builder: (context, state) => const JournalScreen(),
      ),
      GoRoute(path: '/goals', builder: (context, state) => const GoalsScreen()),
      GoRoute(
        path: '/appointment',
        builder: (context, state) =>
            const BackToHome(child: AppointmentScreen()),
      ),
      GoRoute(path: '/sos', builder: (context, state) => const SosScreen()),
    ],
  );
}

/// Builds the router once and keeps it alive for the app's lifetime,
/// reading the AuthService from Provider so `redirect` reacts to sign-in state.
class AppRouterProvider extends StatefulWidget {
  const AppRouterProvider({super.key});

  @override
  State<AppRouterProvider> createState() => _AppRouterProviderState();
}

class _AppRouterProviderState extends State<AppRouterProvider> {
  late final GoRouter _router;
  late final AuthService _auth = context.read<AuthService>();
  late final MoodService _mood = context.read<MoodService>();
  late final ChatRepository _chat = context.read<ChatRepository>();
  String? _kaiUserId;
  StreamSubscription<Uri?>? _widgetClickSubscription;
  StreamSubscription<String>? _reminderTapSubscription;
  String? _remindersForUserId;

  @override
  void initState() {
    super.initState();
    _router = buildAppRouter(_auth, context.read<TermsConsent>());
    HomeWidgetService.pushQuoteOfTheDay();
    _auth.addListener(_syncWidgetProfile);
    _auth.addListener(_clearKaiOnUserChange);
    _clearKaiOnUserChange();
    _mood.addListener(_syncWidgetProfile);
    _syncWidgetProfile();
    _handleHomeWidgetLaunch();
  }

  /// A student's Kai conversation never shows to the next one who signs in
  /// on the same phone.
  void _clearKaiOnUserChange() {
    final id = _auth.currentUser?.id;
    if (id == _kaiUserId) return;
    if (_kaiUserId != null) _chat.clearKaiHistory();
    _kaiUserId = id;
  }

  /// Keeps the widget's greeting name and streak in step with sign-in state.
  void _syncWidgetProfile() {
    final user = _auth.currentUser;
    final name = user?.fullName.trim() ?? '';
    HomeWidgetService.syncProfile(
      firstName: user == null || name.isEmpty ? null : name.split(' ').first,
      streakDays: _mood.streakDays,
    );
    _syncReminders();
  }

  bool get _checkedInToday {
    final now = DateTime.now();
    return _mood.entries.any(
      (e) =>
          e.createdAt.year == now.year &&
          e.createdAt.month == now.month &&
          e.createdAt.day == now.day,
    );
  }

  /// Kai's daily reminders follow sign-in state, and today's is dropped
  /// once the student has checked in.
  void _syncReminders() {
    final user = _auth.currentUser;
    final userId = (user == null || user.isCounselor) ? null : user.id;
    if (userId == null) {
      if (_remindersForUserId != null) ReminderService.onSignedOut();
      _remindersForUserId = null;
      return;
    }
    if (userId != _remindersForUserId) {
      _remindersForUserId = userId;
      ReminderService.onSignedIn(checkedInToday: _checkedInToday);
    } else {
      ReminderService.reschedule(checkedInToday: _checkedInToday);
    }
  }

  /// Handles taps on the home screen widget — both the cold-start case (app
  /// wasn't running) and the warm case (app was already in the background).
  Future<void> _handleHomeWidgetLaunch() async {
    if (kIsWeb) return;
    final initialUri = await HomeWidget.initiallyLaunchedFromHomeWidget();
    _onWidgetLink(initialUri);
    _widgetClickSubscription = HomeWidget.widgetClicked.listen(_onWidgetLink);

    // Daily reminders from Kai use the same chatconnect:// links.
    final reminderLink = ReminderService.takeLaunchLink();
    if (reminderLink != null) _onWidgetLink(Uri.tryParse(reminderLink));
    _reminderTapSubscription = ReminderService.taps.listen(
      (link) => _onWidgetLink(Uri.tryParse(link)),
    );
  }

  void _onWidgetLink(Uri? uri) {
    final link = HomeWidgetService.parseLink(uri);
    if (link == null) return;
    switch (link.kind) {
      case WidgetLinkKind.sos:
        _router.go('/sos');
      case WidgetLinkKind.kai:
        _router.go('/chat/session-kai-main');
      case WidgetLinkKind.home:
        _router.go('/dashboard');
      case WidgetLinkKind.checkin:
        _router.go('/dashboard');
        _afterNavigation(DashboardScreen.openCheckIn);
      case WidgetLinkKind.breathe:
        _router.go('/dashboard');
        _afterNavigation((context) => BreathingExercise.show(context));
      case WidgetLinkKind.mood:
        _router.go('/dashboard');
        _afterNavigation((context) => _logMoodFromWidget(context, link));
    }
  }

  /// Runs [action] once the router's navigator has built (the app may be
  /// starting cold). Skipped if no one is signed in — the router has
  /// redirected to login instead.
  void _afterNavigation(void Function(BuildContext context) action) {
    Future.delayed(const Duration(milliseconds: 400), () {
      final context = _router.routerDelegate.navigatorKey.currentContext;
      if (context == null || !context.mounted) return;
      if (_auth.currentUser == null) return;
      action(context);
    });
  }

  void _logMoodFromWidget(BuildContext context, WidgetLink link) {
    final option = moodOptions.firstWhere((m) => m.label == link.moodLabel);
    HapticFeedback.lightImpact();
    _mood.logMood(option.emoji, option.label);
    HomeWidgetService.pushLatestMood(option.label);
    DashboardScreen.reactToMood(option.label);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text('${option.emoji}  Check-in saved. Thanks for sharing.'),
      ),
    );
  }

  @override
  void dispose() {
    _auth.removeListener(_syncWidgetProfile);
    _auth.removeListener(_clearKaiOnUserChange);
    _mood.removeListener(_syncWidgetProfile);
    _widgetClickSubscription?.cancel();
    _reminderTapSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      routerConfig: _router,
      title: 'ChatConnect',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
    );
  }
}
