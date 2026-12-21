// Construction des rapports (logique pure, sans affichage ni base) : chaque
// rubrique produit des chiffres clés et des tableaux, que l'écran et le PDF
// présentent de la même façon. Ils concordent donc toujours.

import '../../../core/models/checklist_item.dart';
import '../../../core/models/document_layout.dart';
import '../../../core/models/payment.dart';
import '../../../core/models/payroll.dart';
import '../../../core/models/project_document.dart';
import '../../../core/models/project_invoice.dart';
import '../../../core/models/project_quote.dart';
import '../../../core/models/project_task.dart';
import '../../../core/models/purchase.dart';
import '../../../core/models/purchase_item.dart';
import '../../../core/models/purchase_workflow.dart';
import '../../../core/models/site_journal_entry.dart';
import '../../../core/models/quote_line_item.dart';
import '../../../core/utils/formatting.dart';
import '../../planning/presentation/gantt_print.dart';
import '../../planning/services/gantt_pdf.dart';
import 'report_period.dart';

/// Rubriques que l'on peut cocher dans le module Rapports.
enum ReportSection {
  tasks('Planning — tâches', 'planning'),
  gantt('Planning — Gantt', 'planning'),
  journal('Journal de chantier', 'journal'),
  purchases('Achats', 'achats'),
  quotes('Devis', 'devis'),
  invoices('Factures', 'devis'),
  payments('Encaissements', 'encaissements'),
  checklist('Check-list', 'checklist'),
  documents('Documents', 'documents'),
  payroll('Paye', 'paye');

  const ReportSection(this.label, this.permissionModule);
  final String label;

  /// Module des droits par rôle qui donne accès à la rubrique.
  final String permissionModule;
}

/// TVA appliquée aux devis (règle du module Devis).
const quoteTaxRate = 0.19;

class ReportColumn {
  const ReportColumn(this.label, {this.numeric = false, this.flex = 1});

  final String label;

  /// Aligné à droite (montants, quantités).
  final bool numeric;

  /// Largeur relative dans le tableau imprimé.
  final double flex;
}

class ReportTable {
  const ReportTable({
    required this.columns,
    required this.rows,
    this.title,
    this.totalRow,
    this.emptyText = 'Aucune donnée sur la période.',
  });

  final String? title;
  final List<ReportColumn> columns;
  final List<List<String>> rows;

  /// Ligne « Total » en bas du tableau.
  final List<String>? totalRow;
  final String emptyText;
}

class ReportFigure {
  const ReportFigure(this.label, this.value, {this.alert = false});

  final String label;
  final String value;

  /// Chiffre à surveiller (retards, reste à encaisser…).
  final bool alert;
}

/// Gantt d'un projet.
class ReportGantt {
  const ReportGantt(this.projectName, this.rows);

  final String projectName;
  final List<GanttPdfRow> rows;
}

class ReportSectionResult {
  const ReportSectionResult({
    required this.section,
    this.figures = const [],
    this.tables = const [],
    this.notes = const [],
    this.gantts = const [],
  });

  final ReportSection section;
  final List<ReportFigure> figures;
  final List<ReportTable> tables;
  final List<String> notes;
  final List<ReportGantt> gantts;

  /// Le tableau principal a-t-il au moins une ligne ?
  bool get isEmpty =>
      gantts.every((g) => g.rows.isEmpty) &&
      (tables.isEmpty || tables.first.rows.isEmpty);
}

/// Noms des fiches liées (projets, personnes, fournisseurs, clients).
class ReportNames {
  const ReportNames({
    this.projects = const {},
    this.users = const {},
    this.suppliers = const {},
    this.clients = const {},
    this.projectClients = const {},
  });

  final Map<String, String> projects;
  final Map<String, String> users;
  final Map<String, String> suppliers;
  final Map<String, String> clients;

  /// Client de chaque projet (sa fiche client, sinon le nom saisi).
  final Map<String, String> projectClients;

  /// Client d'une pièce : le sien, sinon celui de son projet.
  String client(String? clientId, String? projectId) =>
      clients[clientId] ?? projectClients[projectId] ?? '—';

  String project(String? id) =>
      id == null ? 'Général' : projects[id] ?? 'Projet supprimé';
  String user(String? id) => id == null ? '—' : users[id] ?? '—';
}

/// Contexte commun à toutes les rubriques.
class ReportContext {
  const ReportContext({
    required this.period,
    required this.names,
    required this.allProjects,
    required this.today,
  });

