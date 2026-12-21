import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_palette_colors.dart';
import '../../../app/theme/module_colors.dart';
import '../../../core/models/project.dart';
import '../../../core/models/role_permissions.dart';
import '../../../core/models/site_journal_entry.dart';
import '../../../core/utils/formatting.dart';
import '../../../shared/presentation/premium_ui.dart';
import '../../../shared/presentation/project_module_scaffold.dart';
import '../../projects/presentation/providers/project_scope_provider.dart';
import '../../projects/presentation/providers/projects_providers.dart';
import '../../projects/presentation/providers/selected_project_provider.dart';
import '../../settings/presentation/providers/role_permissions_providers.dart';
import 'journal_entry_page.dart';
import 'journal_providers.dart';

/// Journal de chantier : une page par chantier et par jour. Le mois s'affiche
/// d'un coup d'œil (chiffres, calendrier des jours remplis), puis les pages
/// du plus récent au plus ancien.
class JournalPage extends ConsumerStatefulWidget {
  const JournalPage({super.key, this.today});

  /// Date du jour (fixée par les tests).
  final DateTime? today;

  @override
  ConsumerState<JournalPage> createState() => _JournalPageState();
}

class _JournalPageState extends ConsumerState<JournalPage> {
  late final DateTime _today = dateOnly(widget.today ?? DateTime.now());
  late DateTime _month = DateTime(_today.year, _today.month);

  bool get _isCurrentMonth =>
      _month.year == _today.year && _month.month == _today.month;

  void _shiftMonth(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// Ouvre la page d'un jour (création si elle n'existe pas encore).
  Future<void> _open({
    required DateTime day,
    SiteJournalEntry? entry,
    required bool canEdit,
  }) async {
    Project? project;
    final projects = await ref.read(projectsProvider.future);
    if (entry != null) {
      project = projects.where((p) => p.id == entry.projectId).firstOrNull;
    } else {
      project = await ref.read(selectedProjectProvider.future);
    }
    if (!mounted) {
      return;
    }
    if (project == null && entry == null) {
      _snack('Créez d’abord un projet pour tenir son journal.');
      return;
    }
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => JournalEntryPage(
        project: project,
        day: day,
        entry: entry,
        readOnly: !canEdit,
        today: _today,
      ),
    ));
    if (saved == true) {
      ref.invalidate(journalMonthEntriesProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final canEdit =
        ref.watch(moduleLevelProvider('journal')) == PermissionLevel.edit;
    final allProjects = ref.watch(projectScopeAllProvider);
    final projectNames = {
      for (final p in ref.watch(projectsProvider).value ?? const <Project>[])
        p.id: p.name,
    };
    final entriesAsync = ref.watch(journalMonthEntriesProvider(_month));

    return ProjectModuleScaffold(
      appBar: AppBar(
        title: const Text('Journal de chantier'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(journalMonthEntriesProvider),
          ),
        ],
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              onPressed: () => _open(day: _today, canEdit: true),
              icon: const Icon(Icons.edit_note),
              label: const Text('Journal du jour'),
            )
          : null,
      body: entriesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorView(
          error: error,
          onRetry: () => ref.invalidate(journalMonthEntriesProvider),
        ),
        data: (entries) {
          final summary = JournalSummary.of(entries);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              _MonthBar(
                label: journalMonthLabel(_month),
                onPrevious: () => _shiftMonth(-1),
                onNext: _isCurrentMonth ? null : () => _shiftMonth(1),
                onToday: _isCurrentMonth
                    ? null
                    : () => setState(
                        () => _month = DateTime(_today.year, _today.month)),
              ),
              const SizedBox(height: 12),
              _SummaryTiles(summary: summary),
              if (!allProjects) ...[
                const SizedBox(height: 14),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: _MonthCalendar(
                      month: _month,
                      today: _today,
                      entries: entries,
                      onDay: (day, entry) => (entry != null || canEdit)
                          ? _open(day: day, entry: entry, canEdit: canEdit)
                          : null,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              PremiumSectionHeader(
                title: 'Pages du mois',
                subtitle: entries.isEmpty
                    ? null
                    : 'Touchez une page pour la lire'
                        '${canEdit ? ' ou la compléter' : ''}.',
              ),
              const SizedBox(height: 8),
              if (entries.isEmpty)
                _EmptyMonth(canEdit: canEdit)
              else
                for (final entry in entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: JournalEntryCard(
                      entry: entry,
                      projectName:
                          allProjects ? projectNames[entry.projectId] : null,
                      onTap: () =>
                          _open(day: entry.day, entry: entry, canEdit: canEdit),
                    ),
                  ),
              if (entries.isNotEmpty)
                Center(
                  child: Text(
                    'Pour imprimer le journal : module Rapports, '
                    'rubrique « Journal de chantier ».',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.textSoft, fontSize: 12.5),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _MonthBar extends StatelessWidget {
  const _MonthBar({
    required this.label,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
  });

  final String label;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onToday;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    return Row(children: [
      IconButton.filledTonal(
        tooltip: 'Mois précédent',
        onPressed: onPrevious,
        icon: const Icon(Icons.chevron_left),
      ),
      Expanded(
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: colors.title,
          ),
        ),
      ),
      if (onToday != null)
        TextButton(onPressed: onToday, child: const Text('Ce mois-ci')),
      IconButton.filledTonal(
        tooltip: 'Mois suivant',
        onPressed: onNext,
        icon: const Icon(Icons.chevron_right),
      ),
    ]);
  }
}

class _SummaryTiles extends StatelessWidget {
  const _SummaryTiles({required this.summary});

  final JournalSummary summary;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final tiles = [
      PremiumMetricTile(
        label: 'Jours renseignés',
        value: '${summary.days}',
        icon: Icons.menu_book_outlined,
        color: ModuleColors.journal,
      ),
      PremiumMetricTile(
        label: 'Effectif moyen',
        value: summary.averageLabel,
        icon: Icons.groups_outlined,
        color: ModuleColors.planning,
      ),
      PremiumMetricTile(
        label: 'Jours d’arrêt',
        value: '${summary.stoppedDays}',
        icon: Icons.block,
        color: summary.stoppedDays > 0 ? colors.danger : colors.textSoft,
      ),
      PremiumMetricTile(
        label: 'Problèmes signalés',
        value: '${summary.issueDays}',
        icon: Icons.warning_amber_rounded,
        color: summary.issueDays > 0 ? colors.warning : colors.textSoft,
      ),
      PremiumMetricTile(
        label: 'Photos',
        value: '${summary.photos}',
        icon: Icons.photo_camera_outlined,
        color: ModuleColors.documents,
      ),
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final columns = (constraints.maxWidth / 210).floor().clamp(2, 5);
      const gap = 10.0;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [for (final t in tiles) SizedBox(width: width, child: t)],
      );
    });
  }
}

/// Calendrier du mois : chaque jour est une case colorée (rempli, arrêt,
/// problème, manquant), pour voir tout de suite les jours oubliés.
class _MonthCalendar extends StatelessWidget {
  const _MonthCalendar({
    required this.month,
    required this.today,
    required this.entries,
    required this.onDay,
  });

