import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'package:mdi_build/app/theme/app_palette.dart';
import 'package:mdi_build/app/theme/app_palette_colors.dart';
import 'package:mdi_build/core/enums/record_status.dart';
import 'package:mdi_build/core/enums/user_role.dart';
import 'package:mdi_build/core/models/app_user.dart';
import 'package:mdi_build/core/models/payment.dart';
import 'package:mdi_build/core/models/project.dart';
import 'package:mdi_build/core/models/role_permissions.dart';
import 'package:mdi_build/core/utils/formatting.dart';
import 'package:mdi_build/features/budget/domain/project_budget.dart';
import 'package:mdi_build/features/encaissements/presentation/encaissements_page.dart';
import 'package:mdi_build/features/encaissements/presentation/payments_providers.dart';
import 'package:mdi_build/features/encaissements/services/receipt_pdf_service.dart';
import 'package:mdi_build/features/projects/presentation/providers/current_profile_provider.dart';
import 'package:mdi_build/features/projects/presentation/providers/projects_providers.dart';
import 'package:mdi_build/features/projects/presentation/providers/selected_project_provider.dart';
import 'package:mdi_build/features/reports/domain/report_builder.dart';
import 'package:mdi_build/features/reports/domain/report_period.dart';
import 'package:mdi_build/features/settings/presentation/providers/role_permissions_providers.dart';

const _project = Project(
  id: 'p1',
  companyId: 'c1',
  name: 'Villa Hydra',
  clientName: 'M. Benali',
  location: 'Alger',
  description: '',
  budgetInitial: 800000,
  progress: 0.2,
  status: RecordStatus.enCours,
);

Payment _payment(
  String id,
  String number,
  DateTime date,
  double amount, {
  PaymentMethod method = PaymentMethod.especes,
  String? invoiceId,
  String? situationId,
  String? quoteId,
  String reference = '',
  String payerName = '',
  String notes = '',
}) =>
    Payment(
      id: id,
      companyId: 'c1',
      projectId: 'p1',
      number: number,
      date: date,
      amount: amount,
      method: method,
      invoiceId: invoiceId,
      situationId: situationId,
      quoteId: quoteId,
      reference: reference,
      payerName: payerName,
      notes: notes,
    );

PaymentTarget _target(
  PaymentTargetKind kind,
  String id, {
  required double total,
  double paid = 0,
  bool open = true,
  String? label,
}) =>
    PaymentTarget(
      kind: kind,
      id: id,
      projectId: 'p1',
      label: label ?? '${kind.label} $id',
      total: total,
      paid: paid,
      date: DateTime(2026, 11, 1),
      open: open,
    );

