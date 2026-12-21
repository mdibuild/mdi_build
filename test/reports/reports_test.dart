import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mdi_build/app/theme/app_palette.dart';
import 'package:mdi_build/app/theme/app_palette_colors.dart';
import 'package:mdi_build/core/enums/record_status.dart';
import 'package:mdi_build/core/enums/user_role.dart';
import 'package:mdi_build/core/models/app_user.dart';
import 'package:mdi_build/core/models/payroll.dart';
import 'package:mdi_build/core/models/project.dart';
import 'package:mdi_build/core/models/project_task.dart';
import 'package:mdi_build/core/models/purchase.dart';
import 'package:mdi_build/core/models/purchase_item.dart';
import 'package:mdi_build/core/models/role_permissions.dart';
import 'package:mdi_build/core/utils/formatting.dart';
import 'package:mdi_build/features/projects/presentation/providers/current_profile_provider.dart';
import 'package:mdi_build/features/projects/presentation/providers/project_scope_provider.dart';
import 'package:mdi_build/features/projects/presentation/providers/projects_providers.dart';
import 'package:mdi_build/features/reports/domain/report_builder.dart';
import 'package:mdi_build/features/reports/domain/report_period.dart';
import 'package:mdi_build/features/reports/presentation/report_providers.dart';
import 'package:mdi_build/features/reports/presentation/reports_page.dart';
import 'package:mdi_build/features/reports/services/report_pdf.dart';
import 'package:mdi_build/features/settings/presentation/providers/clients_providers.dart';
import 'package:mdi_build/features/settings/presentation/providers/role_permissions_providers.dart';
import 'package:mdi_build/features/settings/presentation/providers/settings_providers.dart';
import 'package:mdi_build/features/settings/presentation/providers/suppliers_providers.dart';

import '../support/fake_report_data.dart';

final _today = DateTime(2026, 11, 18); // mercredi