  final ReportPeriod period;
  final ReportNames names;

  /// Rapport sur tous les projets : une colonne « Projet » est ajoutée.
  final bool allProjects;
  final DateTime today;
}

String _percent(double value) => '${value.round()} %';

String _plural(int n, String one, [String? many]) =>
    '$n ${n > 1 ? (many ?? '${one}s') : one}';

// ---------------------------------------------------------------- Tâches

String taskStatusLabel(String status) => switch (status) {
      'brouillon' => 'Brouillon',
      'a_faire' => 'À faire',
      'en_cours' => 'En cours',
      'bloquee' => 'Bloquée',
      'terminee' => 'Terminée',
      'annulee' => 'Annulée',
      'archivee' => 'Archivée',
      _ => status,
    };

bool isTaskLate(ProjectTask t, DateTime today) {
  final end = t.plannedEndDate;
  return end != null &&
      dateOnly(end).isBefore(dateOnly(today)) &&
      !const {'terminee', 'annulee', 'archivee'}.contains(t.status) &&
      t.progress < 100;
}

/// Tâches de la période : leurs dates prévues croisent la période ; une
/// tâche sans date compte si elle a été créée dans la période.
List<ProjectTask> tasksInPeriod(List<ProjectTask> tasks, ReportPeriod period) {
  final list = tasks.where((t) {
    if (t.isArchived) {
      return false;
    }
    if (t.plannedStartDate == null && t.plannedEndDate == null) {
      return period.contains(t.createdAt);
    }
    return period.overlaps(t.plannedStartDate, t.plannedEndDate);
  }).toList()
    ..sort((a, b) {
      final da = a.plannedStartDate ?? a.plannedEndDate ?? a.createdAt;
      final db = b.plannedStartDate ?? b.plannedEndDate ?? b.createdAt;
      return da.compareTo(db);
    });
  return list;
}

ReportSectionResult buildTasksReport(List<ProjectTask> tasks, ReportContext c) {
  final list = tasksInPeriod(tasks, c.period);
  final done = list.where((t) => t.status == 'terminee').length;
  final running = list.where((t) => t.status == 'en_cours').length;
  final late = list.where((t) => isTaskLate(t, c.today)).length;
  final blocked = list.where((t) => t.status == 'bloquee').length;
  final average = list.isEmpty
      ? 0.0
      : list.fold<double>(0, (s, t) => s + t.progress) / list.length;

  String day(DateTime? d) => d == null ? '—' : formatDay(d);
  return ReportSectionResult(
    section: ReportSection.tasks,
    figures: [
      ReportFigure('Tâches', '${list.length}'),
      ReportFigure('Terminées', '$done'),
      ReportFigure('En cours', '$running'),
      ReportFigure('En retard', '$late', alert: late > 0),
      if (blocked > 0) ReportFigure('Bloquées', '$blocked', alert: true),
      ReportFigure('Avancement moyen', _percent(average)),
    ],
    tables: [
      ReportTable(
        columns: [
          const ReportColumn('Tâche', flex: 2.4),
          if (c.allProjects) const ReportColumn('Projet', flex: 1.4),
          const ReportColumn('Lot', flex: 1.2),
          const ReportColumn('Responsable', flex: 1.3),
          const ReportColumn('Début'),
          const ReportColumn('Fin'),
          const ReportColumn('Avanc.', numeric: true, flex: 0.7),
          const ReportColumn('État', flex: 1.1),
        ],
        rows: [
          for (final t in list)
            [
              t.isMilestone ? '◆ ${t.title}' : t.title,
              if (c.allProjects) c.names.project(t.projectId),
              t.lot.isEmpty ? '—' : t.lot,
              c.names.user(t.assignedTo),
              day(t.plannedStartDate),
              day(t.plannedEndDate),
              _percent(t.progress),
              isTaskLate(t, c.today) ? 'En retard' : taskStatusLabel(t.status),
            ],
        ],
        emptyText: 'Aucune tâche prévue sur la période.',
      ),
    ],
  );
}

