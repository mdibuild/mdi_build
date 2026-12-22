import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:mdi_build/app/theme/app_palette.dart';
import 'package:mdi_build/app/theme/app_palette_colors.dart';
import 'package:mdi_build/features/projects/presentation/providers/current_profile_provider.dart';
import 'package:mdi_build/features/projects/presentation/providers/project_scope_provider.dart';
import 'package:mdi_build/shared/presentation/main_shell_page.dart';

/// Barre du bas du téléphone : pastilles Check-list, Messagerie, Achats et
/// Plus ; « Plus » ouvre tous les autres modules.
void main() {
  const routes = [
    '/dashboard',
    '/checklist',
    '/chat',
    '/achats',
    '/factures',
    '/planning',
  ];

  Future<GoRouter> pumpShell(WidgetTester tester, String initial) async {
    final router = GoRouter(
      initialLocation: initial,
      routes: [
        ShellRoute(
          builder: (context, state, child) => MainShellPage(child: child),
          routes: [
            for (final route in routes)
              GoRoute(
                path: route,
                builder: (context, state) =>
                    Center(child: Text('écran $route')),
              ),
          ],
        ),
      ],
    );
    final palette = appPalettes[AppPaletteId.clair]!;
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(390, 844) * 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          projectScopeAllProvider
              .overrideWith(() => ProjectScopeAll(initial: false)),
          currentProfileProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp.router(
          theme: ThemeData(
            useMaterial3: true,
            brightness: palette.brightness,
            extensions: [resolvePaletteColors(palette)],
          ),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  Finder pastille(String label) =>
      find.bySemanticsLabel(RegExp('^${RegExp.escape(label)}\$'));

  testWidgets('barre : Check-list, Messagerie, Achats, Plus', (tester) async {
    final router = await pumpShell(tester, '/dashboard');

    for (final label in ['Check-list', 'Messagerie', 'Achats', 'Plus']) {
      expect(pastille(label), findsOneWidget, reason: label);
    }
    expect(find.text('Accueil'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Messagerie'));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/chat');
    expect(tester.getSemantics(pastille('Messagerie')),
        isSemantics(isSelected: true));
  });

  testWidgets('« Plus » ouvre tous les autres modules', (tester) async {
    final router = await pumpShell(tester, '/checklist');

    await tester.tap(find.text('Plus'));
    await tester.pumpAndSettle();

    expect(find.text('Tous les modules'), findsOneWidget);
    final sheet = find.byType(BottomSheet);
    for (final label in ['Accueil', 'Projets', 'Factures', 'Planning',
        'Documents', 'Rapports']) {
      expect(find.descendant(of: sheet, matching: find.text(label)),
          findsOneWidget,
          reason: label);
    }
    // Les raccourcis de la barre n'y sont pas répétés.
    for (final label in ['Check-list', 'Messagerie', 'Achats']) {
      expect(find.descendant(of: sheet, matching: find.text(label)),
          findsNothing,
          reason: label);
    }
    expect(find.descendant(of: sheet, matching: find.text('Se déconnecter')),
        findsOneWidget);

    await tester.tap(find.descendant(of: sheet, matching: find.text('Planning')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/planning');
    // Module ouvert depuis « Plus » : la pastille Plus est allumée.
    expect(tester.getSemantics(pastille('Plus')),
        isSemantics(isSelected: true));
  });
}
