import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mdi_build/app/theme/app_palette.dart';
import 'package:mdi_build/app/theme/app_palette_colors.dart';
import 'package:mdi_build/core/enums/record_status.dart';
import 'package:mdi_build/core/models/project.dart';
import 'package:mdi_build/core/models/project_invoice.dart';
import 'package:mdi_build/core/models/project_quote.dart';
import 'package:mdi_build/core/enums/user_role.dart';
import 'package:mdi_build/core/models/purchase.dart';
import 'package:mdi_build/core/models/role_permissions.dart';
import 'package:mdi_build/core/models/purchase_item.dart';
import 'package:mdi_build/core/models/quote_line_item.dart';
import 'package:mdi_build/core/models/work_situation.dart';
import 'package:mdi_build/core/providers/missing_table.dart';
import 'package:mdi_build/core/utils/formatting.dart';
import 'package:mdi_build/features/budget/domain/project_budget.dart';
import 'package:mdi_build/features/budget/presentation/budget_page.dart';
import 'package:mdi_build/features/projects/presentation/providers/project_scope_provider.dart';
import 'package:mdi_build/features/projects/presentation/providers/projects_providers.dart';
import 'package:mdi_build/features/projects/presentation/providers/selected_project_provider.dart';
import 'package:mdi_build/features/reports/data/report_data_repository.dart';
import 'package:mdi_build/features/reports/presentation/report_providers.dart';
import 'package:mdi_build/features/situations/data/situations_repository.dart';
import 'package:mdi_build/features/situations/presentation/situations_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// Base sans la table des situations (script SQL pas encore appliqué).
class _SituationsTableMissing extends SituationsRepository {
  int calls = 0;

  @override
  Future<List<WorkSituation>> fetchByProject(String projectId) async {
    calls++;
    throw const PostgrestException(
      message: "Could not find the table 'public.work_situations' in the "
          'schema cache',
      code: 'PGRST205',
    );
  }
}

const _project = Project(
  id: 'p1',
  companyId: 'c1',
  name: 'Villa Hydra',
  clientName: '',
  location: '',
  description: '',
  budgetInitial: 800000,
  progress: 0.2,
  status: RecordStatus.enCours,
);

const _stamp = '2026-10-01T00:00:00Z';

ProjectQuote _quote(String id, String status) => ProjectQuote.fromMap({
      'id': id,
      'company_id': 'c1',
      'project_id': 'p1',
      'title': 'Devis $id',
      'status': status,
      'created_at': _stamp,
      'updated_at': _stamp,
    });