  final DateTime month;
  final DateTime today;
  final List<SiteJournalEntry> entries;
  final void Function(DateTime day, SiteJournalEntry? entry) onDay;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final byDay = {for (final e in entries) e.day.day: e};
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    final leading = DateTime(month.year, month.month).weekday - 1;

    Widget legend(Color color, String label, {bool outlined = false}) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: outlined ? null : color,
                border: outlined ? Border.all(color: color, width: 1.5) : null,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 5),
            Text(label, style: TextStyle(fontSize: 12, color: colors.textSoft)),
          ],
        );

    return PremiumSurfaceCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            for (final d in const ['L', 'M', 'M', 'J', 'V', 'S', 'D'])
              Expanded(
                child: Text(
                  d,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colors.textSoft,
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 6),
          for (var week = 0; week * 7 < leading + lastDay; week++)
            Row(children: [
              for (var col = 0; col < 7; col++)
                Expanded(
                  child: Builder(builder: (context) {
                    final dayNumber = week * 7 + col - leading + 1;
                    if (dayNumber < 1 || dayNumber > lastDay) {
                      return const SizedBox(height: 40);
                    }
                    final day = DateTime(month.year, month.month, dayNumber);
                    final entry = byDay[dayNumber];
                    return _DayCell(
                      day: dayNumber,
                      entry: entry,
                      isToday: day == today,
                      isFuture: day.isAfter(today),
                      onTap:
                          day.isAfter(today) ? null : () => onDay(day, entry),
                    );
                  }),
                ),
            ]),
          const SizedBox(height: 8),
          Wrap(spacing: 14, runSpacing: 6, children: [
            legend(colors.success, 'Rempli'),
            legend(colors.warning, 'Problème'),
            legend(colors.danger, 'Arrêt'),
            legend(colors.border, 'À remplir', outlined: true),
          ]),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.entry,
    required this.isToday,
    required this.isFuture,
    required this.onTap,
  });

  final int day;
  final SiteJournalEntry? entry;
  final bool isToday;
  final bool isFuture;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final e = entry;
    final Color? fill = e == null
        ? null
        : e.isStopped
            ? colors.danger
            : e.hasIssues
                ? colors.warning
                : colors.success;
    final foreground = fill != null
        ? Colors.white
        : isFuture
            ? colors.textSoft.withValues(alpha: 0.5)
            : colors.text;
    return Padding(
      padding: const EdgeInsets.all(2.5),
      child: Material(
        color: fill ?? Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: isToday
              ? BorderSide(color: colors.yellow, width: 2.5)
              : fill == null && !isFuture
                  ? BorderSide(color: colors.border, width: 1.2)
                  : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: SizedBox(
            height: 35,
            child: Center(
              child: Text(
                '$day',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: foreground,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Une page du journal, résumée pour la liste.
class JournalEntryCard extends StatelessWidget {
  const JournalEntryCard({
    super.key,
    required this.entry,
    this.projectName,
    this.onTap,
  });

  final SiteJournalEntry entry;

  /// Nom du chantier (affiché quand la liste mélange plusieurs chantiers).
  final String? projectName;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final weather = entry.weather;
    final accent = entry.isStopped
        ? colors.danger
        : entry.hasIssues
            ? colors.warning
            : ModuleColors.journal;
    final byline = [
      if (projectName != null) projectName!,
      if (entry.authorName.isNotEmpty) 'par ${entry.authorName}',
    ].join(' · ');

    return PremiumSurfaceCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Liseré de couleur (la carte arrondit déjà ses coins).
            Container(width: 6, color: accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _DateBadge(day: entry.day, color: accent),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                journalDayLabel(entry.day),
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: colors.title,
                                ),
                              ),
                              if (byline.isNotEmpty)
                                Text(
                                  byline,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: colors.textSoft,
                                  ),
                                ),
                              const SizedBox(height: 6),
                              Wrap(spacing: 6, runSpacing: 6, children: [
                                if (entry.isStopped)
                                  _Pill(
                                    icon: Icons.block,
                                    label: 'Chantier arrêté',
                                    color: colors.danger,
                                    strong: true,
                                  ),
                                if (weather != null)
                                  _Pill(
                                    icon: weather.icon,
                                    label: weather.label,
                                    color: colors.info,
                                  ),
                                if (entry.workersCount > 0)
                                  _Pill(
                                    icon: Icons.groups_outlined,
                                    label: '${entry.workersCount} présent'
                                        '${entry.workersCount > 1 ? 's' : ''}',
                                    color: ModuleColors.planning,
                                  ),
                                if (entry.photoPaths.isNotEmpty)
                                  _Pill(
                                    icon: Icons.photo_camera_outlined,
                                    label: '${entry.photoPaths.length}',
                                    color: ModuleColors.documents,
                                  ),
                              ]),
                            ],
                          ),
                        ),
                      ],
                    ),
                    _Line(
                      icon: Icons.construction,
                      label: 'Travaux',
                      text: entry.workDone,
                      color: ModuleColors.journal,
                    ),
                    _Line(
                      icon: Icons.local_shipping_outlined,
                      label: 'Livraisons',
                      text: entry.deliveries,
                      color: ModuleColors.achats,
                    ),
                    _Line(
                      icon: Icons.warning_amber_rounded,
                      label:
                          entry.isStopped ? 'Arrêt / problèmes' : 'Problèmes',
                      text: entry.issues,
                      color: colors.danger,
                    ),
                    _Line(
                      icon: Icons.groups_2_outlined,
                      label: 'Visites',
                      text: entry.visits,
                      color: colors.purple,
                    ),
                    if (entry.photoPaths.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 64,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: entry.photoPaths.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 6),
                          itemBuilder: (context, i) => JournalPhotoThumb(
                            path: entry.photoPaths[i],
                            size: 64,
                            onTap: () =>
                                showJournalPhotos(context, entry.photoPaths, i),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DateBadge extends StatelessWidget {
  const _DateBadge({required this.day, required this.color});

  final DateTime day;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 50,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(children: [
        Text(
          '${day.day}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w900,
            height: 1.1,
          ),
        ),
        Text(
          journalWeekdays[day.weekday - 1].substring(0, 3).toUpperCase(),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
      ]),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.icon,
    required this.label,
    required this.color,
    this.strong = false,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final foreground = strong ? Colors.white : colors.text;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: strong ? color : colors.tint(color),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: strong ? Colors.white : color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: foreground,
          ),
        ),
      ]),
    );
  }
}

