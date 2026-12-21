import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mdi_build/app/theme/app_palette.dart';
import 'package:mdi_build/app/theme/app_palette_colors.dart';
import 'package:mdi_build/app/theme/module_colors.dart';
import 'package:mdi_build/core/models/project.dart';
import 'package:mdi_build/features/projects/presentation/providers/current_profile_provider.dart';
import 'package:mdi_build/features/projects/presentation/providers/projects_providers.dart';
import 'package:mdi_build/features/settings/presentation/appearance_settings_page.dart';
import 'package:mdi_build/features/settings/presentation/providers/palette_providers.dart';

void main() {
  test('les anciennes palettes sont ramenées au mode clair ou sombre',
      () async {
    for (final (stored, expected) in [
      (null, AppPaletteId.clair),
      ('blueprintClair', AppPaletteId.clair),
      ('betonChaud', AppPaletteId.clair),
      ('ardoiseNuit', AppPaletteId.sombre),
      ('sombre', AppPaletteId.sombre),
    ]) {
      SharedPreferences.setMockInitialValues(
          {if (stored != null) paletteSelectionPrefKey: stored});
      final prefs = await SharedPreferences.getInstance();
      expect(PaletteSelection.fromPrefs(prefs).paletteId, expected,
          reason: '$stored');
    }
  });

  test('texte et fond bien contrastés dans les deux modes', () {
    double luminance(Color c) => c.computeLuminance();
    double contrast(Color a, Color b) {
      final l1 = luminance(a), l2 = luminance(b);
      return (l1 > l2 ? l1 + 0.05 : l2 + 0.05) /
          (l1 > l2 ? l2 + 0.05 : l1 + 0.05);
    }

    for (final palette in appPalettes.values) {
      final c = resolvePaletteColors(palette);
      expect(contrast(c.text, c.surface), greaterThan(12), reason: 'texte');
      expect(contrast(c.textSoft, c.surface), greaterThan(4.5),
          reason: 'texte secondaire');
      expect(contrast(c.onAccent, c.petrol), greaterThan(7),
          reason: 'bouton principal');
      expect(contrast(c.onHeader, c.header), greaterThan(12),
          reason: 'barre de titre');
    }
    expect(ModuleColors.forRoute('/achats/123'), ModuleColors.achats);
    expect(ModuleColors.forRoute('/inconnu'), ModuleColors.settings);
  });

  testWidgets('Apparence : seulement clair et sombre, choix mémorisé',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = ProviderContainer(overrides: [
      projectsProvider.overrideWith((ref) async => const <Project>[]),
      currentProfileProvider.overrideWith((ref) async => null),
    ]);
    addTearDown(container.dispose);
    final palette = appPalettes[AppPaletteId.clair]!;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: ThemeData(extensions: [resolvePaletteColors(palette)]),
        home: const AppearanceSettingsPage(),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Mode clair'), findsOneWidget);
    expect(find.text('Mode sombre'), findsOneWidget);
    expect(find.textContaining('Police'), findsNothing);
    expect(find.textContaining('Accent'), findsNothing);

    await tester.tap(find.text('Mode sombre'));
    await tester.pumpAndSettle();
    expect(container.read(paletteSelectionProvider).paletteId,
        AppPaletteId.sombre);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(paletteSelectionPrefKey), 'sombre');
    expect(tester.takeException(), isNull);
  });
}
