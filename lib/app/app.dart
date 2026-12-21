import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/services/battery_exemption_service.dart';
import '../core/services/firebase_push_service.dart';
import '../core/services/push_navigation.dart';
import '../features/projects/presentation/providers/project_scope_provider.dart';
import '../features/projects/presentation/providers/selected_project_provider.dart';
import '../features/settings/presentation/providers/palette_providers.dart';
import 'router/app_router.dart';
import 'theme/app_palette.dart';
import 'theme/app_theme.dart';
import '../core/providers/navigation_history.dart';

/// Messages affichés hors de tout écran (droits insuffisants…).
final rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

class MdiBuildApp extends ConsumerStatefulWidget {
  const MdiBuildApp({super.key});

  @override
  ConsumerState<MdiBuildApp> createState() => _MdiBuildAppState();
}

class _MdiBuildAppState extends ConsumerState<MdiBuildApp> {
  GoRouter? _router;

  @override
  void initState() {
    super.initState();
    // Après le premier affichage : la navigation est prête, une notification
    // touchée au lancement (ou plus tard) ouvre l'écran correspondant.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        PushNavigation.attach(_openFromNotification);
        BatteryExemptionService.askOnce();
      }
    });
  }

  @override
  void dispose() {
    _router?.routerDelegate.removeListener(_onLocationChanged);
    super.dispose();
  }

  /// Ouvre le module de la notification ; pour le chat, la bonne
  /// conversation (le projet concerné, ou « Tous les projets » pour un
  /// message général).
  Future<void> _openFromNotification(Map<String, dynamic> data) async {
    final router = ref.read(appRouterProvider);
    if ((data['type'] ?? '').toString() == 'chat') {
      final projectId = (data['projectId'] ?? '').toString();
      final scope = ref.read(projectScopeAllProvider.notifier);
      if (projectId.isEmpty) {
        scope.set(true);
      } else {
        await ref
            .read(selectedProjectIdProvider.notifier)
            .setProjectId(projectId);
        scope.set(false);
      }
    }
    router.go(routeForPushData(data));
  }

  /// Suit l'écran affiché : pas de notification pour le module en cours de
  /// consultation, et son compteur est remis à zéro à l'ouverture.
  void _onLocationChanged() {
    final router = _router;
    if (router == null) {
      return;
    }
    final location = router.routerDelegate.currentConfiguration.uri.path;
    FirebasePushService.currentLocation = location;
    // Hors de la phase de construction (modification de provider
    // interdite pendant un build).
    final visited = router.routerDelegate.currentConfiguration.uri.toString();
    Future.microtask(() {
      if (mounted) {
        ref.read(navigationHistoryProvider.notifier).visit(visited);
      }
    });
    if (kIsWeb) {
      return;
    }
    for (final entry in const {
      '/chat': 'chat',
      '/achats': 'achats',
      '/planning': 'planning',
      '/checklist': 'checklist',
    }.entries) {
      if (location.startsWith(entry.key)) {
        FirebasePushService.clearModule(entry.value);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    if (!identical(router, _router)) {
      _router?.routerDelegate.removeListener(_onLocationChanged);
      _router = router..routerDelegate.addListener(_onLocationChanged);
    }
    final selection = ref.watch(paletteSelectionProvider);
    final palette = appPalettes[selection.paletteId]!;
    final theme = AppTheme.build(palette);

    return MaterialApp.router(
      scaffoldMessengerKey: rootMessengerKey,
      debugShowCheckedModeBanner: false,
      title: 'MDI Build',
      theme: theme,
      darkTheme: theme,
      themeMode: palette.brightness == Brightness.dark
          ? ThemeMode.dark
          : ThemeMode.light,
      routerConfig: router,
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
