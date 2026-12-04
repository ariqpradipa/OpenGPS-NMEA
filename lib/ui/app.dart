import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers/location_provider.dart';
import '../../data/providers/session_provider.dart';
import 'core/theme/app_theme.dart';
import 'features/lock/lock_screen.dart';
import 'features/log/sentence_log_screen.dart';
import 'features/main/main_screen.dart';
import 'features/profiles/connection_profiles_screen.dart';
import 'features/settings/settings_screen.dart';

/// Routes that must not be reachable while the settings password is set and
/// the session has not been unlocked.
const Set<String> protectedRoutes = {'/settings', '/profiles'};

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefreshNotifier();
  ref.listen(sessionUnlockedProvider, (_, _) => refresh.refresh());
  ref.listen(
    appSettingsProvider.select((settings) => settings.passwordHash),
    (_, _) => refresh.refresh(),
  );
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final passwordHash = ref.read(appSettingsProvider).passwordHash;
      final isLocked = passwordHash != null && passwordHash.isNotEmpty;
      if (!isLocked || ref.read(sessionUnlockedProvider)) return null;

      final path = state.uri.path;
      if (!protectedRoutes.contains(path)) return null;

      return Uri(path: '/lock', queryParameters: {'from': path}).toString();
    },
    routes: [
      GoRoute(
        path: '/',
        pageBuilder: (context, state) =>
            _fadePage(key: state.pageKey, child: const MainScreen()),
      ),
      GoRoute(
        path: '/settings',
        pageBuilder: (context, state) =>
            _fadePage(key: state.pageKey, child: const SettingsScreen()),
      ),
      GoRoute(
        path: '/log',
        pageBuilder: (context, state) =>
            _fadePage(key: state.pageKey, child: const SentenceLogScreen()),
      ),
      GoRoute(
        path: '/profiles',
        pageBuilder: (context, state) => _fadePage(
          key: state.pageKey,
          child: const ConnectionProfilesScreen(),
        ),
      ),
      GoRoute(
        path: '/lock',
        pageBuilder: (context, state) =>
            _fadePage(key: state.pageKey, child: const LockScreen()),
      ),
    ],
  );
});

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

CustomTransitionPage<void> _fadePage({
  required LocalKey key,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: key,
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeInOut),
        child: child,
      );
    },
    transitionDuration: Durations.medium1,
    reverseTransitionDuration: Durations.medium1,
  );
}

class OpenGpsNmeaApp extends ConsumerStatefulWidget {
  const OpenGpsNmeaApp({super.key});

  @override
  ConsumerState<OpenGpsNmeaApp> createState() => _OpenGpsNmeaAppState();
}

class _OpenGpsNmeaAppState extends ConsumerState<OpenGpsNmeaApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Leaving the app relocks the protected routes, so a device handed to
    // someone else does not stay in an unlocked settings session.
    if (state == AppLifecycleState.paused) {
      ref.read(sessionUnlockedProvider.notifier).lock();
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final settings = ref.watch(appSettingsProvider);
    final isHighContrast = settings.highContrast;

    return MaterialApp.router(
      title: 'OpenGPS-NMEA',
      debugShowCheckedModeBanner: false,
      // Light theme: low contrast or high contrast
      theme: isHighContrast ? AppTheme.highContrast : AppTheme.lowContrast,
      // Dark theme: dark high contrast or standard dark
      darkTheme: isHighContrast ? AppTheme.darkHighContrast : AppTheme.dark,
      themeMode: ThemeMode.system,
      routerConfig: router,
    );
  }
}
