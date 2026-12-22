import 'package:flutter/material.dart';

import '../../../shared/presentation/module_hub_page.dart';
import '../../budget/presentation/budget_page.dart';
import '../../devis/presentation/devis_list_page.dart';
import '../../encaissements/presentation/encaissements_page.dart';
import '../../situations/presentation/situations_tab.dart';

/// Onglets du module « Finances ».
enum FinancesTab { devis, factures, situations, encaissements, budget }

/// Module « Finances » : tout ce que rapporte un chantier, du devis au
/// budget — devis, factures, situations de travaux, encaissements, budget
/// et rentabilité. Tous les onglets partagent le chantier sélectionné ; les
/// onglets fermés au rôle ne sont pas affichés.
class FinancesPage extends StatelessWidget {
  const FinancesPage({super.key, this.initialTab = FinancesTab.devis});

  final FinancesTab initialTab;

  static final tabs = <ModuleHubTab<FinancesTab>>[
    ModuleHubTab(
      id: FinancesTab.devis,
      module: 'devis',
      icon: Icons.request_quote_outlined,
      label: 'Devis',
      builder: () => const DevisListPage(only: 0),
    ),
    ModuleHubTab(
      id: FinancesTab.factures,
      module: 'devis',
      icon: Icons.receipt_long_outlined,
      label: 'Factures',
      builder: () => const DevisListPage(only: 1),
    ),
    ModuleHubTab(
      id: FinancesTab.situations,
      module: 'devis',
      icon: Icons.stacked_line_chart_rounded,
      label: 'Situations',
      builder: () => const SituationsTab(),
    ),
    ModuleHubTab(
      id: FinancesTab.encaissements,
      module: 'encaissements',
      icon: Icons.point_of_sale_outlined,
      label: 'Encaissements',
      builder: () => const EncaissementsPage(),
    ),
    ModuleHubTab(
      id: FinancesTab.budget,
      module: 'budget',
      icon: Icons.account_balance_wallet_outlined,
      label: 'Budget',
      builder: () => const BudgetPage(),
    ),
  ];

  @override
  Widget build(BuildContext context) => ModuleHubPage<FinancesTab>(
        title: 'Finances',
        tabs: tabs,
        initialTab: initialTab,
      );
}
