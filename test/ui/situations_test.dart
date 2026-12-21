import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mdi_build/app/theme/app_palette.dart';
import 'package:mdi_build/app/theme/app_palette_colors.dart';
import 'package:mdi_build/core/models/project_quote.dart';
import 'package:mdi_build/core/models/quote_line_item.dart';
import 'package:mdi_build/core/models/work_situation.dart';
import 'package:mdi_build/core/utils/formatting.dart';
import 'package:mdi_build/features/devis/presentation/providers/devis_providers.dart';
import 'package:mdi_build/features/projects/presentation/providers/projects_providers.dart';
import 'package:mdi_build/features/encaissements/presentation/payments_providers.dart';
import 'package:mdi_build/features/situations/data/situations_repository.dart';
import 'package:mdi_build/features/situations/presentation/situation_page.dart';
import 'package:mdi_build/features/situations/presentation/situations_providers.dart';
import 'package:mdi_build/features/situations/presentation/situations_tab.dart';

final _created = DateTime(2026, 9, 1);

QuoteLineItem _item(String label, double qty, double pu,
        {double discount = 0, int order = 0}) =>
    QuoteLineItem(
      id: label,
      quoteId: 'q1',
      label: label,
      quantity: qty,
      unit: 'm²',
      unitPrice: pu,
      sortOrder: order,
      createdAt: _created,
      updatedAt: _created,
      discountPercent: discount,
    );

final _quote = ProjectQuote(
  id: 'q1',
  companyId: 'c1',
  projectId: 'p1',
  title: 'Gros œuvre villa',
  mode: 'corps_etat',
  status: 'signe',
  unitPriceWalls: 0,
  unitPriceCeiling: 0,
  signatureBase64: null,
  sentAt: null,
  signedAt: null,
  createdBy: null,
  updatedBy: null,
  createdAt: _created,
  updatedAt: _created,
);

/// Marché : 100 m² × 1 000 = 100 000 ; 1 × 50 000 remisé 10 % = 45 000.
final _items = [
  _item('Maçonnerie', 100, 1000, order: 0),
  _item('Installation de chantier', 1, 50000, discount: 10, order: 1),
];

class _Repo implements SituationsRepository {
  final saved = <(WorkSituation, List<SituationLine>)>[];

  @override
  Future<WorkSituation> save(
      WorkSituation situation, List<SituationLine> lines) async {
    final stored = situation.isSaved ? situation : situation.copyWith(id: 's1');
    saved.add((stored, lines));
    return stored;
  }

  @override
  Future<List<WorkSituation>> fetchByProject(String projectId) async => [];