ReportSectionResult buildGanttReport(List<ProjectTask> tasks, ReportContext c) {
  final list = tasksInPeriod(tasks, c.period);
  final byProject = <String, List<ProjectTask>>{};
  for (final t in list) {
    byProject.putIfAbsent(t.projectId, () => []).add(t);
  }
  final gantts = [
    for (final e in byProject.entries)
      ReportGantt(
        c.names.project(e.key),
        ganttRowsFromTasks(
          e.value,
          isLate: (t) => isTaskLate(t, c.today),
          assigneeNames: c.names.users,
          today: c.today,
        ),
      ),
  ]..removeWhere((g) => g.rows.isEmpty);
  final dated = gantts.fold<int>(0, (s, g) => s + g.rows.length);
  return ReportSectionResult(
    section: ReportSection.gantt,
    figures: [
      ReportFigure('Tâches datées', '$dated'),
      if (c.allProjects) ReportFigure('Projets', '${gantts.length}'),
    ],
    gantts: gantts,
    notes: [
      if (list.length > dated)
        '${_plural(list.length - dated, 'tâche')} sans date '
            'n’apparaissent pas sur le Gantt.',
    ],
  );
}

// ---------------------------------------------------------------- Achats

double? purchaseAmount(List<PurchaseItem> items) =>
    items.isEmpty ? null : items.fold<double>(0, (s, i) => s + i.total);

ReportSectionResult buildPurchasesReport(
  List<Purchase> purchases,
  Map<String, List<PurchaseItem>> items,
  ReportContext c,
) {
  final list = purchases.where((p) => c.period.contains(p.createdAt)).toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  var total = 0.0;
  var withoutAmount = 0;
  final bySupplier = <String, (int, double)>{};
  final byStep = <String, (int, double)>{};
  for (final p in list) {
    final amount = purchaseAmount(items[p.id] ?? const []);
    if (amount == null) {
      withoutAmount++;
    }
    total += amount ?? 0;
    final supplier = c.names.suppliers[p.supplierId] ?? 'Non renseigné';
    final s = bySupplier[supplier] ?? (0, 0.0);
    bySupplier[supplier] = (s.$1 + 1, s.$2 + (amount ?? 0));
    final step = PurchaseWorkflow.label(p.status);
    final st = byStep[step] ?? (0, 0.0);
    byStep[step] = (st.$1 + 1, st.$2 + (amount ?? 0));
  }
  final delivered = list.where((p) => p.status == 'livre').length;
  final waiting = list.where((p) => p.status == 'brouillon').length;

  List<List<String>> breakdown(Map<String, (int, double)> map) {
    final entries = map.entries.toList()
      ..sort((a, b) => b.value.$2.compareTo(a.value.$2));
    return [
      for (final e in entries)
        [
          e.key,
          '${e.value.$1}',
          formatAmount(e.value.$2),
          total == 0 ? '—' : _percent(e.value.$2 / total * 100),
        ],
    ];
  }

  const breakdownColumns = [
    ReportColumn('', flex: 2.4),
    ReportColumn('Achats', numeric: true, flex: 0.8),
    ReportColumn('Montant', numeric: true, flex: 1.4),
    ReportColumn('Part', numeric: true, flex: 0.7),
  ];

  return ReportSectionResult(
    section: ReportSection.purchases,
    figures: [
      ReportFigure('Achats', '${list.length}'),
      ReportFigure('Montant total', formatAmount(total)),
      ReportFigure('Besoins à valider', '$waiting', alert: waiting > 0),
      ReportFigure('Livrés', '$delivered'),
    ],
    tables: [
      ReportTable(
        columns: [
          const ReportColumn('Date'),
          const ReportColumn('N° BC', flex: 1.1),
          const ReportColumn('Achat', flex: 2.2),
          if (c.allProjects) const ReportColumn('Projet', flex: 1.3),
          const ReportColumn('Fournisseur', flex: 1.5),
          const ReportColumn('Étape', flex: 1.1),
          const ReportColumn('Montant', numeric: true, flex: 1.3),
        ],
        rows: [
          for (final p in list)
            [
              formatDay(p.createdAt),
              (p.orderNumber ?? '').isEmpty ? '—' : p.orderNumber!,
              p.title,
              if (c.allProjects) c.names.project(p.projectId),
              c.names.suppliers[p.supplierId] ?? '—',
              PurchaseWorkflow.label(p.status),
              switch (purchaseAmount(items[p.id] ?? const [])) {
                null => 'Non chiffré',
                final a => formatAmount(a),
              },
            ],
        ],
        totalRow: list.isEmpty
            ? null
            : [
                'Total',
                '',
                _plural(list.length, 'achat'),
                if (c.allProjects) '',
                '',
                '',
                formatAmount(total),
              ],
        emptyText: 'Aucun achat sur la période.',
      ),
      if (list.isNotEmpty) ...[
        ReportTable(
          title: 'Par fournisseur',
          columns: [
            const ReportColumn('Fournisseur', flex: 2.4),
            ...breakdownColumns.skip(1),
          ],
          rows: breakdown(bySupplier),
        ),
        ReportTable(
          title: 'Par étape',
          columns: [
            const ReportColumn('Étape', flex: 2.4),
            ...breakdownColumns.skip(1),
          ],
          rows: breakdown(byStep),
        ),
      ],
    ],
    notes: [
      if (withoutAmount > 0)
        '${_plural(withoutAmount, 'achat')} sans article chiffré : '
            'non compté(s) dans le montant.',
    ],
  );
}