const _villa = Project(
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

ProjectTask _task(String id, String title,
        {String? start,
        String? end,
        String status = 'a_faire',
        double progress = 0,
        String project = 'p1'}) =>
    ProjectTask.fromMap({
      'id': id,
      'company_id': 'c1',
      'project_id': project,
      'title': title,
      'status': status,
      'progress': progress,
      'planned_start_date': start,
      'planned_end_date': end,
      'created_at': '2026-10-01T08:00:00Z',
      'updated_at': '2026-10-01T08:00:00Z',
    });

Purchase _purchase(String id, String day, {String status = 'commande'}) =>
    Purchase.fromMap({
      'id': id,
      'company_id': 'c1',
      'project_id': 'p1',
      'title': 'Ciment $id',
      'lot': '',
      'notes': '',
      'status': status,
      'created_at': '${day}T09:00:00',
      'updated_at': '${day}T09:00:00',
    });

PurchaseItem _item(String purchaseId, double qty, double price) =>
    PurchaseItem.fromMap({
      'id': '$purchaseId-$qty',
      'purchase_id': purchaseId,
      'article': 'Sac',
      'description': '',
      'quantity': qty,
      'unit': 'u',
      'unit_price': price,
      'notes': '',
      'sort_order': 0,
      'created_at': '2026-11-01T08:00:00Z',
      'updated_at': '2026-11-01T08:00:00Z',
    });

ReportContext _ctx(ReportPeriod period, {bool all = false}) => ReportContext(
      period: period,
      names: const ReportNames(projects: {'p1': 'Villa Hydra'}),
      allProjects: all,
      today: _today,
    );

void main() {
  group('Périodes', () {
    test('blocs du calendrier contenant le jour', () {
      final week = ReportPeriod.of(ReportPreset.week, day: _today);
      expect(week.start, DateTime(2026, 11, 16)); // lundi
      expect(week.end, DateTime(2026, 11, 22));
      final bim = ReportPeriod.of(ReportPreset.bimester, day: _today);
      expect(
          [bim.start, bim.end], [DateTime(2026, 11), DateTime(2026, 12, 31)]);
      final quarter = ReportPeriod.of(ReportPreset.quarter, day: _today);
      expect(quarter.start, DateTime(2026, 10));
      final semester = ReportPeriod.of(ReportPreset.semester, day: _today);
      expect([semester.start, semester.end],
          [DateTime(2026, 7), DateTime(2026, 12, 31)]);
      expect(ReportPeriod.of(ReportPreset.all).isUnbounded, isTrue);
      expect(ReportPeriod.of(ReportPreset.month, day: _today).label,
          'Novembre 2026');
    });

    test('flèches : bloc précédent et suivant', () {
      final month =
          ReportPeriod.of(ReportPreset.month, day: DateTime(2026, 1, 5));
      expect(month.shift(-1).start, DateTime(2025, 12));
      expect(month.shift(-1).end, DateTime(2025, 12, 31));
      final quarter = ReportPeriod.of(ReportPreset.quarter, day: _today);
      expect(quarter.shift(1).start, DateTime(2027, 1));
      final week = ReportPeriod.of(ReportPreset.week, day: _today);
      expect(week.shift(-1).start, DateTime(2026, 11, 9));
    });

    test('dates choisies : remises dans l’ordre, bornes incluses', () {
      final p =
          ReportPeriod.custom(DateTime(2026, 11, 30), DateTime(2026, 11, 1));
      expect(p.start, DateTime(2026, 11, 1));
      expect(p.contains(DateTime(2026, 11, 30, 23, 59)), isTrue);
      expect(p.contains(DateTime(2026, 12, 1)), isFalse);
      expect(p.overlaps(DateTime(2026, 10, 20), DateTime(2026, 11, 2)), isTrue);
      expect(p.label, 'Du 01/11/2026 au 30/11/2026');
    });
  });

  group('Rubriques', () {
    final november = ReportPeriod.of(ReportPreset.month, day: _today);

    test('tâches : période, retards et avancement', () {
      final r = buildTasksReport([
        _task('t1', 'Fondations',
            start: '2026-10-20',
            end: '2026-11-10',
            progress: 60,
            status: 'en_cours'),
        _task('t2', 'Dalle',
            start: '2026-11-12',
            end: '2026-11-30',
            status: 'terminee',
            progress: 100),
        _task('t3', 'Toiture', start: '2027-01-05', end: '2027-01-20'),
      ], _ctx(november));
      final rows = r.tables.single.rows;
      expect(rows.map((row) => row.first), ['Fondations', 'Dalle']);
      expect(rows.first.last, 'En retard');
      final figures = {for (final f in r.figures) f.label: f.value};
      expect(figures['Tâches'], '2');
      expect(figures['En retard'], '1');
      expect(figures['Avancement moyen'], '80 %');
    });

    test('Gantt : un par projet, tâches datées seulement', () {
      final r = buildGanttReport([
        _task('t1', 'Fondations', start: '2026-11-02', end: '2026-11-10'),
        _task('t2', 'Sans date'),
      ], _ctx(ReportPeriod.of(ReportPreset.all), all: true));
      expect(r.gantts.single.projectName, 'Villa Hydra');
      expect(r.gantts.single.rows.single.title, 'Fondations');
      expect(r.notes.single, contains('sans date'));
    });

    test('achats : période, montants, ligne de total', () {
      final r = buildPurchasesReport(
        [
          _purchase('a1', '2026-11-03'),
          _purchase('a2', '2026-11-20', status: 'brouillon'),
          _purchase('a3', '2026-10-31'),
        ],
        {
          'a1': [_item('a1', 10, 1200)],
          'a3': [_item('a3', 1, 99999)],
        },
        _ctx(november),
      );
      final main = r.tables.first;
      expect(main.rows.length, 2);
      expect(main.rows[1].last, 'Non chiffré');
      expect(main.totalRow!.last, formatAmount(12000));
      final figures = {for (final f in r.figures) f.label: f};
      expect(figures['Besoins à valider']!.alert, isTrue);
      expect(r.notes.single, contains('sans article chiffré'));
    });

    test('paye : partie fixe au prorata de la période', () {
      const worker = PayWorker(
          id: 'w1',
          companyId: 'c1',
          fullName: 'Ali',
          dailyRate: 3000,
          fixedSalary: 30000);
      final r = buildPayrollReport(
        const [worker],
        PayMonthData(attendance: [
          PayAttendance(workerId: 'w1', day: DateTime(2026, 11, 2), value: 1),
          PayAttendance(workerId: 'w1', day: DateTime(2026, 11, 20), value: 1),
        ]),
        _ctx(
            ReportPeriod.custom(DateTime(2026, 11, 1), DateTime(2026, 11, 15))),
      );
      final row = r.tables.single.rows.single;
      expect(row[2], '1'); // un seul jour dans la période
      expect(row[5], formatAmount(15000)); // 15 jours sur 30
      expect(row.last, formatAmount(18000));
    });
  });

  test('le rapport imprimé se génère (tableaux et Gantt)', () async {
    final root = Platform.environment['FLUTTER_ROOT'] ??
        File(Platform.resolvedExecutable).parent.parent.parent.parent.path;
    pw.Font font(String name) => pw.Font.ttf(
        File('$root/bin/cache/artifacts/material_fonts/roboto-$name.ttf')
            .readAsBytesSync()
            .buffer
            .asByteData());
    final period = ReportPeriod.of(ReportPreset.month, day: _today);
    final tasks = [
      for (var i = 0; i < 60; i++)
        _task('t$i', 'Tâche $i',
            start: '2026-11-${(i % 28 + 1).toString().padLeft(2, '0')}',
            end: '2026-11-28'),
    ];
    final bytes = await ReportPdf.build(
      sections: [
        buildTasksReport(tasks, _ctx(period)),
        buildGanttReport(tasks, _ctx(period)),
      ],
      period: period,
      projectLabel: 'Villa Hydra',
      author: 'Med',
      now: _today,
      regular: font('regular'),
      bold: font('bold'),
    );
    expect(bytes.length, greaterThan(10000));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  testWidgets('écran : période, projet, rubriques et aperçu', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final now = DateTime.now();
    String day(int d) =>
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
    final data = FakeReportData(
      taskList: [_task('t1', 'Coffrage poteaux', start: day(1), end: day(2))],
      purchaseList: [_purchase('a1', day(1))],
      purchaseLines: {
        'a1': [_item('a1', 2, 500)],
      },
    );
    final palette = appPalettes[AppPaletteId.clair]!;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        reportDataRepositoryProvider.overrideWithValue(data),
        projectScopeAllProvider.overrideWith(() => ProjectScopeAll()),
        currentProfileProvider.overrideWith((ref) async => const AppUser(
              id: 'u1',
              companyId: 'c1',
              email: '',
              fullName: 'Med',
              role: UserRole.directeur,
            )),
        rolePermissionsProvider
            .overrideWith((ref) async => RolePermissions.fromRows(const [])),
        projectsProvider.overrideWith((ref) async => const [_villa]),
        companyUsersProvider('c1').overrideWith((ref) async => const []),
        activeSuppliersProvider.overrideWith((ref) async => const []),
        archivedSuppliersProvider.overrideWith((ref) async => const []),
        activeClientsProvider.overrideWith((ref) async => const []),
        archivedClientsProvider.overrideWith((ref) async => const []),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: [resolvePaletteColors(palette)]),
        home: const ReportsPage(),
      ),
    ));
    await tester.pumpAndSettle();

    // Raccourcis de période.
    for (final label in [
      'Semaine',
      'Mois',
      'Bimestre',
      'Trimestre',
      'Semestre',
      'Année',
      'Depuis le début',
    ]) {
      expect(find.widgetWithText(ChoiceChip, label), findsOneWidget,
          reason: label);
    }
    // Par défaut : mois en cours, tâches et achats cochés.
    expect(find.text('Coffrage poteaux'), findsOneWidget);
    expect(find.text(formatAmount(1000)), findsWidgets);
    expect(data.requestedProjects.last, isNull); // tous les projets

    // Décocher les achats : leur aperçu disparaît.
    await tester.tap(find.widgetWithText(FilterChip, 'Achats'));
    await tester.pumpAndSettle();
    expect(find.text('Ciment a1'), findsNothing);

    // Période suivante : la tâche n'y est plus.
    await tester.tap(find.byTooltip('Période suivante'));
    await tester.pumpAndSettle();
    expect(find.text('Coffrage poteaux'), findsNothing);
    expect(find.text('Aucune tâche prévue sur la période.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
