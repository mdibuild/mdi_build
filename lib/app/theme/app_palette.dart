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
  AppPaletteId.clair: AppPalette(
    id: AppPaletteId.clair,
    label: 'Mode clair',
    tagline: 'Fond clair, texte foncé — idéal en plein jour',
    brightness: Brightness.light,
    background: Color(0xFFE8EDF2),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF1F4F8),
    border: Color(0xFFC2CDD8),
    text: Color(0xFF0E1B26),
    textSoft: Color(0xFF475A6A),
    title: Color(0xFF0B2436),
    accent: Color(0xFF0F4C81),
    highlight: Color(0xFFF2B705),
    header: Color(0xFF0B2436),
    headerAlt: Color(0xFF16466B),
    success: Color(0xFF15803D),
    info: Color(0xFF1D6FD8),
    warning: Color(0xFFC2410C),
    danger: Color(0xFFC62828),
    purple: Color(0xFF6D28D9),
  ),
  AppPaletteId.sombre: AppPalette(
    id: AppPaletteId.sombre,
    label: 'Mode sombre',
    tagline: 'Fond sombre, texte clair — repose les yeux le soir',
    brightness: Brightness.dark,
    background: Color(0xFF0A1118),
    surface: Color(0xFF131D27),
    surfaceAlt: Color(0xFF1B2733),
    border: Color(0xFF34485C),
    text: Color(0xFFF2F6FA),
    textSoft: Color(0xFFA9B9C9),
    title: Color(0xFFFFFFFF),
    accent: Color(0xFFF5C542),
    highlight: Color(0xFFF5C542),
    header: Color(0xFF0F2335),
    headerAlt: Color(0xFF1A3A56),
    success: Color(0xFF4ADE80),
    info: Color(0xFF60A5FA),
    warning: Color(0xFFFB923C),
    danger: Color(0xFFF05252),
    purple: Color(0xFFA78BFA),
  ),
};