// ------------------------------------------------------------------ Devis

String quoteStatusLabel(String status) => switch (status) {
      'brouillon' => 'Brouillon',
      'envoye' => 'Envoyé',
      'signe' => 'Signé',
      'annule' => 'Annulé',
      'archive' => 'Archivé',
      _ => status,
    };

/// HT du devis (remises de ligne puis remise globale) ; null sans ligne.
double? quoteHt(ProjectQuote q, List<QuoteLineItem> items) {
  if (items.isEmpty) {
    return null;
  }
  return DocumentTotals(
    [
      for (final i in items)
        PricedLine(
          quantity: i.quantity,
          unitPrice: i.unitPrice,
          discountPercent: i.discountPercent,
        ),
    ],
    globalDiscountPercent: q.discountPercent,
    taxRatePercent: quoteTaxRate * 100,
  ).netHt;
}

ReportSectionResult buildQuotesReport(
  List<ProjectQuote> quotes,
  Map<String, List<QuoteLineItem>> items,
  ReportContext c,
) {
  final list = quotes.where((q) => c.period.contains(q.createdAt)).toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  var ht = 0.0;
  var signedHt = 0.0;
  var signed = 0;
  var sent = 0;
  for (final q in list) {
    final amount = quoteHt(q, items[q.id] ?? const []) ?? 0;
    ht += amount;
    if (q.status == 'signe') {
      signed++;
      signedHt += amount;
    }
    if (q.status == 'envoye') {
      sent++;
    }
  }
  final decided = list.where((q) => q.status != 'brouillon').length;
  return ReportSectionResult(
    section: ReportSection.quotes,
    figures: [
      ReportFigure('Devis', '${list.length}'),
      ReportFigure('Montant TTC', formatAmount(ht * (1 + quoteTaxRate))),
      ReportFigure('Signés', '$signed'),
      ReportFigure('Signés TTC', formatAmount(signedHt * (1 + quoteTaxRate))),
      ReportFigure('En attente de réponse', '$sent', alert: sent > 0),
      ReportFigure('Taux de signature',
          decided == 0 ? '—' : _percent(signed / decided * 100)),
    ],
    tables: [
      ReportTable(
        columns: [
          const ReportColumn('Date'),
          const ReportColumn('Devis', flex: 2.2),
          if (c.allProjects) const ReportColumn('Projet', flex: 1.3),
          const ReportColumn('Client', flex: 1.5),
          const ReportColumn('Statut', flex: 0.9),
          const ReportColumn('HT', numeric: true, flex: 1.3),
          const ReportColumn('TTC', numeric: true, flex: 1.3),
        ],
        rows: [
          for (final q in list)
            [
              formatDay(q.createdAt),
              q.title,
              if (c.allProjects) c.names.project(q.projectId),
              c.names.client(q.clientId, q.projectId),
              quoteStatusLabel(q.status),
              ...switch (quoteHt(q, items[q.id] ?? const [])) {
                null => ['Non chiffré', '—'],
                final a => [
                    formatAmount(a),
                    formatAmount(a * (1 + quoteTaxRate)),
                  ],
              },
            ],
        ],
        totalRow: list.isEmpty
            ? null
            : [
                'Total',
                _plural(list.length, 'devis', 'devis'),
                if (c.allProjects) '',
                '',
                '',
                formatAmount(ht),
                formatAmount(ht * (1 + quoteTaxRate)),
              ],
        emptyText: 'Aucun devis sur la période.',
      ),
    ],
    notes: [
      'TVA ${(quoteTaxRate * 100).round()} % appliquée comme dans le module '
          'Devis.',
    ],
  );
}