QuoteLineItem _qItem(String quoteId, double amount) => QuoteLineItem(
      id: 'l$quoteId',
      quoteId: quoteId,
      label: 'Lot',
      quantity: 1,
      unit: 'ft',
      unitPrice: amount,
      sortOrder: 0,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

Purchase _purchase(String id, String status) => Purchase.fromMap({
      'id': id,
      'company_id': 'c1',
      'project_id': 'p1',
      'title': 'Achat $id',
      'status': status,
      'created_at': _stamp,
      'updated_at': _stamp,
    });

PurchaseItem _pItem(String purchaseId, double amount) => PurchaseItem.fromMap({
      'id': 'i$purchaseId',
      'purchase_id': purchaseId,
      'quantity': 1,
      'unit_price': amount,
      'created_at': _stamp,
      'updated_at': _stamp,
    });

ProjectBudget _budget() {
  final invoice = ProjectInvoice.fromMap({
    'id': 'f1',
    'company_id': 'c1',
    'project_id': 'p1',
    'status': 'partielle',
    'tax_rate': 19,
    'amount_paid': 50000,
    'issue_date': '2026-10-10',
    'created_at': _stamp,
    'updated_at': _stamp,
  });
  return ProjectBudget(
    project: _project,
    quotes: [
      _quote('q1', 'signe'),
      _quote('q2', 'envoye'),
      _quote('q3', 'annule')
    ],
    quoteItems: {
      'q1': [_qItem('q1', 1000000)],
      'q2': [_qItem('q2', 200000)],
      'q3': [_qItem('q3', 999999)],
    },
    purchases: [
      _purchase('a1', 'livre'),
      _purchase('a2', 'commande'),
      _purchase('a3', 'brouillon'),
      _purchase('a4', 'annule'),
    ],
    purchaseItems: {
      'a1': [_pItem('a1', 500000)],
      'a2': [_pItem('a2', 200000)],
      'a3': [_pItem('a3', 150000)],
      'a4': [_pItem('a4', 999999)],
    },
    invoices: [invoice],
    invoiceItems: {
      'f1': [
        const InvoiceLineItem(
            label: 'Acompte', quantity: 1, unit: 'ft', unitPrice: 100000),
      ],
    },
    situations: const [],
    situationLines: const {},
  );
}

void main() {
  test('budget fermé par défaut aux autres rôles que le directeur', () {
    const none = RolePermissions();
    expect(none.levelOf(UserRole.directeur, 'budget'), PermissionLevel.edit);
    expect(none.levelOf(UserRole.chefProjet, 'budget'), PermissionLevel.none);
    expect(none.levelOf(UserRole.acheteur, 'budget'), PermissionLevel.none);
    expect(none.levelOf(UserRole.acheteur, 'achats'), PermissionLevel.edit);
    final opened = RolePermissions.fromRows([
      {'role': 'chef_projet', 'module': 'budget', 'level': 'read'},
    ]);
    expect(opened.levelOf(UserRole.chefProjet, 'budget'), PermissionLevel.read);
  });

  test('marge, achats, facturation et alertes', () {
    final b = _budget();
    expect(b.marketHt, 1000000); // seul le devis signé
    expect(b.unsignedHt, 200000); // l'annulé est ignoré
    expect(b.committed, 700000); // livré + commandé
    expect(b.pending, 150000); // besoin émis
    expect(b.margin, 300000);
    expect(b.marginPercent, 30);
    expect(b.projectedMargin, 150000);
    expect(b.billed, closeTo(119000, 0.001));
    expect(b.collected, 50000);
    expect(b.toCollect, closeTo(69000, 0.001));
    expect(b.budgetUsedPercent, closeTo(87.5, 0.001)); // 700 000 / 800 000
    expect(b.overBudget, isTrue); // 850 000 > 800 000
    expect(b.lowMargin, isFalse);
    expect(b.progressPercent, closeTo(20, 0.001)); // fiche projet
    expect(b.spendingAhead, isTrue);
  });

  test('l’avancement vient des situations quand il y en a', () {
    final s = WorkSituation(
      id: 's1',
      companyId: 'c1',
      projectId: 'p1',
      quoteId: 'q1',
      number: 1,
      date: DateTime(2026, 10, 31),
      status: 'validee',
      retentionPercent: 0,
    );
    final b = ProjectBudget(
      project: _project,
      quotes: const [],
      quoteItems: const {},
      purchases: const [],
      purchaseItems: const {},
      invoices: const [],
      invoiceItems: const {},
      situations: [s],
      situationLines: {
        's1': [
          const SituationLine(
              label: 'Gros œuvre',
              unit: 'ft',
              quantity: 1,
              unitPrice: 100000,
              progressPercent: 60),
        ],
      },
    );
    expect(b.progressFromSituations, isTrue);
    expect(b.progressPercent, closeTo(60, 0.001));
    expect(b.billed, closeTo(60000 * 1.19, 0.001));
  });

  test('table des situations absente : le budget se calcule sans attendre',
      () async {
    final situations = _SituationsTableMissing();
    final container = ProviderContainer(overrides: [
      scopedProjectsProvider.overrideWith((ref) async => const [_project]),
      reportQuotesProvider
          .overrideWith((ref, p) async => const WithLines([], {})),
      reportPurchasesProvider
          .overrideWith((ref, p) async => const WithLines([], {})),
      reportInvoicesProvider
          .overrideWith((ref, p) async => const WithLines([], {})),
      situationsRepositoryProvider.overrideWithValue(situations),
    ]);
    addTearDown(container.dispose);

    // Avant la correction, l'appli réessayait la lecture pendant ~40 s.
    final budgets = await container
        .read(projectBudgetsProvider.future)
        .timeout(const Duration(seconds: 3));
    expect(budgets.single.project.id, 'p1');
    expect(budgets.single.progressFromSituations, isFalse);
    expect(budgets.single.progressPercent, closeTo(20, 0.001));
    expect(situations.calls, 1); // aucun nouvel essai
    expect(
      isMissingTableError(
          const PostgrestException(message: 'x', code: 'PGRST205')),
      isTrue,
    );
    expect(
      isMissingTableError(
          const PostgrestException(message: 'x', code: '42501')),
      isFalse,
    );
  });

  test('sans devis signé, pas de marge négative dans les totaux', () {
    final withMarket = _budget();
    final withoutMarket = ProjectBudget(
      project: _project,
      quotes: [_quote('q9', 'envoye')],
      quoteItems: {
        'q9': [_qItem('q9', 50000)],
      },
      purchases: [_purchase('a9', 'livre')],
      purchaseItems: {
        'a9': [_pItem('a9', 400000)],
      },
      invoices: const [],
      invoiceItems: const {},
      situations: const [],
      situationLines: const {},
    );
    expect(withoutMarket.hasMarket, isFalse);
    final totals = BudgetTotals([withMarket, withoutMarket]);
    expect(totals.committed, 1100000); // tous les achats
    expect(totals.margin, 300000); // seuls les chantiers avec marché
    expect(totals.marginPercent, 30);
    expect(BudgetTotals([withoutMarket]).hasMarket, isFalse);
  });

  testWidgets('l’écran montre la marge et les alertes', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final palette = appPalettes[AppPaletteId.clair]!;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        projectBudgetsProvider.overrideWith((ref) async => [_budget()]),
        projectsProvider.overrideWith((ref) async => const [_project]),
        selectedProjectProvider.overrideWith((ref) async => _project),
        projectScopeAllProvider
            .overrideWith(() => ProjectScopeAll(initial: false)),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: [resolvePaletteColors(palette)]),
        home: const BudgetPage(),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Villa Hydra'), findsWidgets);
    expect(find.text(formatAmount(300000)), findsWidgets);
    expect(find.text('Achats (engagés + en cours) au-dessus du budget'),
        findsOneWidget);
    expect(find.text('Dépenses en avance sur les travaux'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
