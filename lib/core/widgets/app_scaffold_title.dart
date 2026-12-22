import 'package:flutter/material.dart';

import '../../shared/presentation/premium_ui.dart';

/// En-tête de module : même bandeau que les autres rubriques (titre,
/// sous-titre et action principale).
class AppScaffoldTitle extends StatelessWidget {
  const AppScaffoldTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
  });

  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return PremiumHeroHeader(
      title: title,
      subtitle: subtitle ?? '',
      trailing: action,
    );
  }
}