// --------------------------------------------------------------- Factures

ReportSectionResult buildInvoicesReport(
  List<ProjectInvoice> invoices,
  Map<String, List<InvoiceLineItem>> items,
  ReportContext c,
) {
  final list = invoices
      .where((i) => i.status != 'annulee' && c.period.contains(i.issueDate))
      .toList()
    ..sort((a, b) => a.issueDate.compareTo(b.issueDate));
  var ttc = 0.0;
  var paid = 0.0;
  var remaining = 0.0;
  var overdue = 0;
  var overdueAmount = 0.0;
  final rows = <List<String>>[];
  for (final inv in list) {
    final t = InvoiceTotals(
        items[inv.id] ?? const [], inv.taxRate, inv.amountPaid,
        globalDiscountPercent: inv.discountPercent);
    ttc += t.ttc;
    paid += inv.amountPaid;
    remaining += t.remaining;
    final late = inv.dueDate != null &&
        dateOnly(inv.dueDate!).isBefore(dateOnly(c.today)) &&
        t.remaining > 0.005;
    if (late) {
      overdue++;
      overdueAmount += t.remaining;
    }
    rows.add([
      inv.number.isEmpty ? '—' : inv.number,
      formatDay(inv.issueDate),
      if (c.allProjects) c.names.project(inv.projectId),
      c.names.client(inv.clientId, inv.projectId),
      formatAmount(t.ttc),
      formatAmount(inv.amountPaid),
      formatAmount(t.remaining),
      inv.dueDate == null ? '—' : formatDay(inv.dueDate!),
      late ? 'En retard' : ProjectInvoice.statusLabel(inv.status),
    ]);
  }
  return ReportSectionResult(
    section: ReportSection.invoices,
    figures: [
      ReportFigure('Factures', '${list.length}'),
      ReportFigure('Facturé TTC', formatAmount(ttc)),
      ReportFigure('Encaissé', formatAmount(paid)),
      ReportFigure('Reste à encaisser', formatAmount(remaining),
          alert: remaining > 0.005),
      ReportFigure('En retard de paiement',
          overdue == 0 ? '0' : '$overdue · ${formatAmount(overdueAmount)}',
          alert: overdue > 0),
      ReportFigure(
          'Taux d’encaissement', ttc == 0 ? '—' : _percent(paid / ttc * 100)),
    ],
    tables: [
      ReportTable(
        columns: [
          const ReportColumn('N°', flex: 1.1),
          const ReportColumn('Date'),
          if (c.allProjects) const ReportColumn('Projet', flex: 1.3),
          const ReportColumn('Client', flex: 1.5),
          const ReportColumn('TTC', numeric: true, flex: 1.3),
          const ReportColumn('Encaissé', numeric: true, flex: 1.3),
          const ReportColumn('Reste', numeric: true, flex: 1.3),
          const ReportColumn('Échéance'),
          const ReportColumn('État', flex: 0.9),
        ],
        rows: rows,
        totalRow: list.isEmpty
            ? null
            : [
                'Total',
                '',
                if (c.allProjects) '',
                _plural(list.length, 'facture'),
                formatAmount(ttc),
                formatAmount(paid),
                formatAmount(remaining),
                '',
                '',
              ],
        emptyText: 'Aucune facture émise sur la période.',
      ),
    ],
    notes: const ['Factures annulées exclues.'],
  );
}

// ---------------------------------------------------------- Encaissements