  @override
  Future<Map<String, List<SituationLine>>> fetchLines(List<String> ids) async =>
      {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(Widget home, List overrides) {
  final palette = appPalettes[AppPaletteId.clair]!;
  return ProviderScope(
    overrides: [...overrides],
    child: MaterialApp(
      theme: ThemeData(extensions: [resolvePaletteColors(palette)]),
      home: home,
    ),
  );
}

void main() {
  group('Calcul des situations', () {
    test('première puis deuxième situation', () {
      final first = draftNextSituation(
        quote: _quote,
        quoteItems: _items,
        last: null,
        lastLines: const [],
        today: DateTime(2026, 10, 31),
      );
      expect(first.situation.number, 1);
      expect(first.situation.retentionPercent, 5);
      final lines1 = [
        first.lines[0].withProgress(40),
        first.lines[1].withProgress(100),
      ];
      final s1 = first.situation
          .copyWith(id: 's1', status: 'validee', advanceDeduction: 10000);
      final t1 = SituationTotals(lines1, s1);
      expect(t1.marketHt, closeTo(145000, 0.001));
      expect(t1.periodHt, closeTo(85000, 0.001));
      expect(t1.tax, closeTo(16150, 0.001));
      expect(t1.periodTtc, closeTo(101150, 0.001));
      expect(t1.retention, closeTo(5057.5, 0.001));
      expect(t1.net, closeTo(86092.5, 0.001));
      expect(t1.progressPercent, closeTo(85000 / 145000 * 100, 0.001));

      final second = draftNextSituation(
        quote: _quote,
        quoteItems: _items,
        last: s1,
        lastLines: lines1,
        today: DateTime(2026, 11, 30),
      );
      expect(second.situation.number, 2);
      expect(second.situation.advanceDeduction, 0);
      expect(second.lines[0].previousPercent, 40);
      // L'avancement ne peut pas reculer.
      expect(second.lines[0].withProgress(20).progressPercent, 40);
      final lines2 = [second.lines[0].withProgress(70), second.lines[1]];
      final t2 = SituationTotals(lines2, second.situation);
      expect(t2.previousHt, closeTo(85000, 0.001));
      expect(t2.periodHt, closeTo(30000, 0.001));
      expect(t2.net, closeTo(30000 * 1.19 * 0.95, 0.001));
    });

    test('remise globale du devis et statut d’encaissement', () {
      final draft = draftNextSituation(
        quote: _quote.copyWith(discountPercent: 10),
        quoteItems: _items,
        last: null,
        lastLines: const [],
        today: DateTime(2026, 10, 31),
      );
      final t = SituationTotals(
          [for (final l in draft.lines) l.withProgress(100)], draft.situation);
      expect(t.marketHt, closeTo(130500, 0.001));
      expect(t.periodHt, closeTo(130500, 0.001));

      expect(WorkSituation.statusFor('validee', 1000, 0), 'validee');
      expect(WorkSituation.statusFor('validee', 1000, 400), 'partielle');
      expect(WorkSituation.statusFor('partielle', 1000, 1000), 'payee');
      expect(WorkSituation.statusFor('brouillon', 1000, 1000), 'brouillon');
      expect(formatPercent(12.5), '12,5 %');
      expect(formatPercent(40), '40 %');
    });

    test('lecture et écriture', () {
      final s = WorkSituation.fromMap({
        'id': 's1',
        'company_id': 'c1',
        'project_id': 'p1',
        'quote_id': 'q1',
        'number': 2,
        'situation_date': '2026-11-30',
        'status': 'validee',
        'tax_rate': 19,
        'retention_percent': 5,
        'advance_deduction': 1500,
      });
      expect(s.date, DateTime(2026, 11, 30));
      expect(s.toMap()['situation_date'], '2026-11-30');
      expect(s.toMap().containsKey('created_by'), isFalse);
      final line = SituationLine.fromMap({
        'label': 'Maçonnerie',
        'quantity': 100,
        'unit_price': 1000,
        'previous_percent': 40,
        'progress_percent': 70,
      });
      expect(line.period, closeTo(30000, 0.001));
      expect(line.toInsertMap('c1', 's1', 3)['sort_order'], 3);
    });
  });

  for (final paymentsActive in [false, true]) {
    testWidgets(
        'saisir l’avancement puis valider la situation '
        '(encaissements ${paymentsActive ? 'activés' : 'pas encore activés'})',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(430, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = _Repo();
      final draft = draftNextSituation(
        quote: _quote,
        quoteItems: _items,
        last: null,
        lastLines: const [],
        today: DateTime(2026, 10, 31),
      );
      await tester.pumpWidget(_app(
        SituationPage(
          situation: draft.situation,
          lines: draft.lines,
          marketTitle: _quote.title,
          isLast: true,
        ),
        [
          situationsRepositoryProvider.overrideWithValue(repo),
          paymentsModuleActiveProvider
              .overrideWith((ref) async => paymentsActive),
          documentPaymentsProvider.overrideWith((ref, key) async => const []),
        ],
      ));
      await tester.pumpAndSettle();

      expect(find.text('Situation n°1'), findsOneWidget);
      expect(find.text(formatAmount(0)), findsWidgets);

      // Installation de chantier terminée : 45 000 HT.
      await tester.tap(find.byTooltip('Ligne terminée (100 %)').last);
      await tester.pumpAndSettle();
      expect(find.text(formatAmount(45000 * 1.19 * 0.95)), findsWidgets);

      await tester.tap(find.text('Valider'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Valider').last);
      await tester.pumpAndSettle();

      final (situation, lines) = repo.saved.single;
      expect(situation.status, 'validee');
      expect(lines[1].progressPercent, 100);
      expect(lines[0].progressPercent, 0);
      if (paymentsActive) {
        // Le « déjà encaissé » vient des reçus : plus de saisie manuelle.
        expect(find.text('Encaissement'), findsNothing);
        expect(find.widgetWithText(FilledButton, 'Encaisser'), findsWidgets);
        expect(find.text('Encaissements'), findsOneWidget);
        expect(find.text('Aucun encaissement pour le moment.'), findsOneWidget);
      } else {
        expect(find.text('Encaissement'), findsOneWidget);
        expect(find.text('Encaissements'), findsNothing);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('l’onglet résume les marchés et leurs situations',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final s1 = WorkSituation(
      id: 's1',
      companyId: 'c1',
      projectId: 'p1',
      quoteId: 'q1',
      number: 1,
      date: DateTime(2026, 10, 31),
      status: 'payee',
      amountPaid: 1,
    );
    final lines = [
      SituationLine.fromQuoteItem(_items[0]).withProgress(50),
      SituationLine.fromQuoteItem(_items[1]).withProgress(100),
    ];
    final data = SituationsData([s1], {'s1': lines});
    await tester.pumpWidget(_app(
      const Scaffold(body: SituationsTab()),
      [
        scopedSituationsProvider.overrideWith((ref) async => data),
        scopedQuotesProvider.overrideWith((ref) async => [_quote]),
        projectsProvider.overrideWith((ref) async => const []),
      ],
    ));
    await tester.pumpAndSettle();

    expect(find.text('Gros œuvre villa'), findsOneWidget);
    expect(find.textContaining('Réalisé'), findsOneWidget);
    expect(find.text('Payée'), findsOneWidget);
    expect(find.text('Situation n°2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
