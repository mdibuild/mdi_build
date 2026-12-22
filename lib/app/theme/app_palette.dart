import 'package:flutter/material.dart';

/// Deux apparences seulement : clair et sombre. Les couleurs sont fixes,
/// choisies pour un contraste franc et une lecture rapide.
enum AppPaletteId { clair, sombre }

class AppPalette {
  const AppPalette({
    required this.id,
    required this.label,
    required this.tagline,
    required this.brightness,
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.text,
    required this.textSoft,
    required this.title,
    required this.accent,
    required this.highlight,
    required this.header,
    required this.headerAlt,
    required this.success,
    required this.info,
    required this.warning,
    required this.danger,
    required this.purple,
  });

  final AppPaletteId id;
  final String label;
  final String tagline;
  final Brightness brightness;

  /// Fond des pages, cartes, zones secondaires (champs, tuiles), traits.
  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color border;

  /// Texte courant, texte secondaire, titres.
  final Color text;
  final Color textSoft;
  final Color title;

  /// Couleur des actions (boutons, liens, sélection).
  final Color accent;

  /// Or de la marque : repères actifs, onglets, action vedette des bandeaux.
  final Color highlight;

  /// Bleu nuit des bandeaux (barre de titre, menu, en-têtes).
  final Color header;
  final Color headerAlt;

  final Color success;
  final Color info;
  final Color warning;
  final Color danger;
  final Color purple;
}

const appPalettes = <AppPaletteId, AppPalette>{
  // Mode clair : fond gris perle, cartes blanches, actions bleu pétrole
  // (couleur du logo) et touches d'or. Contrastes ≥ 4,5:1 pour le texte.
  AppPaletteId.clair: AppPalette(
    id: AppPaletteId.clair,
    label: 'Mode clair',
    tagline: 'Fond clair, texte foncé — idéal en plein jour',
    brightness: Brightness.light,
    background: Color(0xFFF2F4F7),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF6F8FA),
    border: Color(0xFFDFE4EA),
    text: Color(0xFF1B2733),
    textSoft: Color(0xFF5B6878),
    title: Color(0xFF0C1A26),
    accent: Color(0xFF0B5C86),
    highlight: Color(0xFFF2B705),
    header: Color(0xFF082C40),
    headerAlt: Color(0xFF0E3C56),
    success: Color(0xFF15803D),
    info: Color(0xFF2563EB),
    warning: Color(0xFFC2410C),
    danger: Color(0xFFD92D20),
    purple: Color(0xFF7C3AED),
  ),
  // Mode sombre : ardoise profonde, actions en or.
  AppPaletteId.sombre: AppPalette(
    id: AppPaletteId.sombre,
    label: 'Mode sombre',
    tagline: 'Fond sombre, texte clair — repose les yeux le soir',
    brightness: Brightness.dark,
    background: Color(0xFF0B1217),
    surface: Color(0xFF121B22),
    surfaceAlt: Color(0xFF18232C),
    border: Color(0xFF27343F),
    text: Color(0xFFE4EBF1),
    textSoft: Color(0xFF95A4B2),
    title: Color(0xFFF7FAFC),
    accent: Color(0xFFF2C14E),
    highlight: Color(0xFFF2C14E),
    header: Color(0xFF07141D),
    headerAlt: Color(0xFF0D2232),
    success: Color(0xFF4ADE80),
    info: Color(0xFF60A5FA),
    warning: Color(0xFFFB923C),
    danger: Color(0xFFF87171),
    purple: Color(0xFFA78BFA),
  ),
};