/// [purposes] : objet de chaque encaissement (pièce réglée), par id.
ReportSectionResult buildPaymentsReport(
  List<Payment> payments,
  ReportContext c, {
  Map<String, String> purposes = const {},
}) {
  final list = payments.where((p) => c.period.contains(p.date)).toList()
    ..sort(Payment.chronological);
  var total = 0.0;
  var onDocuments = 0.0;
  final byMethod = <PaymentMethod, double>{};
  for (final p in list) {
    total += p.amount;
    if (p.settlesDocument) {
      onDocuments += p.amount;
    }
    byMethod.update(p.method, (v) => v + p.amount, ifAbsent: () => p.amount);
  }
  final methods = byMethod.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return ReportSectionResult(
    section: ReportSection.payments,
    figures: [
      ReportFigure('Reçus', '${list.length}'),
      ReportFigure('Encaissé', formatAmount(total)),
      ReportFigure('Factures et situations', formatAmount(onDocuments)),
      ReportFigure('Avances et sans pièce', formatAmount(total - onDocuments)),
      for (final m in methods) ReportFigure(m.key.label, formatAmount(m.value)),
    ],
    tables: [
      ReportTable(
        columns: [
          const ReportColumn('Reçu', flex: 1.1),
          const ReportColumn('Date'),
          if (c.allProjects) const ReportColumn('Projet', flex: 1.3),
          const ReportColumn('Client', flex: 1.4),
          const ReportColumn('Objet', flex: 1.8),
          const ReportColumn('Mode', flex: 1.1),
          const ReportColumn('Montant', numeric: true, flex: 1.3),
        ],
        rows: [
          for (final p in list)
            [
              p.number,
              formatDay(p.date),
              if (c.allProjects) c.names.project(p.projectId),
              p.payerName.trim().isNotEmpty
                  ? p.payerName.trim()
                  : c.names.client(p.clientId, p.projectId),
              purposes[p.id] ?? _paymentPurpose(p),
              [
                p.method.label,
                if (p.reference.trim().isNotEmpty) p.reference.trim(),
              ].join(' '),
              formatAmount(p.amount),
            ],
        ],
        totalRow: list.isEmpty
            ? null
            : [
                'Total',
                '',
                if (c.allProjects) '',
                _plural(list.length, 'reçu'),
                '',
                '',
                formatAmount(total),
              ],
        emptyText: 'Aucun encaissement sur la période.',
      ),
    ],
  );
}

String _paymentPurpose(Payment p) => switch (p.targetKind) {
      PaymentTargetKind.invoice => 'Facture',
      PaymentTargetKind.situation => 'Situation de travaux',
      PaymentTargetKind.quote => 'Avance sur devis',
      PaymentTargetKind.none =>
        p.notes.trim().isNotEmpty ? p.notes.trim() : 'Sans pièce',
    };

// ------------------------------------------------------------- Check-list

ReportSectionResult buildChecklistReport(
    List<ChecklistItem> items, ReportContext c) {
  DateTime? due(ChecklistItem i) => i.dueAt ?? i.dueDate;
  final list = items
      .where((i) =>
          c.period.contains(i.createdAt) ||
          (due(i) != null && c.period.contains(due(i))))
      .toList()
    ..sort((a, b) => (due(a) ?? a.createdAt).compareTo(due(b) ?? b.createdAt));
  final done = list.where((i) => i.isDone).length;
  final late =
      list.where((i) => !i.isDone && i.isOverdue(today: c.today)).length;
  String dueLabel(ChecklistItem i) => i.dueAt != null
      ? '${formatDay(i.dueAt!)} '
          '${i.dueAt!.hour.toString().padLeft(2, '0')}:'
          '${i.dueAt!.minute.toString().padLeft(2, '0')}'
      : i.dueDate == null
          ? '—'
          : formatDay(i.dueDate!);
  return ReportSectionResult(
    section: ReportSection.checklist,
    figures: [
      ReportFigure('Tâches', '${list.length}'),
      ReportFigure('Faites', '$done'),
      ReportFigure('À faire', '${list.length - done}'),
      ReportFigure('En retard', '$late', alert: late > 0),
    ],
    tables: [
      ReportTable(
        columns: [
          const ReportColumn('Tâche', flex: 2.6),
          const ReportColumn('Projet', flex: 1.3),
          const ReportColumn('De', flex: 1.2),
          const ReportColumn('Pour', flex: 1.2),
          const ReportColumn('Échéance', flex: 1.2),
          const ReportColumn('État', flex: 1.2),
        ],
        rows: [
          for (final i in list)
            [
              i.title,
              c.names.project(i.projectId),
              c.names.user(i.createdBy),
              c.names.user(i.assignedTo),
              dueLabel(i),
              i.isDone
                  ? 'Faite${i.doneAt == null ? '' : ' le ${formatDay(i.doneAt!)}'}'
                  : i.isOverdue(today: c.today)
                      ? 'En retard'
                      : 'À faire',
            ],
        ],
        emptyText: 'Aucune tâche de check-list sur la période.',
      ),
    ],
  );
}

// -------------------------------------------------------------- Documents

String documentCategoryLabel(String category) => switch (category) {
      'plan' => 'Plan',
      'photo' => 'Photo',
      'facture' => 'Facture',
      'bon_commande' => 'Bon de commande',
      'proforma' => 'Proforma',
      'pv' => 'PV',
      'rapport' => 'Rapport',
      'contrat' => 'Contrat',
      _ => 'Autre',
    };

