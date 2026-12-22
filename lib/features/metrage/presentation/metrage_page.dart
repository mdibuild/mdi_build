import 'package:mdi_build/shared/presentation/module_access.dart';
import 'package:flutter/material.dart';
import 'package:mdi_build/shared/presentation/project_module_scaffold.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_palette_colors.dart';
import '../../../core/enums/opening_type.dart';
import '../../../core/enums/record_status.dart';
import '../../../core/enums/space_type.dart';
import '../../../core/models/opening_item.dart';
import '../../../core/models/space_item.dart';
import '../../../core/widgets/app_scaffold_title.dart';
import '../../../shared/presentation/module_filters.dart';
import '../../../shared/presentation/premium_ui.dart';
import '../../../shared/presentation/project_selector_card.dart';
import '../../projects/presentation/providers/selected_project_provider.dart';
import 'providers/spaces_providers.dart';
import 'widgets/opening_form.dart';
import 'widgets/space_form.dart';

Color _recordStatusColor(AppPaletteColors colors, RecordStatus status) {
  switch (status) {
    case RecordStatus.brouillon:
      return colors.textSoft;
    case RecordStatus.enCours:
      return colors.info;
    case RecordStatus.valide:
      return colors.success;
    case RecordStatus.annule:
      return colors.danger;
    case RecordStatus.termine:
      return colors.petrol;
    case RecordStatus.archive:
      return colors.purple;
  }
}

class MetragePage extends ConsumerStatefulWidget {
  const MetragePage({super.key});

  @override
  ConsumerState<MetragePage> createState() => _MetragePageState();
}

class _MetragePageState extends ConsumerState<MetragePage> {
  String _searchQuery = '';
  String _status = 'all';
  String _type = 'all';
  String _level = 'all';

  List<SpaceItem> _filterSpaces(List<SpaceItem> spaces) {
    final query = _searchQuery.trim().toLowerCase();
    return spaces.where((space) {
      final text = '${space.name} ${space.levelName} ${space.type.label} '
          '${space.status.label} ${space.openings.map((opening) => opening.name).join(' ')}';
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

  Future<void> _openCreateSpaceDialog(
      BuildContext context, WidgetRef ref, String projectId) async {
    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Nouvel élément de métré'),
          content: SizedBox(
            width: 420,
            child: SpaceForm(
              onSubmit: (value) async {
                final selectedProject =
                    await ref.read(selectedProjectProvider.future);
                if (selectedProject == null) {
                  return;
                }

                final item = SpaceItem(
                  id: '',
                  companyId: selectedProject.companyId,
                  projectId: projectId,
                  type: value.type,
                  name: value.name,
                  levelName: value.levelName,
                  length: value.length,
                  width: value.width,
                  height: value.height,
                  quantity: value.quantity,
                  status: RecordStatus.brouillon,
                );
                await ref.read(spacesRepositoryProvider).createSpace(item);
                ref.invalidate(spacesProvider);
              },
            ),
          ),
        );
      },
    );
  }

