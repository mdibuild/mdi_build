import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../app/theme/app_palette.dart';

/// Mémorise le mode choisi (« clair » ou « sombre ») sur l'appareil.
const paletteSelectionPrefKey = 'pref_palette_selection_id';

class PaletteSelection {
  const PaletteSelection({required this.paletteId});

  final AppPaletteId paletteId;

  bool get isDark => paletteId == AppPaletteId.sombre;

  static const fallback = PaletteSelection(paletteId: AppPaletteId.clair);

  /// Les anciennes palettes sont ramenées au mode correspondant :
  /// « Ardoise Nuit » était sombre, les autres claires.
  static PaletteSelection fromPrefs(SharedPreferences prefs) {
    final stored = prefs.getString(paletteSelectionPrefKey);
    final dark = stored == AppPaletteId.sombre.name || stored == 'ardoiseNuit';
    return PaletteSelection(
      paletteId: dark ? AppPaletteId.sombre : AppPaletteId.clair,
    );
  }
}

class PaletteSelectionNotifier extends Notifier<PaletteSelection> {
  PaletteSelectionNotifier([this._initial = PaletteSelection.fallback]);

  final PaletteSelection _initial;

  @override
  PaletteSelection build() => _initial;

  Future<void> selectPalette(AppPaletteId id) async {
    state = PaletteSelection(paletteId: id);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(paletteSelectionPrefKey, id.name);
  }
}

final paletteSelectionProvider =
    NotifierProvider<PaletteSelectionNotifier, PaletteSelection>(
  PaletteSelectionNotifier.new,
);