ReportSectionResult buildDocumentsReport(
    List<ProjectDocument> documents, ReportContext c) {
  final list = documents.where((d) => c.period.contains(d.createdAt)).toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  final byCategory = <String, int>{};
  for (final d in list) {
    final label = documentCategoryLabel(d.category);
    byCategory[label] = (byCategory[label] ?? 0) + 1;
  }
  final categories = byCategory.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return ReportSectionResult(
    section: ReportSection.documents,
    figures: [
      ReportFigure('Documents ajoutés', '${list.length}'),
      for (final e in categories.take(3)) ReportFigure(e.key, '${e.value}'),
    ],
    tables: [
      ReportTable(
        columns: [
          const ReportColumn('Date'),
          const ReportColumn('Document', flex: 2.8),
          const ReportColumn('Catégorie', flex: 1.2),
          if (c.allProjects) const ReportColumn('Projet', flex: 1.4),
        ],
        rows: [
          for (final d in list)
            [
              formatDay(d.createdAt),
              d.title.isEmpty ? d.fileName : d.title,
              documentCategoryLabel(d.category),
              if (c.allProjects) c.names.project(d.projectId),
            ],
        ],
        emptyText: 'Aucun document ajouté sur la période.',
      ),
    ],
  );
}

// ------------------------------------------------------ Journal de chantier

/// Pages du journal de la période, de la plus ancienne à la plus récente.
ReportSectionResult buildJournalReport(
    List<SiteJournalEntry> entries, ReportContext c) {
  final list = entries.where((e) => c.period.contains(e.day)).toList()
    ..sort((a, b) {
      final byDay = a.day.compareTo(b.day);
      return byDay != 0
          ? byDay
          : c.names
              .project(a.projectId)
              .compareTo(c.names.project(b.projectId));
    });
  final summary = JournalSummary.of(list);
  // Texte raccourci : une ligne de tableau doit tenir sur une page imprimée.
  String text(String value) {
    final t = value.trim().replaceAll(RegExp(r'\s*\n\s*'), ' · ');
    if (t.isEmpty) {
      return '—';
    }
    return t.length > 400 ? '${t.substring(0, 399)}…' : t;
  }

  return ReportSectionResult(
    section: ReportSection.journal,
    figures: [
      ReportFigure('Jours renseignés', '${summary.days}'),
      ReportFigure('Effectif moyen', summary.averageLabel),
      ReportFigure('Jours d’arrêt', '${summary.stoppedDays}',
          alert: summary.stoppedDays > 0),
      ReportFigure('Jours avec problème', '${summary.issueDays}',
          alert: summary.issueDays > 0),
      ReportFigure('Photos', '${summary.photos}'),
    ],
    tables: [
      ReportTable(
        columns: [
          const ReportColumn('Date', flex: 0.9),
          if (c.allProjects) const ReportColumn('Projet', flex: 1.2),
          const ReportColumn('Météo', flex: 0.9),
          const ReportColumn('Effectif', numeric: true, flex: 0.7),
          const ReportColumn('Travaux réalisés', flex: 3),
          const ReportColumn('Livraisons', flex: 1.6),
          const ReportColumn('Problèmes / arrêt', flex: 1.8),
          const ReportColumn('Visites', flex: 1.2),
        ],
        rows: [
          for (final e in list)
            [
              formatDay(e.day),
              if (c.allProjects) c.names.project(e.projectId),
              e.weather?.label ?? '—',
              e.workersCount > 0 ? '${e.workersCount}' : '—',
              text(e.workDone),
              text(e.deliveries),
              e.isStopped ? 'ARRÊT — ${text(e.issues)}' : text(e.issues),
              text(e.visits),
            ],
        ],
        totalRow: list.isEmpty
            ? null
            : [
                '${list.length} j',
                if (c.allProjects) '',
                '',
                '${summary.workerDays}',
                'présences cumulées (personne × jour)',
                '',
                '',
                '',
              ],
        emptyText: 'Aucune page du journal sur la période.',
      ),
    ],
  );
}

// ------------------------------------------------------------------- Paye