  Future<void> _openEditSpaceDialog(
      BuildContext context, WidgetRef ref, SpaceItem space) async {
    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Modifier espace • ${space.name}'),
          content: SizedBox(
            width: 420,
            child: SpaceForm(
              initialValue: space,
              onSubmit: (value) async {
                final updated = SpaceItem(
                  id: space.id,
                  companyId: space.companyId,
                  projectId: space.projectId,
                  type: value.type,
                  name: value.name,
                  levelName: value.levelName,
                  length: value.length,
                  width: value.width,
                  height: value.height,
                  quantity: value.quantity,
                  status: space.status,
                  openings: space.openings,
                );
                await ref.read(spacesRepositoryProvider).updateSpace(updated);
                ref.invalidate(spacesProvider);
              },
            ),
          ),
        );
      },
    );
  }

  Future<void> _deleteSpace(
      BuildContext context, WidgetRef ref, SpaceItem space) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer espace'),
        content: Text('Supprimer "${space.name}" ?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Annuler')),
          ElevatedButton(
              style: PremiumButtonStyles.destructive(context),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Supprimer')),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    await ref.read(spacesRepositoryProvider).deleteSpace(space.id);
    ref.invalidate(spacesProvider);
  }

  Future<void> _changeSpaceStatus(BuildContext context, WidgetRef ref,
      SpaceItem space, RecordStatus newStatus) async {
    if (newStatus == space.status) {
      return;
    }

    await ref
        .read(spacesRepositoryProvider)
        .updateSpace(space.copyWith(status: newStatus));
    ref.invalidate(spacesProvider);

    if (!context.mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${space.name} : ${newStatus.label}')),
    );
  }

  Future<void> _openCreateOpeningDialog(
      BuildContext context, WidgetRef ref, SpaceItem space) async {
    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Nouvelle ouverture • ${space.name}'),
          content: SizedBox(
            width: 420,
            child: OpeningForm(
              onSubmit: (value) async {
                final opening = OpeningItem(
                  id: '',
                  companyId: space.companyId,
                  projectId: space.projectId,
                  spaceId: space.id,
                  name: value.name,
                  openingType: value.openingType,
                  width: value.width,
                  height: value.height,
                  quantity: value.quantity,
                );
                await ref.read(spacesRepositoryProvider).createOpening(opening);
                ref.invalidate(spacesProvider);
              },
            ),
          ),
        );
      },
    );
  }

  Future<void> _openEditOpeningDialog(BuildContext context, WidgetRef ref,
      SpaceItem space, OpeningItem opening) async {
    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Modifier ouverture • ${opening.name}'),
          content: SizedBox(
            width: 420,
            child: OpeningForm(
              initialValue: opening,
              onSubmit: (value) async {
                final updated = OpeningItem(
                  id: opening.id,
                  companyId: opening.companyId,
                  projectId: opening.projectId,
                  spaceId: opening.spaceId,
                  name: value.name,
                  openingType: value.openingType,
                  width: value.width,
                  height: value.height,
                  quantity: value.quantity,
                );
                await ref.read(spacesRepositoryProvider).updateOpening(updated);
                ref.invalidate(spacesProvider);
              },
            ),
          ),
        );
      },
    );
  }

  Future<void> _deleteOpening(
      BuildContext context, WidgetRef ref, OpeningItem opening) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer ouverture'),
        content: Text('Supprimer "${opening.name}" ?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Annuler')),
          ElevatedButton(
              style: PremiumButtonStyles.destructive(context),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Supprimer')),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    await ref.read(spacesRepositoryProvider).deleteOpening(opening.id);
    ref.invalidate(spacesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final spacesAsync = ref.watch(spacesProvider);
    final selectedProjectAsync = ref.watch(selectedProjectProvider);

    return ProjectModuleScaffold(
      appBar: AppBar(title: const Text('Métré')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: AdaptiveHeaderColumn(
          children: [
            selectedProjectAsync.when(
              data: (project) => AppScaffoldTitle(
                title: 'Métré',
                subtitle: project == null
                    ? 'Choisis un projet dans le module Projets.'
                    : 'Projet courant : ${project.name}',
                action: project == null
                    ? null
                    : ModuleEditGate(
                        module: 'metrage',
                        child: ElevatedButton.icon(
                          onPressed: () =>
                              _openCreateSpaceDialog(context, ref, project.id),
                          icon: const Icon(Icons.add),
                          label: const Text('Ajouter un espace'),
                        ),
                      ),
              ),
              loading: () => const AppScaffoldTitle(
                  title: 'Métré', subtitle: 'Chargement projet courant...'),
              error: (_, __) => const AppScaffoldTitle(
                  title: 'Métré', subtitle: 'Projet courant indisponible.'),
            ),
            const SizedBox(height: 12),
            selectedProjectAsync.maybeWhen(
              data: (project) => project == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: ProjectSelectorCard(
                        currentProjectId: project.id,
                        labelText: 'Projet du métré',
                      ),
                    ),
              orElse: () => const SizedBox.shrink(),
            ),
            const SizedBox(height: 16),
            spacesAsync.maybeWhen(
              data: (spaces) {
                final levels = spaces
                    .map((space) => space.levelName)
                    .toSet()
                    .toList()
                  ..sort();
                // Keep the chosen level visible if the active project changes.
                if (_level != 'all' && !levels.contains(_level)) {
                  levels.add(_level);
                }
                return ModuleFilterBar(
                  searchQuery: _searchQuery,
                  onSearchChanged: (value) =>
                      setState(() => _searchQuery = value),
                  searchHint: 'Espace, niveau, ouverture…',
                  resultLabel:
                      '${_filterSpaces(spaces).length} espace(s) sur ${spaces.length}',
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
                  final filtered = _filterSpaces(spaces);
                  if (filtered.isEmpty) {
                    return PremiumSurfaceCard(
                      child: Center(
                        child: Text(spaces.isEmpty
                            ? 'Aucun espace pour ce projet.'
                            : 'Aucun espace ne correspond aux filtres.'),
                      ),
                    );
                  }

                  return PremiumSurfaceCard(
                    padding: EdgeInsets.zero,
                    child: ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        final statusColor =
                            _recordStatusColor(context.palette, item.status);
                        return ExpansionTile(
                          key: ValueKey(item.id),
                          title: Text('${item.name} · ${item.type.label}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            '${item.levelName.isEmpty ? 'Sans niveau' : item.levelName} · sol ${_surface(item.floorArea, 'm²')} · murs nets ${_surface(item.netWallArea, 'm²')}',
                          ),
                          trailing: PopupMenuButton<RecordStatus>(
                            tooltip: 'Changer le statut',
                            onSelected: (value) =>
                                _changeSpaceStatus(context, ref, item, value),
                            itemBuilder: (context) => [
                              for (final value in RecordStatus.values)
                                PopupMenuItem(
                                  value: value,
                                  child: Text(value.label),
                                ),
                            ],
                            child: PremiumStatusBadge(
                              label: item.status.label,
                              backgroundColor:
                                  statusColor.withValues(alpha: 0.14),
                              foregroundColor: statusColor,
                              icon: Icons.expand_more,
                            ),
                          ),
                          childrenPadding:
                              const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          children: [
                            Wrap(
                              spacing: 12,
                              runSpacing: 12,
                              children: [
                                Chip(
                                    label: Text(
                                        'Brut murs : ${_surface(item.grossWallArea, 'm²')}')),
                                Chip(
                                    label: Text(
                                        'Ouvertures : ${_surface(item.openingsArea, 'm²')}')),
                                Chip(
                                    label: Text(
                                        'Net murs : ${_surface(item.netWallArea, 'm²')}')),
                                Chip(
                                    label: Text(
                                        'Plafond : ${_surface(item.ceilingArea, 'm²')}')),
                                Chip(
                                    label: Text(
                                        'Périmètre : ${_surface(item.perimeter, 'ml')}')),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              children: [
                                ModuleEditGate(
                                  module: 'metrage',
                                  child: ElevatedButton.icon(
                                    onPressed: () => _openCreateOpeningDialog(
                                        context, ref, item),
                                    icon: const Icon(Icons.add),
                                    label: const Text('Ajouter ouverture'),
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: () =>
                                      _openEditSpaceDialog(context, ref, item),
                                  icon: const Icon(Icons.edit_outlined),
                                  label: const Text('Modifier espace'),
                                ),
                                TextButton.icon(
                                  onPressed: () =>
                                      _deleteSpace(context, ref, item),
                                  icon: const Icon(Icons.delete_outline),
                                  label: const Text('Supprimer espace'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (item.openings.isEmpty)
                              const Align(
                                alignment: Alignment.centerLeft,
                                child: Text('Aucune ouverture.'),
                              )
                            else
                              Column(
                                children: [
                                  for (final opening in item.openings)
                                    ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                          '${opening.name} • ${OpeningType.fromDb(opening.openingType).label}'),
                                      subtitle: Text(
                                          '${opening.width} × ${opening.height} × ${opening.quantity}'),
                                      trailing: Wrap(
                                        spacing: 8,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                              _surface(opening.area, 'm²')),
                                          IconButton(
                                            onPressed: () =>
                                                _openEditOpeningDialog(context,
                                                    ref, item, opening),
                                            icon:
                                                const Icon(Icons.edit_outlined),
                                          ),
                                          IconButton(
                                            onPressed: () => _deleteOpening(
                                                context, ref, opening),
                                            icon: const Icon(
                                                Icons.delete_outline),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                          ],
                        );
                      },
                    ),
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

/// « 36,72 m² ».
String _surface(double value, String unit) =>
    '${value.toStringAsFixed(2).replaceAll('.', ',')} $unit';
