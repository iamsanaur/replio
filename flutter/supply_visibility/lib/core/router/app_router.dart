import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app_providers.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/signup_screen.dart';
import '../../features/auth/presentation/splash_screen.dart';
import '../../features/distributor/presentation/distributor_shell.dart';
import '../../features/retailer/presentation/retailer_shell.dart';

CustomTransitionPage<void> _authTransitionPage({
  required LocalKey pageKey,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 320),
    reverseTransitionDuration: const Duration(milliseconds: 280),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

final goRouterProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh();
  ref.listen(authNotifierProvider, (_, __) => refresh.notify());

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authNotifierProvider);
      final loc = state.matchedLocation;

      return auth.when(
        data: (session) {
          if (session == null) {
            if (loc == '/login' || loc == '/signup') return null;
            return '/login';
          }
          if (loc == '/splash' || loc == '/login' || loc == '/signup') {
            if (session.user.isRetailer) return '/retailer';
            if (session.user.isDistributor) return '/distributor';
            return '/login';
          }
          if (session.user.isRetailer && loc.startsWith('/distributor')) {
            return '/retailer';
          }
          if (session.user.isDistributor && loc.startsWith('/retailer')) {
            return '/distributor';
          }
          return null;
        },
        loading: () {
          if (loc == '/splash') return null;
          // Stay on auth screens while sign-in / token exchange runs (do not jump to splash).
          if (loc == '/login' || loc == '/signup') return null;
          return '/splash';
        },
        error: (_, __) {
          // Failed exchange: stay put so the login/signup widget is not recreated (avoids clearing errors).
          if (loc == '/login' || loc == '/signup') return null;
          return '/login';
        },
      );
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) {
          final role = state.uri.queryParameters['role'];
          return _authTransitionPage(
            pageKey: state.pageKey,
            child: LoginScreen(initialRole: role),
          );
        },
      ),
      GoRoute(
        path: '/signup',
        pageBuilder: (context, state) {
          final role = state.uri.queryParameters['role'];
          return _authTransitionPage(
            pageKey: state.pageKey,
            child: SignUpScreen(initialRole: role),
          );
        },
      ),
      GoRoute(
        path: '/retailer',
        builder: (context, state) => const RetailerShell(),
      ),
      GoRoute(
        path: '/distributor',
        builder: (context, state) => const DistributorShell(),
      ),
    ],
  );
});

class _RouterRefresh extends ChangeNotifier {
  void notify() => notifyListeners();
}
