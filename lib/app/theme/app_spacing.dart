class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Arrondis : sobres et réguliers (contrôles 10, tuiles 12, cartes 14).
class AppRadius {
  static const double iconAvatar = 10;
  static const double control = 10;
  static const double tile = 12;
  static const double card = 14;
  static const double pill = 999;
}

/// Largeurs d'écran qui changent la mise en page.
class AppBreakpoints {
  /// En dessous : téléphone (barre de navigation en bas).
  static const double compact = 760;

  /// En dessous : barre latérale réduite aux icônes.
  static const double wide = 1180;
}
