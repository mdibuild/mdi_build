import 'package:flutter/material.dart';

import '../../app/theme/app_palette_colors.dart';

/// Couleurs de la signature MDI Build, fixes quelle que soit la palette.
class BrandColors {
  BrandColors._();

  static const petrol = Color(0xFF082C40);
  static const petrolLight = Color(0xFF0E3C56);
  static const gold = Color(0xFFF2B705);
  static const ochre = Color(0xFFC98A1E);
}

/// Pictogramme de module : carré arrondi teinté de la couleur du module,
/// pictogramme dans la même couleur (lisible en clair comme en sombre).
/// [highlighted] : carré plein, pictogramme blanc (élément actif).
class SignatureIcon extends StatelessWidget {
  const SignatureIcon(
    this.icon, {
    super.key,
    this.size = 38,
    this.highlighted = false,
    this.color,
  });

  final IconData icon;

  /// Côté du carré (le pictogramme occupe un peu plus de la moitié).
  final double size;

  /// Carré plein de la couleur du module.
  final bool highlighted;

  /// Couleur du module. Sans couleur : couleur d'action de l'application.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<AppPaletteColors>();
    final tone = color ?? palette?.petrol ?? BrandColors.petrolLight;
    final isDark = palette?.isDark ?? false;
    final surface = palette?.surface ?? Colors.white;
    final background = highlighted
        ? tone
        : Color.alphaBlend(
            tone.withValues(alpha: isDark ? 0.20 : 0.11), surface);
    final foreground = highlighted
        ? (ThemeData.estimateBrightnessForColor(tone) == Brightness.dark
            ? Colors.white
            : const Color(0xFF0A1F2C))
        : (palette?.readable(tone) ?? tone);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: size * 0.52, color: foreground),
    );
  }
}
