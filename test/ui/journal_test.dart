import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mdi_build/app/theme/app_palette.dart';
import 'package:mdi_build/app/theme/app_palette_colors.dart';
import 'package:mdi_build/core/enums/record_status.dart';
import 'package:mdi_build/core/enums/user_role.dart';
import 'package:mdi_build/core/models/app_user.dart';
import 'package:mdi_build/core/models/project.dart';
import 'package:mdi_build/core/models/role_permissions.dart';
import 'package:mdi_build/core/models/site_journal_entry.dart';
import 'package:mdi_build/features/journal/data/journal_repository.dart';
import 'package:mdi_build/features/journal/presentation/journal_page.dart';
import 'package:mdi_build/features/journal/presentation/journal_providers.dart';
import 'package:mdi_build/features/projects/presentation/providers/current_profile_provider.dart';
import 'package:mdi_build/features/projects/presentation/providers/project_scope_provider.dart';
import 'package:mdi_build/features/projects/presentation/providers/projects_providers.dart';
import 'package:mdi_build/features/projects/presentation/providers/selected_project_provider.dart';
import 'package:mdi_build/features/reports/domain/report_builder.dart';
import 'package:mdi_build/features/reports/domain/report_period.dart';
import 'package:mdi_build/features/settings/presentation/providers/role_permissions_providers.dart';

const _project = Project(
  id: 'p1',
  companyId: 'c1',
  name: 'Villa Hydra',
  clientName: '',
  location: '',
  description: '',
  budgetInitial: 0,
  progress: 0,
  status: RecordStatus.enCours,
);

final _today = DateTime(2026, 11, 23);

SiteJournalEntry _entry(
  int day, {
  String id = '',
  int workers = 0,
  bool stopped = false,
  String work = '',
  String issues = '',
  List<String> photos = const [],
}) =>
    SiteJournalEntry(
      id: id.isEmpty ? 'e$day' : id,
      companyId: 'c1',
      projectId: 'p1',
      day: DateTime(2026, 11, day),
      weather: JournalWeather.soleil,
      workersCount: workers,
      isStopped: stopped,
      workDone: work,
      issues: issues,
      photoPaths: photos,
      authorName: 'Med',
    );

/// Faux dépôt en mémoire.
class _Repo implements JournalRepository {
  _Repo(this.entries);

  final List<SiteJournalEntry> entries;
  final saved = <SiteJournalEntry>[];

  @override
  Future<List<SiteJournalEntry>> fetchEntries({
    required String companyId,
    String? projectId,
    required DateTime from,
    required DateTime to,
  }) async =>
      [
        for (final e in entries)
          if (!e.day.isBefore(from) &&
              !e.day.isAfter(to) &&
              (projectId == null || e.projectId == projectId))
            e,
      ]..sort((a, b) => b.day.compareTo(a.day));

  @override
  Future<SiteJournalEntry?> fetchEntry(String projectId, DateTime day) async =>
      entries
          .where((e) => e.projectId == projectId && e.day == day)
          .firstOrNull;

  @override
  Future<SiteJournalEntry> save(SiteJournalEntry entry) async {
    final stored =
        entry.id.isEmpty ? entry.copyWith(id: 'new${entries.length}') : entry;
    entries.removeWhere((e) => e.id == stored.id);
    entries.add(stored);
    saved.add(stored);
    return stored;
  }

  @override
  Future<void> removePhotos(List<String> paths) async {}

