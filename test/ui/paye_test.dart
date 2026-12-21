import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mdi_build/app/theme/app_palette.dart';
import 'package:mdi_build/app/theme/app_palette_colors.dart';
import 'package:mdi_build/core/enums/user_role.dart';
import 'package:mdi_build/core/models/app_user.dart';
import 'package:mdi_build/core/models/payroll.dart';
import 'package:mdi_build/features/paye/data/payroll_repository.dart';
import 'package:mdi_build/features/paye/presentation/paye_page.dart';
import 'package:mdi_build/features/projects/presentation/providers/current_profile_provider.dart';
import 'package:mdi_build/features/projects/presentation/providers/projects_providers.dart';
import 'package:mdi_build/features/projects/presentation/providers/selected_project_provider.dart';
import 'package:mdi_build/core/utils/formatting.dart';
import 'package:mdi_build/features/settings/presentation/providers/role_permissions_providers.dart';
import 'package:mdi_build/core/models/role_permissions.dart';

const _ali = PayWorker(
    id: 'w1', companyId: 'c1', fullName: 'Ali Maçon', dailyRate: 3000);
const _said = PayWorker(
    id: 'w2',
    companyId: 'c1',
    fullName: 'Saïd Chef',
    dailyRate: 2000,
    fixedSalary: 20000);
const _parti = PayWorker(
    id: 'w3',
    companyId: 'c1',
    fullName: 'Parti',
    dailyRate: 1000,
    isActive: false);

/// Faux dépôt en mémoire : le pointage coché est relu tel quel.
class _Repo implements PayrollRepository {
  final attendance = <String, double>{}; // personne|jour → valeur

  @override
  Future<List<PayWorker>> fetchWorkers(String companyId) async => [_ali, _said];

  @override
  Future<PayMonthData> fetchMonth(String companyId, DateTime month) async =>
      PayMonthData(attendance: [
        for (final e in attendance.entries)
          PayAttendance(
            workerId: e.key.split('|').first,
            day: DateTime.parse(e.key.split('|').last),
            value: e.value,
          ),
      ]);

  @override
  Future<List<PayHoliday>> fetchHolidays(String companyId, int year) async =>
      const [];

  @override
  Future<void> setAttendance({
    required String companyId,
    required List<String> workerIds,
    required DateTime day,
    required double value,
  }) async {
    for (final id in workerIds) {
      final key = '$id|${payDayKey(day)}';
      value <= 0 ? attendance.remove(key) : attendance[key] = value;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Calcul de la paye', () {
    final data = PayMonthData(
      attendance: [
        PayAttendance(workerId: 'w1', day: DateTime(2026, 11, 2), value: 1),
        PayAttendance(workerId: 'w1', day: DateTime(2026, 11, 3), value: 0.5),
        // Ali a travaillé le jour férié : pas de double paiement.
        PayAttendance(workerId: 'w1', day: DateTime(2026, 11, 1), value: 1),
        PayAttendance(workerId: 'w2', day: DateTime(2026, 11, 2), value: 1),
      ],
      holidays: [
        PayHoliday(id: 'h1', day: DateTime(2026, 11, 1), label: 'Révolution'),
        PayHoliday(
            id: 'h2',
            day: DateTime(2026, 11, 20),
            label: 'Pont',
            isPaid: false),
      ],
      advances: [
        PayAdvance(
            id: 'a1',
            workerId: 'w1',
            day: DateTime(2026, 11, 10),
            amount: 2000),
        PayAdvance(
            id: 'a2',
            workerId: 'w2',
            day: DateTime(2026, 11, 12),
            amount: 5000,
            kind: 'avance'),
      ],
    );

    test('jours × prix + fixe + fériés payés − acomptes et avances', () {
      final lines = computePayroll(const [_ali, _said, _parti], data);
      expect(lines.map((l) => l.worker.id), ['w1', 'w2']); // inactif sans rien
      final ali = lines[0];
      expect(ali.daysWorked, 2.5);
      expect(ali.paidHolidays, 0);
      expect(ali.gross, 7500);
      expect(ali.net, 5500);
      final said = lines[1];
      expect(said.paidHolidays, 1); // férié payé non travaillé
      expect(said.dailyPart, 4000);
      expect(said.gross, 24000);
      expect(said.avances, 5000);
      expect(said.net, 19000);
    });

    test('sans pointage : pas de férié payé, la partie fixe reste due', () {
      final lines = computePayroll(const [_said], const PayMonthData());
      expect(lines.single.paidHolidays, 0);
      expect(lines.single.net, 20000);
    });

    test('fêtes nationales à date fixe', () {
      expect(algerianFixedHolidays(2027).map((h) => payDayKey(h.day)),
          contains('2027-07-05'));
    });
  });

  testWidgets('cocher le pointage génère la paye du mois', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repo = _Repo();
    final palette = appPalettes[AppPaletteId.clair]!;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        payrollRepositoryProvider.overrideWithValue(repo),
        currentProfileProvider.overrideWith((ref) async => const AppUser(
              id: 'u1',
              companyId: 'c1',
              email: '',
              fullName: 'Med',
              role: UserRole.directeur,
            )),
        rolePermissionsProvider
            .overrideWith((ref) async => const RolePermissions()),
        projectsProvider.overrideWith((ref) async => const []),
        selectedProjectProvider.overrideWith((ref) async => null),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: [resolvePaletteColors(palette)]),
        home: const PayePage(),
      ),
    ));
    await tester.pumpAndSettle();

    // Ali : journée entière. Saïd : demi-journée.
    await tester.tap(find.text('Ali Maçon'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('½').last);
    await tester.pumpAndSettle();
    expect(repo.attendance.values, unorderedEquals([1.0, 0.5]));
    expect(find.textContaining('2 présent(s) sur 2'), findsOneWidget);

    await tester.tap(find.text('Paye du mois'));
    await tester.pumpAndSettle();
    // Ali 3 000 ; Saïd 0,5 × 2 000 + 20 000 fixe.
    expect(find.text(formatAmount(3000)), findsWidgets);
    expect(find.text(formatAmount(21000)), findsOneWidget);
    expect(find.text(formatAmount(24000)), findsWidgets); // net total
    expect(tester.takeException(), isNull);
  });
}
