import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/role_permissions.dart';
import '../../../shared/presentation/project_module_scaffold.dart';
import '../../devis/presentation/devis_list_page.dart';
import '../../quantitatif/presentation/imported_quantities_page.dart';
import '../../quantitatif/presentation/quantitatif_page.dart';
import '../../situations/presentation/situations_tab.dart';
import '../../settings/presentation/providers/role_permissions_providers.dart';
import 'metrage_page.dart';

/// Onglets du module « Métré & Devis ».
enum MetreTab { metre, quantitatif, excel, devis, factures, situations }

/// Module unique « Métré & Devis » : métré des espaces, quantitatif,
/// quantités importées, puis devis, factures et situations de travaux. Tous les onglets partagent
/// le chantier sélectionné. Les onglets d'un module fermé au rôle (droits
/// par rôle) ne sont pas affichés.
class MetreQuantitatifPage extends ConsumerWidget {
  const MetreQuantitatifPage({super.key, this.initialTab = MetreTab.metre});

  final MetreTab initialTab;

  static const _tabs = {
    MetreTab.metre: ('metrage', Icons.straighten_outlined, 'Métré'),
    MetreTab.quantitatif: ('metrage', Icons.calculate_outlined, 'Quantitatif'),
    MetreTab.excel: ('metrage', Icons.table_view_outlined, 'Quantités Excel'),
    MetreTab.devis: ('devis', Icons.request_quote_outlined, 'Devis'),
    MetreTab.factures: ('devis', Icons.receipt_long_outlined, 'Factures'),
    MetreTab.situations: ('devis', Icons.stacked_line_chart, 'Situations'),
  };

  static Widget _content(MetreTab tab) => switch (tab) {
        MetreTab.metre => const MetragePage(),
        MetreTab.quantitatif => const QuantitatifPage(),
        MetreTab.excel => const ImportedQuantitiesPage(),
        MetreTab.devis => const DevisListPage(only: 0),
        MetreTab.factures => const DevisListPage(only: 1),
        MetreTab.situations => const SituationsTab(),
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metre = ref.watch(moduleLevelProvider('metrage'));
    final devis = ref.watch(moduleLevelProvider('devis'));
    final tabs = [
      for (final tab in MetreTab.values)
        if ((_tabs[tab]!.$1 == 'metrage' ? metre : devis) !=
            PermissionLevel.none)
          tab,
    ];
    if (tabs.isEmpty) {
      return const SizedBox.shrink();
    }
    final initial = tabs.indexOf(initialTab);

    return DefaultTabController(
      // Nouvelle adresse (menu, tableau de bord…) : on rouvre sur l'onglet.
      key: ValueKey('${initialTab.name}:${tabs.length}'),
      length: tabs.length,
      initialIndex: initial < 0 ? 0 : initial,
      child: ProjectModuleScaffold(
        appBar: AppBar(
          title: const Text('Métré & Devis'),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              for (final tab in tabs)
                Tab(icon: Icon(_tabs[tab]!.$2), text: _tabs[tab]!.$3),
            ],
          ),
        ),
        body: EmbeddedModuleScope(
          child: TabBarView(children: [
            for (final tab in tabs) _content(tab),
          ]),
        ),
      ),
    );
  }
}