/// Une rubrique de la page (masquée si vide).
class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.label,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (text.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    final colors = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(
                  text: '$label : ',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: colors.title,
                  ),
                ),
                TextSpan(text: text.trim()),
              ]),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14, color: colors.text, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyMonth extends StatelessWidget {
  const _EmptyMonth({required this.canEdit});

  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    return PremiumSurfaceCard(
      child: Column(children: [
        const Icon(Icons.menu_book_outlined,
            size: 40, color: ModuleColors.journal),
        const SizedBox(height: 8),
        Text(
          'Aucune page ce mois-ci.',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15,
            color: colors.title,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          canEdit
              ? 'Chaque jour, notez la météo, l’effectif, les travaux faits, '
                  'les livraisons et les problèmes, avec des photos. '
                  'Bouton « Journal du jour » en bas.'
              : 'Les pages saisies par l’équipe apparaîtront ici.',
          textAlign: TextAlign.center,
          style: TextStyle(color: colors.textSoft),
        ),
      ]),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final text = '$error';
    final missingTable = text.contains('site_journal_entries');
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.cloud_off, size: 40, color: context.palette.danger),
          const SizedBox(height: 10),
          Text(
            missingTable
                ? 'Le journal n’est pas encore activé dans la base '
                    '(script SQL 2026_journal_chantier.sql).'
                : 'Lecture du journal impossible : $text',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Réessayer'),
          ),
        ]),
      ),
    );
  }
}

