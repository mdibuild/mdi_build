import 'package:flutter/material.dart';

import '../../../shared/presentation/module_hub_page.dart';
import '../../achats/presentation/achats_page.dart';
import '../../paye/presentation/paye_page.dart';
import 'projects_page.dart';

/// Onglets du module « Projets & dépenses ».
enum ProjetsTab { projets, achats, paye }

/// Module « Projets & dépenses » : les chantiers et ce qu'ils coûtent —
/// achats de matériaux et de prestations, paye de la main-d'œuvre.
class ProjetsDepensesPage extends StatelessWidget {
  const ProjetsDepensesPage({super.key, this.initialTab = ProjetsTab.projets});

  final ProjetsTab initialTab;

  static final tabs = <ModuleHubTab<ProjetsTab>>[
    ModuleHubTab(
      id: ProjetsTab.projets,
      module: 'projects',
      icon: Icons.apartment_outlined,
      label: 'Projets',
      builder: () => const ProjectsPage(),
    ),
    ModuleHubTab(
      id: ProjetsTab.achats,
      module: 'achats',
      icon: Icons.shopping_cart_outlined,
      label: 'Achats',
      builder: () => const AchatsPage(),
    ),
    ModuleHubTab(
      id: ProjetsTab.paye,
      module: 'paye',
      icon: Icons.payments_outlined,
      label: 'Paye & main-d’œuvre',
      builder: () => const PayePage(),
    ),
  ];

  @override
  Widget build(BuildContext context) => ModuleHubPage<ProjetsTab>(
        title: 'Projets & dépenses',
        tabs: tabs,
        initialTab: initialTab,
      );
}