/// Paye de la période, calculée mois par mois comme dans le module Paye.
/// La partie fixe est comptée au prorata des jours du mois couverts par la
/// période.
ReportSectionResult buildPayrollReport(
  List<PayWorker> workers,
  PayMonthData data,
  ReportContext c,
) {
  final dates = [
    for (final a in data.attendance) a.day,
    for (final a in data.advances) a.day,
  ]..sort();
  final from = c.period.start ?? (dates.isEmpty ? null : dates.first);
  final to = c.period.end ??
      (dates.isEmpty
          ? null
          : dateOnly(c.today).isAfter(dates.last)
              ? dateOnly(c.today)
              : dates.last);

  final totals = <String, _PayTotals>{};
  if (from != null && to != null) {
    for (var month = DateTime(from.year, from.month);
        !month.isAfter(to);
        month = DateTime(month.year, month.month + 1)) {
      final monthEnd = DateTime(month.year, month.month + 1, 0);
      final segStart = from.isAfter(month) ? from : month;
      final segEnd = to.isBefore(monthEnd) ? to : monthEnd;
      bool inSeg(DateTime d) => !d.isBefore(segStart) && !d.isAfter(segEnd);
      final lines = computePayroll(
        workers,
        PayMonthData(
          attendance: data.attendance.where((a) => inSeg(a.day)).toList(),
          holidays: data.holidays.where((h) => inSeg(h.day)).toList(),
          advances: data.advances.where((a) => inSeg(a.day)).toList(),
        ),
      );
      final fraction = (segEnd.difference(segStart).inDays + 1) / monthEnd.day;
      for (final l in lines) {
        final t = totals.putIfAbsent(l.worker.id, () => _PayTotals(l.worker));
        t.days += l.paidDays;
        t.dailyPart += l.dailyPart;
        t.fixed += l.fixedPart * fraction;
        t.deductions += l.deductions;
      }
    }
  }
  final list = totals.values.toList()
    ..sort((a, b) => a.worker.fullName.compareTo(b.worker.fullName));
  double sum(double Function(_PayTotals) f) =>
      list.fold<double>(0, (s, t) => s + f(t));
  final net = sum((t) => t.net);

  return ReportSectionResult(
    section: ReportSection.payroll,
    figures: [
      ReportFigure('Personnes', '${list.length}'),
      ReportFigure('Jours payés', formatQuantity(sum((t) => t.days))),
      ReportFigure('Salaires', formatAmount(sum((t) => t.gross))),
      ReportFigure(
          'Acomptes et avances', formatAmount(sum((t) => t.deductions))),
      ReportFigure('Net à payer', formatAmount(net), alert: net < 0),
    ],
    tables: [
      ReportTable(
        columns: const [
          ReportColumn('Personne', flex: 2),
          ReportColumn('Poste', flex: 1.3),
          ReportColumn('Jours', numeric: true, flex: 0.7),
          ReportColumn('Prix / jour', numeric: true, flex: 1.2),
          ReportColumn('Partie jours', numeric: true, flex: 1.3),
          ReportColumn('Fixe', numeric: true, flex: 1.2),
          ReportColumn('Retenues', numeric: true, flex: 1.2),
          ReportColumn('Net', numeric: true, flex: 1.3),
        ],
        rows: [
          for (final t in list)
            [
              t.worker.fullName,
              t.worker.jobTitle.isEmpty ? '—' : t.worker.jobTitle,
              formatQuantity(t.days),
              formatAmount(t.worker.dailyRate),
              formatAmount(t.dailyPart),
              formatAmount(t.fixed),
              t.deductions == 0 ? '—' : '− ${formatAmount(t.deductions)}',
              formatAmount(t.net),
            ],
        ],
        totalRow: list.isEmpty
            ? null
            : [
                'Total',
                '',
                formatQuantity(sum((t) => t.days)),
                '',
                formatAmount(sum((t) => t.dailyPart)),
                formatAmount(sum((t) => t.fixed)),
                '− ${formatAmount(sum((t) => t.deductions))}',
                formatAmount(net),
              ],
        emptyText: 'Aucun pointage ni versement sur la période.',
      ),
    ],
    notes: const [
      'Toute l’entreprise (la paye n’est pas rattachée à un projet). Jours '
          'payés = jours pointés + jours fériés payés. Partie fixe au '
          'prorata des jours du mois compris dans la période.',
    ],
  );
}

class _PayTotals {
  _PayTotals(this.worker);

  final PayWorker worker;
  double days = 0;
  double dailyPart = 0;
  double fixed = 0;
  double deductions = 0;

  double get gross => dailyPart + fixed;
  double get net => gross - deductions;
}