/// Vignette d'une photo enregistrée.
class JournalPhotoThumb extends ConsumerWidget {
  const JournalPhotoThumb({
    super.key,
    required this.path,
    this.size = 72,
    this.onTap,
  });

  final String path;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.palette;
    final url = ref.watch(journalPhotoUrlProvider(path));
    Widget placeholder(IconData icon) => Container(
          color: colors.surfaceAlt,
          alignment: Alignment.center,
          child: Icon(icon, color: colors.textSoft, size: 22),
        );
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: size,
          height: size,
          child: url.when(
            loading: () => placeholder(Icons.photo_outlined),
            error: (_, __) => placeholder(Icons.broken_image_outlined),
            data: (u) => Image.network(
              u,
              fit: BoxFit.cover,
              cacheWidth: (size * 3).round(),
              errorBuilder: (_, __, ___) =>
                  placeholder(Icons.broken_image_outlined),
            ),
          ),
        ),
      ),
    );
  }
}

/// Photos en grand, à faire défiler.
Future<void> showJournalPhotos(
    BuildContext context, List<String> paths, int initial) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (_) => _PhotoViewer(paths: paths, initial: initial),
  );
}

class _PhotoViewer extends ConsumerStatefulWidget {
  const _PhotoViewer({required this.paths, required this.initial});

  final List<String> paths;
  final int initial;

  @override
  ConsumerState<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends ConsumerState<_PhotoViewer> {
  late final _controller = PageController(initialPage: widget.initial);
  late int _index = widget.initial;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(children: [
        PageView.builder(
          controller: _controller,
          itemCount: widget.paths.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (context, i) {
            final url = ref.watch(journalPhotoUrlProvider(widget.paths[i]));
            return url.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, __) => const Center(
                child: Icon(Icons.broken_image_outlined,
                    color: Colors.white54, size: 48),
              ),
              data: (u) => InteractiveViewer(
                maxScale: 5,
                child: Center(child: Image.network(u, fit: BoxFit.contain)),
              ),
            );
          },
        ),
        Positioned(
          top: 8,
          right: 8,
          child: IconButton.filled(
            tooltip: 'Fermer',
            style: IconButton.styleFrom(backgroundColor: Colors.black54),
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, color: Colors.white),
          ),
        ),
        if (widget.paths.length > 1)
          Positioned(
            bottom: 16,
            left: 0,
            right: 0,
            child: Center(
              child: Text(
                '${_index + 1} / ${widget.paths.length}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
