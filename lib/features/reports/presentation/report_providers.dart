import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/checklist_item.dart';
import '../../../core/models/client.dart';
import '../../../core/models/payment.dart';
import '../../../core/models/payroll.dart';
import '../../../core/models/project_document.dart';
import '../../../core/models/project_invoice.dart';
import '../../../core/models/project_quote.dart';
import '../../../core/models/project_task.dart';
import '../../../core/models/purchase.dart';
import '../../../core/models/purchase_item.dart';
import '../../../core/models/quote_line_item.dart';
import '../../../core/models/settings_user_entry.dart';
import '../../../core/models/site_journal_entry.dart';
import '../../../core/models/supplier.dart';
import '../../../core/providers/missing_table.dart';
import '../../../core/providers/module_refresh_provider.dart';
import '../../projects/presentation/providers/current_profile_provider.dart';
import '../../projects/presentation/providers/projects_providers.dart';
import '../../settings/presentation/providers/clients_providers.dart';
import '../../settings/presentation/providers/settings_providers.dart';
import '../../settings/presentation/providers/suppliers_providers.dart';
import '../data/report_data_repository.dart';
import '../domain/report_builder.dart';
import '../domain/report_period.dart';

final reportDataRepositoryProvider =
    Provider<ReportDataRepository>((ref) => ReportDataRepository());

/// Entreprise de l'utilisateur (null tant que le profil n'est pas lu).
final _companyId = FutureProvider<String?>(
    (ref) async => (await ref.watch(currentProfileProvider.future))?.companyId);

/// Données d'une rubrique ; la clé est le projet (null = tous les projets).
/// Changer de période ne relit rien : le filtrage est fait sur place.
Future<T> _load<T>(
  Ref ref,
  String? projectId,
  T empty,
  Future<T> Function(ReportDataRepository repo, String companyId) load,
) async {
  ref.watch(moduleRefreshRevisionProvider);
  final companyId = await ref.watch(_companyId.future);
  if (companyId == null) {
    return empty;
  }
  return load(ref.read(reportDataRepositoryProvider), companyId);
}

final reportTasksProvider = FutureProvider.family<List<ProjectTask>, String?>(
    (ref, p) => _load(ref, p, const [], (repo, c) => repo.tasks(c, p)));

final reportPurchasesProvider = FutureProvider.family<
    WithLines<Purchase, PurchaseItem>, String?>((ref,
        p) =>
    _load(ref, p, const WithLines([], {}), (repo, c) => repo.purchases(c, p)));

final reportQuotesProvider =
    FutureProvider.family<WithLines<ProjectQuote, QuoteLineItem>, String?>((ref,
            p) =>
        _load(ref, p, const WithLines([], {}), (repo, c) => repo.quotes(c, p)));

final reportInvoicesProvider =
    FutureProvider.family<WithLines<ProjectInvoice, InvoiceLineItem>, String?>(
        (ref, p) => _load(
            ref, p, const WithLines([], {}), (repo, c) => repo.invoices(c, p)));

final reportPaymentsProvider = FutureProvider.family<List<Payment>, String?>(
    (ref, p) => _load(ref, p, const [], (repo, c) => repo.payments(c, p)),
    retry: retryUnlessMissingTable);

final reportChecklistProvider =
    FutureProvider.family<List<ChecklistItem>, String?>(
        (ref, p) => _load(ref, p, const [], (repo, c) => repo.checklist(c, p)));

final reportDocumentsProvider =
    FutureProvider.family<List<ProjectDocument>, String?>(
        (ref, p) => _load(ref, p, const [], (repo, c) => repo.documents(c, p)));

final reportJournalProvider =
    FutureProvider.family<List<SiteJournalEntry>, String?>(
        (ref, p) => _load(ref, p, const [], (repo, c) => repo.journal(c, p)));

/// Paye de toute l'entreprise (pas rattachée à un projet).
final reportPayrollProvider = FutureProvider<(List<PayWorker>, PayMonthData)>(
    (ref) => _load(ref, null, (const [], const PayMonthData()),
        (repo, c) => repo.payroll(c)));

