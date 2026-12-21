import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/checklist_item.dart';
import '../../../core/models/payment.dart';
import '../../../core/models/payroll.dart';
import '../../../core/models/project_document.dart';
import '../../../core/models/project_invoice.dart';
import '../../../core/models/project_quote.dart';
import '../../../core/models/project_task.dart';
import '../../../core/models/purchase.dart';
import '../../../core/models/purchase_item.dart';
import '../../../core/models/quote_line_item.dart';
import '../../../core/models/site_journal_entry.dart';
import '../../../core/services/supabase_service.dart';

/// Pièces d'un module avec leurs lignes (achats, devis, factures).
class WithLines<T, L> {
  const WithLines(this.records, this.lines);
  final List<T> records;
  final Map<String, List<L>> lines;
}

/// Lecture **complète** des données des rapports : Supabase limite chaque
/// réponse (1 000 lignes), on lit donc page par page jusqu'à la fin. Les
/// droits d'accès (RLS) s'appliquent comme partout.
class ReportDataRepository {
  ReportDataRepository({SupabaseClient? client})
      : _client = client ?? SupabaseService.client;

  final SupabaseClient _client;
  static const _page = 1000;
  static const _chunk = 100;

  /// Lignes de [table] de l'entreprise ; [projectId] null = tous projets.
  Future<List<Map<String, dynamic>>> _all(
    String table, {
    required String companyId,
    String? projectId,
  }) async {
    final rows = <Map<String, dynamic>>[];
    for (var from = 0;; from += _page) {
      var query = _client.from(table).select().eq('company_id', companyId);
      if (projectId != null) {
        query = query.eq('project_id', projectId);
      }
      final page = await query.order('id').range(from, from + _page - 1);
      rows.addAll(page);
      if (page.length < _page) {
        return rows;
      }
    }
  }

  /// Lignes de [table] rattachées aux identifiants [ids] (par paquets).
  Future<Map<String, List<Map<String, dynamic>>>> _lines(
    String table,
    String column,
    List<String> ids,
  ) async {
    final byParent = <String, List<Map<String, dynamic>>>{};
    for (var i = 0; i < ids.length; i += _chunk) {
      final chunk = ids.sublist(i, (i + _chunk).clamp(0, ids.length));
      for (var from = 0;; from += _page) {
        final page = await _client
            .from(table)
            .select()
            .inFilter(column, chunk)
            .order('id')
            .range(from, from + _page - 1);
        for (final row in page) {
          byParent.putIfAbsent(row[column] as String, () => []).add(row);
        }
        if (page.length < _page) {
          break;
        }
      }
    }
    for (final list in byParent.values) {
      list.sort((a, b) => ((a['sort_order'] as num?) ?? 0)
          .compareTo((b['sort_order'] as num?) ?? 0));
    }
    return byParent;
  }

  Future<List<ProjectTask>> tasks(String companyId, String? projectId) async =>
      [
        for (final r in await _all('project_tasks',
            companyId: companyId, projectId: projectId))
          ProjectTask.fromMap(r),
      ];

  Future<WithLines<Purchase, PurchaseItem>> purchases(
      String companyId, String? projectId) async {
    final records = [
      for (final r in await _all('purchases',
          companyId: companyId, projectId: projectId))
        Purchase.fromMap(r),
    ];
    final lines = await _lines(
        'purchase_items', 'purchase_id', [for (final p in records) p.id]);
    return WithLines(records, {
      for (final e in lines.entries)
        e.key: [for (final r in e.value) PurchaseItem.fromMap(r)],
    });
  }

  Future<WithLines<ProjectQuote, QuoteLineItem>> quotes(
      String companyId, String? projectId) async {
    final records = [
      for (final r in await _all('project_quotes',
          companyId: companyId, projectId: projectId))
        ProjectQuote.fromMap(r),
    ];
    final lines = await _lines(
        'project_quote_items', 'quote_id', [for (final q in records) q.id]);
    return WithLines(records, {
      for (final e in lines.entries)
        e.key: [for (final r in e.value) QuoteLineItem.fromMap(r)],
    });
  }

  Future<WithLines<ProjectInvoice, InvoiceLineItem>> invoices(
      String companyId, String? projectId) async {
    final records = [
      for (final r in await _all('project_invoices',
          companyId: companyId, projectId: projectId))
        ProjectInvoice.fromMap(r),
    ];
    final lines = await _lines(
        'project_invoice_items', 'invoice_id', [for (final i in records) i.id]);
    return WithLines(records, {
      for (final e in lines.entries)
        e.key: [for (final r in e.value) InvoiceLineItem.fromMap(r)],
    });
  }

  Future<List<Payment>> payments(String companyId, String? projectId) async => [
        for (final r in await _all('payments',
            companyId: companyId, projectId: projectId))
          Payment.fromMap(r),
      ];

  /// Check-list : sur un projet, ses tâches et les tâches générales.
  Future<List<ChecklistItem>> checklist(
      String companyId, String? projectId) async {
    final all = [
      for (final r in await _all('checklist_items', companyId: companyId))
        ChecklistItem.fromMap(r),
    ];
    return projectId == null
        ? all
        : all
            .where((i) => i.projectId == null || i.projectId == projectId)
            .toList();
  }

  Future<List<ProjectDocument>> documents(
          String companyId, String? projectId) async =>
      [
        for (final r in await _all('project_documents',
            companyId: companyId, projectId: projectId))
          ProjectDocument.fromMap(r),
      ];

  Future<List<SiteJournalEntry>> journal(
          String companyId, String? projectId) async =>
      [
        for (final r in await _all('site_journal_entries',
            companyId: companyId, projectId: projectId))
          SiteJournalEntry.fromMap(r),
      ];

  /// Paye de toute l'entreprise (personnel, pointage, fériés, retenues).
  Future<(List<PayWorker>, PayMonthData)> payroll(String companyId) async {
    final results = await Future.wait([
      _all('payroll_workers', companyId: companyId),
      _all('payroll_attendance', companyId: companyId),
      _all('payroll_holidays', companyId: companyId),
      _all('payroll_advances', companyId: companyId),
    ]);
    return (
      [for (final r in results[0]) PayWorker.fromMap(r)],
      PayMonthData(
        attendance: [for (final r in results[1]) PayAttendance.fromMap(r)],
        holidays: [for (final r in results[2]) PayHoliday.fromMap(r)],
        advances: [for (final r in results[3]) PayAdvance.fromMap(r)],
      ),
    );
  }
}