void main() {
  group('Reçus', () {
    test('numéros REC-AAAA-NNN qui se suivent dans l’année', () {
      expect(nextReceiptNumber(const [], 2026), 'REC-2026-001');
      expect(
        nextReceiptNumber(
            const ['REC-2026-001', 'REC-2026-009', 'REC-2025-120', 'X'], 2026),
        'REC-2026-010',
      );
      expect(nextReceiptNumber(const ['REC-2026-041'], 2027), 'REC-2027-001');
    });

    test('ce que règle un encaissement', () {
      final onInvoice =
          _payment('a', 'R1', DateTime(2026), 10, invoiceId: 'f1');
      final advance = _payment('b', 'R2', DateTime(2026), 10, quoteId: 'q1');
      final free = _payment('c', 'R3', DateTime(2026), 10);
      expect(onInvoice.targetKind, PaymentTargetKind.invoice);
      expect(onInvoice.settlesDocument, isTrue);
      expect(advance.targetKind, PaymentTargetKind.quote);
      expect(advance.settlesDocument, isFalse);
      expect(free.targetKind, PaymentTargetKind.none);
      expect(PaymentMethod.fromDb('cheque'), PaymentMethod.cheque);
      expect(PaymentMethod.fromDb('inconnu'), PaymentMethod.autre);
      expect(PaymentMethod.especes.referenceLabel, isNull);
      expect(PaymentMethod.cheque.referenceLabel, 'N° du chèque');
    });

    test('enregistrement : banque seulement si le mode passe par une banque',
        () {
      final cash = _payment('', 'REC-2026-001', DateTime(2026, 12, 3), 1500.256)
          .copyWith(bank: 'BNA');
      final map = cash.toMap();
      expect(map['bank'], '');
      expect(map['amount'], 1500.26);
      expect(map['payment_date'], '2026-12-03');
      expect(map.containsKey('created_by'), isTrue); // nouveau reçu
      final cheque = cash.copyWith(
          id: 'x', method: PaymentMethod.cheque, reference: ' 0012 ');
      expect(cheque.toMap()['bank'], 'BNA');
      expect(cheque.toMap()['reference'], '0012');
      expect(cheque.toMap().containsKey('created_by'), isFalse);

      final read = Payment.fromMap({
        'id': 'x',
        'company_id': 'c1',
        'project_id': 'p1',
        'situation_id': 's1',
        'number': 'REC-2026-002',
        'payment_date': '2026-12-03',
        'amount': 2500,
        'method': 'virement',
      });
      expect(read.targetKind, PaymentTargetKind.situation);
      expect(read.method, PaymentMethod.virement);
      expect(read.amount, 2500);
    });

    test('solde imprimé : réglé avant, ce paiement, reste après', () {
      final first =
          _payment('a', 'REC-1', DateTime(2026, 10, 5), 30000, invoiceId: 'f');
      final second =
          _payment('b', 'REC-2', DateTime(2026, 11, 5), 50000, invoiceId: 'f');
      final third =
          _payment('c', 'REC-3', DateTime(2026, 12, 5), 20000, invoiceId: 'f');
      // Le « déjà réglé » actuel de la facture comprend les trois.
      final balance = PaymentBalance.of(
        payment: second,
        documentTotal: 119000,
        currentPaid: 100000,
        others: [first, second, third],
      );
      expect(balance.paidBefore, 30000);
      expect(balance.paidAfter, 80000);
      expect(balance.remainingAfter, 39000);

      final last = PaymentBalance.of(
        payment: third,
        documentTotal: 100000,
        currentPaid: 100000,
        others: [first, second, third],
      );
      expect(last.remainingAfter, 0);
    });

    test('reste à encaisser : pièces ouvertes et pas soldées', () {
      final targets = PaymentTargets(
        invoices: [
          _target(PaymentTargetKind.invoice, 'f1', total: 1000, paid: 400),
          _target(PaymentTargetKind.invoice, 'f2', total: 1000, paid: 1000),
          _target(PaymentTargetKind.invoice, 'f3', total: 1000, open: false),
        ],
        situations: [
          _target(PaymentTargetKind.situation, 's1', total: 5000),
        ],
        quotes: [_target(PaymentTargetKind.quote, 'q1', total: 9000)],
      );
      expect(targets.toCollect.map((t) => t.id), ['f1', 's1']);
      expect(targets.toCollect.first.remaining, 600);
      final advance = _payment('x', 'R', DateTime(2026), 10, quoteId: 'q1');
      expect(targets.targetOf(advance)?.id, 'q1');
      expect(targets.targetOf(advance)?.purpose, startsWith('Avance sur le'));
    });

    test('droits : réservé au directeur tant qu’il ne l’ouvre pas', () {
      const defaults = RolePermissions();
      expect(defaults.levelOf(UserRole.directeur, 'encaissements'),
          PermissionLevel.edit);
      expect(defaults.levelOf(UserRole.chefProjet, 'encaissements'),
          PermissionLevel.none);
      expect(defaults.levelOf(UserRole.acheteur, 'encaissements'),
          PermissionLevel.none);
    });
  });

  test('budget : les avances sur devis comptent dans l’encaissé', () {
    final budget = ProjectBudget(
      project: _project,
      quotes: const [],
      quoteItems: const {},
      purchases: const [],
      purchaseItems: const {},
      invoices: const [],
      invoiceItems: const {},
      situations: const [],
      situationLines: const {},
      payments: [
        _payment('a', 'R1', DateTime(2026, 11), 100000, quoteId: 'q1'),
        _payment('b', 'R2', DateTime(2026, 11), 20000),
        // Déjà compté dans le « déjà réglé » de la facture.
        _payment('c', 'R3', DateTime(2026, 11), 50000, invoiceId: 'f1'),
      ],
    );
    expect(budget.advances, 120000);
    expect(budget.collected, 120000);
  });

  test('rapport : encaissements de la période, total et modes', () {
    final c = ReportContext(
      period:
          ReportPeriod.custom(DateTime(2026, 11, 1), DateTime(2026, 11, 30)),
      names: const ReportNames(projects: {'p1': 'Villa Hydra'}),
      allProjects: false,
      today: DateTime(2026, 11, 30),
    );
    final r = buildPaymentsReport(
        [
          _payment('a', 'REC-2026-001', DateTime(2026, 11, 3), 30000,
              invoiceId: 'f1', payerName: 'SARL Atlas'),
          _payment('b', 'REC-2026-002', DateTime(2026, 11, 20), 10000,
              method: PaymentMethod.cheque, reference: '0042'),
          _payment('c', 'REC-2026-003', DateTime(2026, 12, 2), 99999),
        ],
        c,
        purposes: {'a': 'Facture FAC-2026-001'});
    final table = r.tables.single;
    expect(table.rows.length, 2); // décembre exclu
    expect(table.rows.first.first, 'REC-2026-001');
    expect(table.rows.first, contains('SARL Atlas'));
    expect(table.rows.first, contains('Facture FAC-2026-001'));
    expect(table.rows.last, contains('Chèque 0042'));
    expect(table.totalRow!.last, formatAmount(40000));
    final figures = {for (final f in r.figures) f.label: f.value};
    expect(figures['Encaissé'], formatAmount(40000));
    expect(figures['Factures et situations'], formatAmount(30000));
    expect(figures['Avances et sans pièce'], formatAmount(10000));
  });

  test('le reçu PDF se génère', () async {
    pw.Font font(String name) =>
        pw.Font.ttf(File('test/support/fonts/roboto-$name.ttf')
            .readAsBytesSync()
            .buffer
            .asByteData());
    final payment = _payment(
      'a',
      'REC-2026-007',
      DateTime(2026, 12, 3),
      150000,
      method: PaymentMethod.cheque,
      reference: '0012345',
      invoiceId: 'f1',
      payerName: 'SARL Atlas',
    ).copyWith(bank: 'BNA Hydra');
    final bytes = await ReceiptPdfService().build(
      payment: payment,
      purpose: 'Règlement de la facture FAC-2026-001',
      projectName: 'Villa Hydra',
      projectLocation: 'Alger',
      balance: const PaymentBalance(
          documentTotal: 238000, paidBefore: 50000, amount: 150000),
      regular: font('regular'),
      bold: font('bold'),
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(ReceiptPdfService.fileName(payment), contains('REC-2026-007'));
  });

  group('Écran Encaissements', () {
    Future<void> pump(
      WidgetTester tester, {
      required Future<List<Payment>> Function() payments,
      List<PaymentTarget> toCollect = const [],
    }) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(420, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final palette = appPalettes[AppPaletteId.clair]!;
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentProfileProvider.overrideWith((ref) async => const AppUser(
                id: 'u1',
                companyId: 'c1',
                email: '',
                fullName: 'Med',
                role: UserRole.directeur,
              )),
          rolePermissionsProvider
              .overrideWith((ref) async => const RolePermissions()),
          projectsProvider.overrideWith((ref) async => const [_project]),
          selectedProjectProvider.overrideWith((ref) async => _project),
          scopedPaymentsProvider.overrideWith((ref) => payments()),
          scopedToCollectProvider.overrideWith((ref) async => toCollect),
          projectPaymentTargetsProvider.overrideWith(
            (ref, projectId) async => PaymentTargets(invoices: [
              _target(PaymentTargetKind.invoice, 'f1',
                  total: 119000, paid: 80000, label: 'facture FAC-2026-001'),
            ]),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(extensions: [resolvePaletteColors(palette)]),
          home: EncaissementsPage(today: DateTime(2026, 12, 21)),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('totaux, reste à encaisser et reçus par mois', (tester) async {
      await pump(
        tester,
        payments: () async => [
          _payment('b', 'REC-2026-002', DateTime(2026, 12, 3), 50000,
              invoiceId: 'f1', payerName: 'SARL Atlas'),
          _payment('a', 'REC-2026-001', DateTime(2026, 11, 5), 30000,
              invoiceId: 'f1'),
        ],
        toCollect: [
          _target(PaymentTargetKind.invoice, 'f1',
              total: 119000, paid: 80000, label: 'facture FAC-2026-001'),
        ],
      );

      expect(find.text(formatAmount(80000)), findsWidgets); // encaissé
      expect(find.text(formatAmount(39000)), findsWidgets); // reste
      expect(find.text('À encaisser'), findsOneWidget);
      expect(find.text('Décembre 2026'), findsOneWidget);
      expect(find.text('Novembre 2026'), findsOneWidget);
      expect(find.text('REC-2026-002'), findsOneWidget);
      expect(find.textContaining('Facture FAC-2026-001'), findsWidgets);
      expect(find.text('Encaisser'), findsWidgets); // bouton du directeur

      // Recherche par client.
      await tester.enterText(find.byType(TextField), 'atlas');
      await tester.pumpAndSettle();
      expect(find.text('REC-2026-002'), findsOneWidget);
      expect(find.text('REC-2026-001'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('table absente : message, pas de bouton Encaisser',
        (tester) async {
      await pump(
        tester,
        payments: () async => throw const PostgrestException(
          message: "Could not find the table 'public.payments'",
          code: 'PGRST205',
        ),
      );
      expect(find.textContaining('2026_encaissements.sql'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
