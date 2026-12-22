import 'package:flutter/material.dart';

import '../../../shared/presentation/module_hub_page.dart';
import '../../quantitatif/presentation/imported_quantities_page.dart';
import '../../quantitatif/presentation/quantitatif_page.dart';
import '../../technique/presentation/technique_page.dart';
import 'metrage_page.dart';

/// Onglets du module « Études & métré ».
enum MetreTab { metre, quantitatif, excel, technique }

/// Module « Études & métré » : métré des espaces, quantitatif calculé,
/// quantités importées d'Excel et calculs techniques (béton, aciers). Tous
/// les onglets partagent le chantier sélectionné. Les onglets d'un module
/// fermé au rôle (droits par rôle) ne sont pas affichés.
class MetreQuantitatifPage extends StatelessWidget {
  const MetreQuantitatifPage({super.key, this.initialTab = MetreTab.metre});

  final MetreTab initialTab;

  static final tabs = <ModuleHubTab<MetreTab>>[
    ModuleHubTab(
      id: MetreTab.metre,
      module: 'metrage',
      icon: Icons.straighten_outlined,
      label: 'Métré',
      builder: () => const MetragePage(),
    ),
    ModuleHubTab(
      id: MetreTab.quantitatif,
      module: 'metrage',
      icon: Icons.calculate_outlined,
      label: 'Quantitatif',
      builder: () => const QuantitatifPage(),
    ),
    ModuleHubTab(
      id: MetreTab.excel,
      module: 'metrage',
      icon: Icons.table_view_outlined,
      label: 'Quantités Excel',
      builder: () => const ImportedQuantitiesPage(),
    ),
    ModuleHubTab(
      id: MetreTab.technique,
      module: 'technique',
      icon: Icons.engineering_outlined,
      label: 'Technique',
      builder: () => const TechniquePage(),
    ),
  ];

  @override
  Widget build(BuildContext context) => ModuleHubPage<MetreTab>(
        title: 'Études & métré',
        tabs: tabs,
        initialTab: initialTab,
      );
}
