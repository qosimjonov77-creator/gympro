import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import '../data/auth.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/gym_select_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/members/members_screen.dart';
import '../features/members/member_profile_screen.dart';
import '../features/sale/sale_screen.dart';
import '../features/visits/visits_screen.dart';
import '../features/visits/entrance_screen.dart';
import '../features/finance/finance_screen.dart';
import '../features/analytics/analytics_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/requests/requests_screen.dart';
import 'shell.dart';

final router = GoRouter(
  initialLocation: '/login',
  refreshListenable: auth,
  redirect: (context, state) {
    final loc = state.uri.path;
    if (!auth.signedIn) return loc == '/login' ? null : '/login';
    if (!auth.gymChosen) return loc == '/gyms' ? null : '/gyms';
    if (loc == '/login' || loc == '/gyms') return auth.homePath;
    if (!auth.canOpen(loc)) return auth.homePath;
    return null;
  },
  routes: [
    GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
    GoRoute(path: '/gyms', builder: (context, state) => const GymSelectScreen()),
    GoRoute(path: '/entrance', builder: (context, state) => const EntranceScreen()),
    ShellRoute(
      builder: (context, state, child) => AdminShell(child: child),
      routes: [
        GoRoute(path: '/dashboard', builder: (context, state) => const DashboardScreen()),
        GoRoute(path: '/members', builder: (context, state) => const MembersScreen()),
        GoRoute(
          path: '/members/:id',
          builder: (context, state) => MemberProfileScreen(id: state.pathParameters['id'] ?? ''),
        ),
        GoRoute(
          path: '/sale',
          builder: (context, state) => SaleScreen(
            key: ValueKey(state.uri.queryParameters['member']),
            memberId: state.uri.queryParameters['member'],
          ),
        ),
        GoRoute(path: '/visits', builder: (context, state) => const VisitsScreen()),
        GoRoute(path: '/finance', builder: (context, state) => const FinanceScreen()),
        GoRoute(path: '/analytics', builder: (context, state) => const AnalyticsScreen()),
        GoRoute(path: '/settings', builder: (context, state) => const SettingsScreen()),
        GoRoute(path: '/requests', builder: (context, state) => const RequestsScreen()),
      ],
    ),
  ],
);
