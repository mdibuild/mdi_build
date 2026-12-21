import 'package:mdi_build/core/models/checklist_item.dart';
import 'package:mdi_build/core/models/payment.dart';
import 'package:mdi_build/core/models/payroll.dart';
import 'package:mdi_build/core/models/project_document.dart';
import 'package:mdi_build/core/models/project_invoice.dart';
import 'package:mdi_build/core/models/project_quote.dart';
import 'package:mdi_build/core/models/project_task.dart';
import 'package:mdi_build/core/models/purchase.dart';
import 'package:mdi_build/core/models/purchase_item.dart';
import 'package:mdi_build/core/models/quote_line_item.dart';
import 'package:mdi_build/core/models/site_journal_entry.dart';
import 'package:mdi_build/features/reports/data/report_data_repository.dart';

/// Données des rapports en mémoire (aucun accès à la base).
class FakeReportData implements ReportDataRepository {
  FakeReportData({
    this.taskList = const [],
    this.purchaseList = const [],
    this.purchaseLines = const {},
  });

  final List<ProjectTask> taskList;
  final List<Purchase> purchaseList;
  final Map<String, List<PurchaseItem>> purchaseLines;

  /// Projets demandés (null = tous les projets).
  final requestedProjects = <String?>[];

  @override
  Future<List<ProjectTask>> tasks(String companyId, String? projectId) async {
    requestedProjects.add(projectId);
    return [
      for (final t in taskList)
        if (projectId == null || t.projectId == projectId) t,
    ];
  }

  @override
  Future<WithLines<Purchase, PurchaseItem>> purchases(
          String companyId, String? projectId) async =>
      WithLines([
        for (final p in purchaseList)
          if (projectId == null || p.projectId == projectId) p,
      ], purchaseLines);

  @override
  Future<WithLines<ProjectQuote, QuoteLineItem>> quotes(
          String companyId, String? projectId) async =>
      const WithLines([], {});

  @override
  Future<WithLines<ProjectInvoice, InvoiceLineItem>> invoices(
          String companyId, String? projectId) async =>
      const WithLines([], {});

  @override
  Future<List<Payment>> payments(String companyId, String? projectId) async =>
      const [];

  @override
  Future<List<ChecklistItem>> checklist(
          String companyId, String? projectId) async =>
      const [];

  @override
  Future<List<ProjectDocument>> documents(
          String companyId, String? projectId) async =>
      const [];

  @override
  Future<List<SiteJournalEntry>> journal(
          String companyId, String? projectId) async =>
      const [];

  @override
  Future<(List<PayWorker>, PayMonthData)> payroll(String companyId) async =>
      (const <PayWorker>[], const PayMonthData());
}
