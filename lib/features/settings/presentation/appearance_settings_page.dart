import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_palette.dart';
import '../../../app/theme/app_palette_colors.dart';
import '../../../shared/presentation/premium_ui.dart';
import '../../../shared/presentation/project_module_scaffold.dart';
import 'providers/palette_providers.dart';

/// Apparence : seulement le choix entre mode clair et mode sombre. Les
/// couleurs sont fixées pour garder un bon contraste partout.
class AppearanceSettingsPage extends ConsumerWidget {
  const AppearanceSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = ref.watch(paletteSelectionProvider);
    final notifier = ref.read(paletteSelectionProvider.notifier);

    return ProjectModuleScaffold(
      appBar: AppBar(title: const Text('Apparence')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const PremiumSectionHeader(
            title: 'Mode d\'affichage',
            subtitle: 'Appliqué immédiatement, mémorisé sur cet appareil.',
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final palette in appPalettes.values)
                _ModeCard(
                  palette: palette,
                  selected: selection.paletteId == palette.id,
                  onTap: () => notifier.selectPalette(palette.id),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Carte d'un mode avec un petit aperçu de l'écran dans ses couleurs.
class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final AppPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final isDark = palette.brightness == Brightness.dark;

    return Semantics(
      button: true,
      selected: selected,
      label: palette.label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 300,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? colors.petrol : colors.border,
              width: selected ? 3 : 1.4,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Preview(palette: palette),
              const SizedBox(height: 14),
              Row(children: [
                Icon(
                  isDark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                  color: colors.petrol,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    palette.label,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                ),
                if (selected)
                  Icon(Icons.check_circle, color: colors.success, size: 26),
              ]),
              const SizedBox(height: 4),
              Text(palette.tagline,
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

/// Miniature : barre de titre, menu, cartes et bouton dans les couleurs du
/// mode.
class _Preview extends StatelessWidget {
  const _Preview({required this.palette});

  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    Widget bar(double width, Color color, [double height = 7]) => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
        );

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 150,
        decoration: BoxDecoration(
          color: palette.background,
          border: Border.all(color: palette.border),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          Container(
            width: 62,
            color: palette.header,
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final c in const [
                  Color(0xFF4F46E5),
                  Color(0xFF0E7490),
                  Color(0xFFEA580C),
                  Color(0xFF2563EB),
                  Color(0xFFB45309),
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(children: [
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: c,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(child: bar(20, Colors.white54, 5)),
                    ]),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Column(children: [
              Container(
                height: 26,
                decoration: BoxDecoration(
                  color: palette.header,
                  border: Border(
                    bottom: BorderSide(color: palette.highlight, width: 3),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                alignment: Alignment.centerLeft,
                child: bar(60, Colors.white),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: palette.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            bar(90, palette.title),
                            const SizedBox(height: 5),
                            bar(130, palette.textSoft, 5),
                            const SizedBox(height: 4),
                            bar(110, palette.textSoft, 5),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Row(children: [
                        Container(
                          width: 64,
                          height: 20,
                          decoration: BoxDecoration(
                            color: palette.accent,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: palette.success,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: palette.danger,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ]),
                    ],
                  ),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
