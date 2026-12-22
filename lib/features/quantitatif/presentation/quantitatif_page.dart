import 'package:flutter/material.dart';
import 'package:mdi_build/shared/presentation/project_module_scaffold.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/enums/record_status.dart';
import '../../../core/enums/space_type.dart';
import '../../../core/models/purchase.dart';
import '../../../core/models/purchase_item.dart';
import '../../../core/models/quantity_line.dart';
import '../../../core/models/space_item.dart';
import '../../../core/services/quantity_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../shared/presentation/module_filters.dart';
import '../../../shared/presentation/premium_ui.dart';
import '../../../shared/presentation/project_selector_card.dart';
import '../../achats/presentation/providers/purchases_providers.dart';
import '../../achats/presentation/widgets/purchase_form.dart';
import '../../metrage/presentation/providers/spaces_providers.dart';
import '../../projects/presentation/providers/current_profile_provider.dart';
import '../../projects/presentation/providers/selected_project_provider.dart';

class QuantitatifPage extends ConsumerStatefulWidget {
  const QuantitatifPage({super.key});

  @override
  ConsumerState<QuantitatifPage> createState() => _QuantitatifPageState();
}

class _QuantitatifPageState extends ConsumerState<QuantitatifPage> {
  String _searchQuery = '';
  String _status = 'all';
  String _type = 'all';
  String _level = 'all';
  final _verticalController = ScrollController();
  final _horizontalController = ScrollController();

  @override
  void dispose() {
    _verticalController.dispose();
    _horizontalController.dispose();
    super.dispose();
  }

  List<SpaceItem> _filterSpaces(List<SpaceItem> spaces) {
    final query = _searchQuery.trim().toLowerCase();
    return spaces.where((space) {
      final text =
          '${space.name} ${space.levelName} ${space.type.label} ${space.status.label}';
      return (query.isEmpty || text.toLowerCase().contains(query)) &&
          (_status == 'all' || space.status.dbValue == _status) &&
          (_type == 'all' || space.type.dbValue == _type) &&
          (_level == 'all' || space.levelName == _level);
    }).toList();
  }

  void _resetFilters() => setState(() {
        _searchQuery = '';
        _status = 'all';
        _type = 'all';
        _level = 'all';
      });