  @override
  Future<String> photoUrl(String path) async => throw StateError('hors ligne');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(
  WidgetTester tester,
  _Repo repo, {
  PermissionLevel level = PermissionLevel.edit,
}) async {
  SharedPreferences.setMockInitialValues({});
  await tester.binding.setSurfaceSize(const Size(420, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final palette = appPalettes[AppPaletteId.clair]!;
  await tester.pumpWidget(ProviderScope(
    overrides: [
      journalRepositoryProvider.overrideWithValue(repo),
      currentProfileProvider.overrideWith((ref) async => const AppUser(
            id: 'u1',
            companyId: 'c1',
            email: '',
            fullName: 'Med',
            role: UserRole.chefProjet,
          )),
      rolePermissionsProvider.overrideWith((ref) async => RolePermissions({
            'chef_projet': {'journal': level},
          })),
      projectsProvider.overrideWith((ref) async => const [_project]),
      selectedProjectProvider.overrideWith((ref) async => _project),
      projectScopeAllProvider
          .overrideWith(() => ProjectScopeAll(initial: false)),
    ],
    child: MaterialApp(
      theme: ThemeData(extensions: [resolvePaletteColors(palette)]),
      home: JournalPage(today: _today),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  group('Journal : données', () {
    test('lecture et écriture d’une page', () {
      final entry = SiteJournalEntry.fromMap({
        'id': 'e1',
        'company_id': 'c1',
        'project_id': 'p1',
        'day': '2026-11-23',
        'weather': 'pluie',
        'workers_count': 12,
        'is_stopped': true,
        'work_done': 'Coffrage',
        'issues': 'Pluie forte',
        'photo_paths': ['a.jpg', 'b.jpg'],
        'author_name': 'Med',
      });
      expect(entry.day, DateTime(2026, 11, 23));
      expect(entry.weather, JournalWeather.pluie);
      expect(entry.photoPaths, ['a.jpg', 'b.jpg']);
      final map = entry.toMap();
      expect(map['day'], '2026-11-23');
      expect(map['weather'], 'pluie');
      expect(map['workers_count'], 12);
      expect(map['is_stopped'], isTrue);
      expect(
          SiteJournalEntry.fromMap({...map, 'id': 'x'}).issues, 'Pluie forte');
      expect(entry.copyWith(weather: () => null).weather, isNull);
      expect(journalDayLabel(entry.day), 'Lundi 23 novembre 2026');
    });

    test('page vierge, chiffres du mois et chemin des photos', () {
      expect(
          SiteJournalEntry(
                  id: '', companyId: 'c1', projectId: 'p1', day: _today)
              .isBlank,
          isTrue);
      final summary = JournalSummary.of([
        _entry(2, workers: 10, photos: ['a']),
        _entry(3, workers: 14, issues: 'Panne'),
        _entry(4, stopped: true, issues: 'Pluie'),
      ]);
      expect(summary.days, 3);
      expect(summary.averageWorkers, 12); // jour d'arrêt sans effectif ignoré
      expect(summary.averageLabel, '12');
      expect(
          JournalSummary.of([_entry(1, workers: 11), _entry(2, workers: 12)])
              .averageLabel,
          '11,5');
      expect(summary.workerDays, 24);
      expect(summary.stoppedDays, 1);
      expect(summary.issueDays, 2);
      expect(summary.photos, 1);
      expect(
        journalPhotoPath(
            projectId: 'p1',
            day: _today,
            fileName: 'photo chantier (1).JPG',
            now: DateTime.fromMicrosecondsSinceEpoch(42)),
        'projects/p1/journal/2026-11-23/42_photo_chantier_1_.JPG',
      );
      expect(journalPhotoMime('x.PNG'), 'image/png');
      expect(journalPhotoMime('x.jpg'), 'image/jpeg');
    });

    test('rapport : période, arrêt signalé et présences cumulées', () {
      final result = buildJournalReport(
        [
          _entry(20, workers: 8, work: 'Dalle\nPoteaux'),
          _entry(5, stopped: true, issues: 'Pluie'),
          SiteJournalEntry(
              id: 'old',
              companyId: 'c1',
              projectId: 'p1',
              day: DateTime(2026, 10, 30),
              workersCount: 50),
        ],
        ReportContext(
          period: ReportPeriod.custom(
              DateTime(2026, 11, 1), DateTime(2026, 11, 30)),
          names: const ReportNames(projects: {'p1': 'Villa Hydra'}),
          allProjects: false,
          today: _today,
        ),
      );
      final table = result.tables.single;
      expect(table.rows.length, 2);
      expect(table.rows.first.first, '05/11/2026'); // du plus ancien
      expect(table.rows.first, contains('ARRÊT — Pluie'));
      expect(table.rows.last, contains('Dalle · Poteaux'));
      expect(table.totalRow![2], '8'); // colonne Effectif
      expect(result.figures.firstWhere((f) => f.label == 'Jours d’arrêt').alert,
          isTrue);
    });
  });

  testWidgets('le mois s’affiche : chiffres, calendrier et pages',
      (tester) async {
    final repo = _Repo([
      _entry(20, workers: 10, work: 'Coulage dalle R+1'),
      _entry(21, stopped: true, issues: 'Pluie forte'),
      SiteJournalEntry(
          id: 'oct',
          companyId: 'c1',
          projectId: 'p1',
          day: DateTime(2026, 10, 2),
          workDone: 'Terrassement'),
    ]);
    await _pump(tester, repo);

    expect(find.text('Novembre 2026'), findsOneWidget);
    expect(find.text('Jours renseignés'), findsOneWidget);
    expect(find.text('Vendredi 20 novembre 2026'), findsOneWidget);
    expect(find.text('Samedi 21 novembre 2026'), findsOneWidget);
    expect(find.text('Chantier arrêté'), findsOneWidget);
    expect(find.textContaining('Coulage dalle R+1'), findsOneWidget);
    expect(find.textContaining('Terrassement'), findsNothing);

    await tester.tap(find.byTooltip('Mois précédent'));
    await tester.pumpAndSettle();
    expect(find.text('Octobre 2026'), findsOneWidget);
    expect(find.textContaining('Terrassement'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('journal du jour : saisie puis enregistrement', (tester) async {
    final repo = _Repo([]);
    await _pump(tester, repo);
    expect(find.text('Aucune page ce mois-ci.'), findsOneWidget);

    await tester.tap(find.text('Journal du jour'));
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle page du journal'), findsOneWidget);
    expect(find.text('Lundi 23 novembre 2026'), findsOneWidget);

    // Rien saisi : refus.
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Rien à enregistrer'), findsOneWidget);
    expect(repo.saved, isEmpty);

    await tester.tap(find.text('Pluie'));
    await tester.tap(find.byTooltip('Une de plus'));
    await tester.tap(find.byTooltip('Une de plus'));
    await tester.pump();
    await tester.enterText(
        find.byKey(const ValueKey('journal-work')), 'Ferraillage poteaux');
    await tester.enterText(
        find.byKey(const ValueKey('journal-issues')), 'Retard livraison fer');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    final saved = repo.saved.single;
    expect(saved.projectId, 'p1');
    expect(saved.day, _today);
    expect(saved.weather, JournalWeather.pluie);
    expect(saved.workersCount, 2);
    expect(saved.workDone, 'Ferraillage poteaux');
    expect(saved.issues, 'Retard livraison fer');
    expect(saved.authorName, 'Med');

    // Retour à la liste, la page apparaît.
    expect(find.text('Lundi 23 novembre 2026'), findsOneWidget);
    expect(find.textContaining('Ferraillage poteaux'), findsOneWidget);

    // Rouvrir le journal du jour reprend la même page.
    await tester.tap(find.text('Journal du jour'));
    await tester.pumpAndSettle();
    expect(find.text('Compléter la page'), findsOneWidget);
    expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('journal-workers')))
            .controller!
            .text,
        '2');
    expect(tester.takeException(), isNull);
  });

  testWidgets('consultation seule : pas de bouton de saisie', (tester) async {
    await _pump(tester, _Repo([_entry(20, work: 'Dalle')]),
        level: PermissionLevel.read);
    expect(find.text('Journal du jour'), findsNothing);
    await tester.tap(find.textContaining('Dalle'));
    await tester.pumpAndSettle();
    expect(find.text('Enregistrer'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