/// Noms des projets, personnes, fournisseurs et clients.
final reportNamesProvider = FutureProvider<ReportNames>((ref) async {
  final companyId = await ref.watch(_companyId.future);
  final projects = await ref.watch(projectsProvider.future);
  Future<T> safe<T>(Future<T> future, T fallback) async {
    try {
      return await future;
    } catch (_) {
      return fallback;
    }
  }

  final users = companyId == null
      ? const <SettingsUserEntry>[]
      : await safe(ref.watch(companyUsersProvider(companyId).future),
          const <SettingsUserEntry>[]);
  final suppliers = <Supplier>[
    ...await safe(ref.watch(activeSuppliersProvider.future), const []),
    ...await safe(ref.watch(archivedSuppliersProvider.future), const []),
  ];
  final clients = <Client>[
    ...await safe(ref.watch(activeClientsProvider.future), const []),
    ...await safe(ref.watch(archivedClientsProvider.future), const []),
  ];
  final clientNames = <String, String>{for (final c in clients) c.id: c.name};
  return ReportNames(
    projects: {for (final p in projects) p.id: p.name},
    projectClients: {
      for (final p in projects)
        if (clientNames[p.clientId] != null || p.clientName.trim().isNotEmpty)
          p.id: clientNames[p.clientId] ?? p.clientName.trim(),
    },
    users: {for (final u in users) u.id: u.displayName},
    suppliers: {for (final s in suppliers) s.id: s.name},
    clients: clientNames,
  );
});

typedef ReportQuery = ({
  ReportSection section,
  String? projectId,
  ReportPeriod period,
});

/// Une rubrique du rapport, prête à afficher ou imprimer.
final reportSectionProvider =
    FutureProvider.family<ReportSectionResult, ReportQuery>((ref, q) async {
  final names = await ref.watch(reportNamesProvider.future);
  final context = ReportContext(
    period: q.period,
    names: names,
    allProjects: q.projectId == null,
    today: DateTime.now(),
  );
  final p = q.projectId;
  switch (q.section) {
    case ReportSection.tasks:
      return buildTasksReport(
          await ref.watch(reportTasksProvider(p).future), context);
    case ReportSection.gantt:
      return buildGanttReport(
          await ref.watch(reportTasksProvider(p).future), context);
    case ReportSection.journal:
      return buildJournalReport(
          await ref.watch(reportJournalProvider(p).future), context);
    case ReportSection.purchases:
      final d = await ref.watch(reportPurchasesProvider(p).future);
      return buildPurchasesReport(d.records, d.lines, context);
    case ReportSection.quotes:
      final d = await ref.watch(reportQuotesProvider(p).future);
      return buildQuotesReport(d.records, d.lines, context);
    case ReportSection.invoices:
      final d = await ref.watch(reportInvoicesProvider(p).future);
      return buildInvoicesReport(d.records, d.lines, context);
    case ReportSection.payments:
      final List<Payment> payments;
      try {
        payments = await ref.watch(reportPaymentsProvider(p).future);
      } catch (error) {
        if (!isMissingTableError(error)) {
          rethrow;
        }
        return const ReportSectionResult(
          section: ReportSection.payments,
          notes: [
            'Encaissements pas encore activés dans la base (script SQL '
                '2026_encaissements.sql).',
          ],
        );
      }
      final (invoices, quotes) = await (
        ref.watch(reportInvoicesProvider(p).future),
        ref.watch(reportQuotesProvider(p).future),
      ).wait;
      final invoiceNumbers = {for (final i in invoices.records) i.id: i.number};
      final quoteTitles = {for (final q in quotes.records) q.id: q.title};
      return buildPaymentsReport(payments, context, purposes: {
        for (final pay in payments)
          if (invoiceNumbers[pay.invoiceId] != null)
            pay.id: 'Facture ${invoiceNumbers[pay.invoiceId]}'
          else if (quoteTitles[pay.quoteId] != null)
            pay.id: 'Avance — devis « ${quoteTitles[pay.quoteId]} »',
      });
    case ReportSection.checklist:
      return buildChecklistReport(
          await ref.watch(reportChecklistProvider(p).future), context);
    case ReportSection.documents:
      return buildDocumentsReport(
          await ref.watch(reportDocumentsProvider(p).future), context);
    case ReportSection.payroll:
      final d = await ref.watch(reportPayrollProvider.future);
      return buildPayrollReport(d.$1, d.$2, context);
  }
});