  Future<void> _openGeneratePurchaseDialog(
    BuildContext context,
    WidgetRef ref, {
    required QuantityLine line,
    required String projectId,
    required String projectName,
  }) async {
    final profile = await ref.read(currentProfileProvider.future);
    final authUser = SupabaseService.client.auth.currentUser;

    if (profile == null || authUser == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profil utilisateur introuvable.')),
        );
      }
      return;
    }

    final purchaseItems = <PurchaseItem>[
      if (line.floorArea > 0)
        PurchaseItem(
          id: '',
          purchaseId: '',
          article: 'Quantité sol - ${line.spaceName}',
          description: 'Surface sol à approvisionner depuis le quantitatif',
          quantity: line.floorArea,
          unit: 'm²',
          unitPrice: 0,
          notes: '',
          sortOrder: 0,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      if (line.ceilingArea > 0)
        PurchaseItem(
          id: '',
          purchaseId: '',
          article: 'Quantité plafond - ${line.spaceName}',
          description: 'Surface plafond à approvisionner depuis le quantitatif',
          quantity: line.ceilingArea,
          unit: 'm²',
          unitPrice: 0,
          notes: '',
          sortOrder: 1,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      if (line.netWallArea > 0)
        PurchaseItem(
          id: '',
          purchaseId: '',
          article: 'Quantité murs nets - ${line.spaceName}',
          description:
              'Surface murs nets à approvisionner depuis le quantitatif',
          quantity: line.netWallArea,
          unit: 'm²',
          unitPrice: 0,
          notes: '',
          sortOrder: 2,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
    ];

    final draftPurchase = Purchase(
      id: '',
      companyId: profile.companyId,
      projectId: projectId,
      title: 'Achat généré - ${line.spaceName}',
      lot: line.spaceType.toString(),
      notes: 'Généré depuis le quantitatif de $projectName',
      status: 'brouillon',
      requestedBy: authUser.id,
      approvedBy: null,
      orderedBy: null,
      deliveredBy: null,
      cancelledBy: null,
      archivedBy: null,
      approvedAt: null,
      orderedAt: null,
      deliveredAt: null,
      cancelledAt: null,
      archivedAt: null,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    if (!context.mounted) {
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Générer achat depuis le quantitatif'),
          content: SizedBox(
            width: 760,
            child: PurchaseForm(
              projectOptions: [
                DropdownMenuItem<String>(
                  value: projectId,
                  child: Text(projectName),
                ),
              ],
              initialPurchase: draftPurchase,
              initialItems: purchaseItems,
              onSubmit: (value) async {
                final purchase = Purchase(
                  id: '',
                  companyId: profile.companyId,
                  projectId: value.projectId,
                  title: value.title,
                  lot: value.lot,
                  notes: value.notes,
                  supplierId: value.supplierId,
                  status: 'brouillon',
                  requestedBy: authUser.id,
                  approvedBy: null,
                  orderedBy: null,
                  deliveredBy: null,
                  cancelledBy: null,
                  archivedBy: null,
                  approvedAt: null,
                  orderedAt: null,
                  deliveredAt: null,
                  cancelledAt: null,
                  archivedAt: null,
                  createdAt: DateTime.now(),
                  updatedAt: DateTime.now(),
                );

                await ref.read(purchasesRepositoryProvider).createPurchase(
                      purchase,
                      value.items,
                    );

                ref.invalidate(activePurchasesProvider);
                ref.invalidate(archivedPurchasesProvider);

                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                        content: Text('Achat généré depuis le quantitatif.')),
                  );
                }
              },
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedProjectAsync = ref.watch(selectedProjectProvider);
    final spacesAsync = ref.watch(spacesProvider);
    final quantityService = QuantityService();

    return ProjectModuleScaffold(
      appBar: AppBar(title: const Text('Quantitatif')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: AdaptiveHeaderColumn(
          children: [
            selectedProjectAsync.when(
              data: (project) => PremiumHeroHeader(
                title: 'Quantitatif',
                subtitle: project == null
                    ? 'Aucun projet courant.'
                    : 'Projet courant : ${project.name}',
                trailing: ElevatedButton.icon(
                  onPressed: () {
                    // Dans « Études & métré », on change d'onglet.
                    final tabs = DefaultTabController.maybeOf(context);
                    tabs == null ? context.go('/metrage') : tabs.animateTo(0);
                  },
                  icon: const Icon(Icons.straighten_outlined),
                  label: const Text('Ajouter / modifier un espace'),
                ),
              ),
              loading: () => const Align(
                alignment: Alignment.centerLeft,
                child: Text('Chargement projet courant...'),
              ),
              error: (_, __) => const Align(
                alignment: Alignment.centerLeft,
                child: Text('Projet courant indisponible.'),
              ),
            ),
            const SizedBox(height: 12),
            selectedProjectAsync.maybeWhen(
              data: (project) => project == null
                  ? const SizedBox.shrink()
                  : ProjectSelectorCard(
                      currentProjectId: project.id,
                      labelText: 'Projet du quantitatif',
                    ),
              orElse: () => const SizedBox.shrink(),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Le quantitatif est calculé automatiquement depuis les espaces du Métré : pour créer, modifier, archiver ou annuler une ligne, fais-le depuis le module Métré.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 16),
            spacesAsync.maybeWhen(
              data: (spaces) {
                final levels = spaces
                    .map((space) => space.levelName)
                    .toSet()
                    .toList()
                  ..sort();
                if (_level != 'all' && !levels.contains(_level)) {
                  levels.add(_level);
                }
                return ModuleFilterBar(
                  searchQuery: _searchQuery,
                  onSearchChanged: (value) =>
                      setState(() => _searchQuery = value),
                  searchHint: 'Espace, niveau, type…',
                  resultLabel:
                      '${_filterSpaces(spaces).length} ligne(s) sur ${spaces.length} · Totaux des lignes affichées',
                  onReset: _resetFilters,
                  filters: [
                    ModuleFilterDropdown<String>(
                      value: _status,
                      label: 'Statut',
                      items: [
                        const DropdownMenuItem(
                            value: 'all', child: Text('Tous les statuts')),
                        for (final status in RecordStatus.values)
                          DropdownMenuItem(
                              value: status.dbValue, child: Text(status.label)),
                      ],
                      onChanged: (value) =>
                          setState(() => _status = value ?? 'all'),
                    ),
                    ModuleFilterDropdown<String>(
                      value: _type,
                      label: 'Type',
                      items: [
                        const DropdownMenuItem(
                            value: 'all', child: Text('Tous les types')),
                        for (final type in SpaceType.values)
                          DropdownMenuItem(
                              value: type.dbValue, child: Text(type.label)),
                      ],
                      onChanged: (value) =>
                          setState(() => _type = value ?? 'all'),
                    ),
                    ModuleFilterDropdown<String>(
                      value: _level,
                      label: 'Niveau',
                      items: [
                        const DropdownMenuItem(
                            value: 'all', child: Text('Tous les niveaux')),
                        for (final level in levels)
                          DropdownMenuItem(
                              value: level,
                              child:
                                  Text(level.isEmpty ? 'Sans niveau' : level)),
                      ],
                      onChanged: (value) =>
                          setState(() => _level = value ?? 'all'),
                    ),
                  ],
                );
              },
              orElse: () => const SizedBox.shrink(),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: spacesAsync.when(
                data: (spaces) {
                  final lines =
                      quantityService.buildLines(_filterSpaces(spaces));

                  if (lines.isEmpty) {
                    return PremiumSurfaceCard(
                      child: Center(
                          child: Text(spaces.isEmpty
                              ? 'Aucun espace pour ce projet. Ajoute un espace dans le module Métré.'
                              : 'Aucune ligne ne correspond aux filtres.')),
                    );
                  }

                  return selectedProjectAsync.when(
                    data: (project) {
                      return PremiumSurfaceCard(
                        padding: EdgeInsets.zero,
                        child: Scrollbar(
                          controller: _verticalController,
                          thumbVisibility: true,
                          notificationPredicate: (notification) =>
                              notification.metrics.axis == Axis.vertical,
                          child: Scrollbar(
                            controller: _horizontalController,
                            thumbVisibility: true,
                            notificationPredicate: (notification) =>
                                notification.metrics.axis == Axis.horizontal,
                            child: LayoutBuilder(
                                builder: (context, constraints) =>
                                    SingleChildScrollView(
                                      controller: _horizontalController,
                                      scrollDirection: Axis.horizontal,
                                      child: SizedBox(
                                        width: 1820,
                                        height: constraints.maxHeight,
                                        child: SingleChildScrollView(
                                          controller: _verticalController,
                                          child: DataTable(
                                            columns: const [
                                              DataColumn(label: Text('Espace')),
                                              DataColumn(label: Text('Type')),
                                              DataColumn(
                                                  label: Text('Sol\n(m²)')),
                                              DataColumn(
                                                  label: Text('Plafond\n(m²)')),
                                              DataColumn(
                                                  label:
                                                      Text('Murs bruts\n(m²)')),
                                              DataColumn(
                                                  label:
                                                      Text('Ouvertures\n(m²)')),
                                              DataColumn(
                                                  label:
                                                      Text('Murs nets\n(m²)')),
                                              DataColumn(
                                                  label:
                                                      Text('Périmètre\n(ml)')),
                                              DataColumn(label: Text('Action')),
                                            ],
                                            rows: [
                                              for (final line in lines)
                                                DataRow(
                                                  key: ValueKey(line.spaceId),
                                                  cells: [
                                                    DataCell(
                                                        Text(line.spaceName)),
                                                    DataCell(
                                                        Text(line.spaceType)),
                                                    DataCell(Text(line.floorArea
                                                        .toStringAsFixed(2)
                                                        .replaceAll('.', ','))),
                                                    DataCell(Text(line
                                                        .ceilingArea
                                                        .toStringAsFixed(2)
                                                        .replaceAll('.', ','))),
                                                    DataCell(Text(line
                                                        .grossWallArea
                                                        .toStringAsFixed(2)
                                                        .replaceAll('.', ','))),
                                                    DataCell(Text(line
                                                        .openingsArea
                                                        .toStringAsFixed(2)
                                                        .replaceAll('.', ','))),
                                                    DataCell(Text(line
                                                        .netWallArea
                                                        .toStringAsFixed(2)
                                                        .replaceAll('.', ','))),
                                                    DataCell(Text(line.perimeter
                                                        .toStringAsFixed(2)
                                                        .replaceAll('.', ','))),
                                                    DataCell(
                                                      ElevatedButton.icon(
                                                        onPressed: project ==
                                                                null
                                                            ? null
                                                            : () =>
                                                                _openGeneratePurchaseDialog(
                                                                  context,
                                                                  ref,
                                                                  line: line,
                                                                  projectId:
                                                                      project
                                                                          .id,
                                                                  projectName:
                                                                      project
                                                                          .name,
                                                                ),
                                                        icon: const Icon(Icons
                                                            .shopping_cart_outlined),
                                                        label: const Text(
                                                            'Générer achat'),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              if (lines.isNotEmpty)
                                                _totalsRow(context, lines),
                                            ],
                                          ),
                                        ),
                                      ),
                                    )),
                          ),
                        ),
                      );
                    },
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (error, _) =>
                        Center(child: Text('Erreur projet: $error')),
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Center(child: Text('Erreur: $error')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

DataRow _totalsRow(BuildContext context, List<QuantityLine> lines) {
  double sum(double Function(QuantityLine line) selector) =>
      lines.fold<double>(0, (total, line) => total + selector(line));

  final style = Theme.of(context)
      .textTheme
      .bodyMedium
      ?.copyWith(fontWeight: FontWeight.w900);

  Widget total(double value) =>
      Text(value.toStringAsFixed(2).replaceAll('.', ','), style: style);

  return DataRow(
    color: WidgetStateProperty.all(
      Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.3),
    ),
    cells: [
      DataCell(Text('Total affiché', style: style)),
      const DataCell(SizedBox.shrink()),
      DataCell(total(sum((line) => line.floorArea))),
      DataCell(total(sum((line) => line.ceilingArea))),
      DataCell(total(sum((line) => line.grossWallArea))),
      DataCell(total(sum((line) => line.openingsArea))),
      DataCell(total(sum((line) => line.netWallArea))),
      DataCell(total(sum((line) => line.perimeter))),
      const DataCell(SizedBox.shrink()),
    ],
  );
}
