/// Situations de travaux : facturation d'un devis (le marché) au fur et à
/// mesure de l'avancement. Chaque ligne porte un avancement cumulé ; la
/// situation facture l'écart avec la situation précédente.
library;

import 'project_quote.dart';
import 'quote_line_item.dart';

String _dateText(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}'
    '-${d.day.toString().padLeft(2, '0')}';

double _num(dynamic v, [double fallback = 0]) =>
    (v as num?)?.toDouble() ?? fallback;

class WorkSituation {
  const WorkSituation({
    required this.id,
    required this.companyId,
    required this.projectId,
    required this.quoteId,
    required this.number,
    required this.date,
    this.status = 'brouillon',
    this.taxRate = 19,
    this.discountPercent = 0,
    this.retentionPercent = 5,
    this.advanceDeduction = 0,
    this.amountPaid = 0,
    this.notes = '',
    this.createdBy,
  });

  /// Vide tant que la situation n'est pas enregistrée.
  final String id;
  final String companyId;
  final String projectId;
  final String quoteId;

  /// N° d'ordre dans le marché : 1, 2, 3…
  final int number;
  final DateTime date;

  /// brouillon, validee, partielle, payee.
  final String status;

  /// TVA en % (19 = 19 %).
  final double taxRate;

  /// Remise globale du marché (reprise du devis).
  final double discountPercent;

  /// Retenue de garantie en % du montant TTC de la période.
  final double retentionPercent;

  /// Remboursement de l'avance déduit de cette situation (DA).
  final double advanceDeduction;
  final double amountPaid;
  final String notes;
  final String? createdBy;

  bool get isDraft => status == 'brouillon';
  bool get isSaved => id.isNotEmpty;

  static const statuses = ['brouillon', 'validee', 'partielle', 'payee'];

  static String statusLabel(String status) => switch (status) {
        'brouillon' => 'Brouillon',
        'validee' => 'Validée',
        'partielle' => 'Payée en partie',
        'payee' => 'Payée',
        _ => status,
      };

  /// Statut d'une situation validée d'après l'encaissement.
  static String statusFor(String current, double net, double paid) {
    if (current == 'brouillon') {
      return current;
    }
    if (paid <= 0.005) {
      return 'validee';
    }
    return paid >= net - 0.005 ? 'payee' : 'partielle';
  }

  factory WorkSituation.fromMap(Map<String, dynamic> map) {
    final date = DateTime.parse(map['situation_date'] as String);
    return WorkSituation(
      id: map['id'] as String,
      companyId: map['company_id'] as String,
      projectId: map['project_id'] as String,
      quoteId: map['quote_id'] as String,
      number: (map['number'] as num).toInt(),
      date: DateTime(date.year, date.month, date.day),
      status: (map['status'] as String?) ?? 'brouillon',
      taxRate: _num(map['tax_rate'], 19),
      discountPercent: _num(map['discount_percent']),
      retentionPercent: _num(map['retention_percent'], 5),
      advanceDeduction: _num(map['advance_deduction']),
      amountPaid: _num(map['amount_paid']),
      notes: (map['notes'] as String?) ?? '',
      createdBy: map['created_by'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
        'company_id': companyId,
        'project_id': projectId,
        'quote_id': quoteId,
        'number': number,
        'situation_date': _dateText(date),
        'status': status,
        'tax_rate': taxRate,
        'discount_percent': discountPercent,
        'retention_percent': retentionPercent,
        'advance_deduction': advanceDeduction,
        'amount_paid': amountPaid,
        'notes': notes.trim(),
        if (!isSaved) 'created_by': createdBy,
      };

  WorkSituation copyWith({
    String? id,
    DateTime? date,
    String? status,
    double? taxRate,
    double? retentionPercent,
    double? advanceDeduction,
    double? amountPaid,
    String? notes,
  }) =>
      WorkSituation(
        id: id ?? this.id,
        companyId: companyId,
        projectId: projectId,
        quoteId: quoteId,
        number: number,
        date: date ?? this.date,
        status: status ?? this.status,
        taxRate: taxRate ?? this.taxRate,
        discountPercent: discountPercent,
        retentionPercent: retentionPercent ?? this.retentionPercent,
        advanceDeduction: advanceDeduction ?? this.advanceDeduction,
        amountPaid: amountPaid ?? this.amountPaid,
        notes: notes ?? this.notes,
        createdBy: createdBy,
      );
}

/// Ligne du marché dans une situation.
class SituationLine {
  const SituationLine({
    required this.label,
    required this.unit,
    required this.quantity,
    required this.unitPrice,
    this.discountPercent = 0,
    this.previousPercent = 0,
    this.progressPercent = 0,
    this.sortOrder = 0,
  });

  final String label;
  final String unit;

  /// Quantité du marché.
  final double quantity;
  final double unitPrice;
  final double discountPercent;

  /// Avancement cumulé à la situation précédente (figé).
  final double previousPercent;

  /// Avancement cumulé à cette situation.
  final double progressPercent;
  final int sortOrder;

  /// Montant de la ligne au marché (HT, après remise de ligne).
  double get marketTotal => quantity * unitPrice * (1 - discountPercent / 100);
  double get cumulative => marketTotal * progressPercent / 100;
  double get previous => marketTotal * previousPercent / 100;
  double get period => cumulative - previous;

  /// Avancement de la période en points de %.
  double get periodPercent => progressPercent - previousPercent;

  factory SituationLine.fromMap(Map<String, dynamic> map) => SituationLine(
        label: (map['label'] as String?) ?? '',
        unit: (map['unit'] as String?) ?? 'u',
        quantity: _num(map['quantity']),
        unitPrice: _num(map['unit_price']),
        discountPercent: _num(map['discount_percent']),
        previousPercent: _num(map['previous_percent']),
        progressPercent: _num(map['progress_percent']),
        sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toInsertMap(
          String companyId, String situationId, int order) =>
      {
        'company_id': companyId,
        'situation_id': situationId,
        'label': label,
        'unit': unit,
        'quantity': quantity,
        'unit_price': unitPrice,
        'discount_percent': discountPercent,
        'previous_percent': previousPercent,
        'progress_percent': progressPercent,
        'sort_order': order,
      };

  /// Avancement borné : jamais en dessous du précédent ni au-dessus de 100.
  SituationLine withProgress(double percent) => SituationLine(
        label: label,
        unit: unit,
        quantity: quantity,
        unitPrice: unitPrice,
        discountPercent: discountPercent,
        previousPercent: previousPercent,
        progressPercent: percent.clamp(previousPercent, 100).toDouble(),
        sortOrder: sortOrder,
      );

  /// Ligne de la situation suivante : l'avancement actuel devient le
  /// précédent.
  SituationLine carriedOver() => SituationLine(
        label: label,
        unit: unit,
        quantity: quantity,
        unitPrice: unitPrice,
        discountPercent: discountPercent,
        previousPercent: progressPercent,
        progressPercent: progressPercent,
        sortOrder: sortOrder,
      );

  factory SituationLine.fromQuoteItem(QuoteLineItem item) => SituationLine(
        label: item.label,
        unit: item.unit,
        quantity: item.quantity,
        unitPrice: item.unitPrice,
        discountPercent: item.discountPercent,
        sortOrder: item.sortOrder,
      );
}

/// Montants d'une situation.
class SituationTotals {
  SituationTotals(List<SituationLine> lines, WorkSituation situation)
      : rate = situation.taxRate,
        retentionPercent = situation.retentionPercent,
        advanceDeduction = situation.advanceDeduction,
        amountPaid = situation.amountPaid {
    final keep = 1 - situation.discountPercent / 100;
    for (final l in lines) {
      marketHt += l.marketTotal * keep;
      cumulativeHt += l.cumulative * keep;
      previousHt += l.previous * keep;
    }
  }

  final double rate;
  final double retentionPercent;
  final double advanceDeduction;
  final double amountPaid;

  /// Montant total du marché HT (après remises).
  double marketHt = 0;

  /// Travaux réalisés depuis le début HT.
  double cumulativeHt = 0;

  /// Travaux déjà facturés aux situations précédentes HT.
  double previousHt = 0;

  /// Travaux de cette situation.
  double get periodHt => cumulativeHt - previousHt;
  double get tax => periodHt * rate / 100;
  double get periodTtc => periodHt + tax;
  double get retention => periodTtc * retentionPercent / 100;

  /// Montant à encaisser pour cette situation.
  double get net => periodTtc - retention - advanceDeduction;
  double get remaining => (net - amountPaid).clamp(0, double.infinity);

  /// Avancement global du marché (0 à 100).
  double get progressPercent =>
      marketHt <= 0 ? 0 : (cumulativeHt / marketHt * 100).clamp(0, 100);
}

/// Situation suivante d'un marché : lignes reprises de la dernière
/// situation (ou du devis pour la première).
({WorkSituation situation, List<SituationLine> lines}) draftNextSituation({
  required ProjectQuote quote,
  required List<QuoteLineItem> quoteItems,
  required WorkSituation? last,
  required List<SituationLine> lastLines,
  required DateTime today,
  String? createdBy,
}) {
  final situation = WorkSituation(
    id: '',
    companyId: quote.companyId,
    projectId: quote.projectId,
    quoteId: quote.id,
    number: (last?.number ?? 0) + 1,
    date: DateTime(today.year, today.month, today.day),
    taxRate: last?.taxRate ?? 19,
    discountPercent: last?.discountPercent ?? quote.discountPercent,
    retentionPercent: last?.retentionPercent ?? 5,
    createdBy: createdBy,
  );
  final lines = last == null
      ? [
          for (final item in [
            ...quoteItems
          ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
            SituationLine.fromQuoteItem(item),
        ]
      : [for (final l in lastLines) l.carriedOver()];
  return (situation: situation, lines: lines);
}

/// « 45 % », « 12,5 % ».
String formatPercent(double value) {
  final rounded = (value * 100).round() / 100;
  final text = rounded == rounded.roundToDouble()
      ? rounded.toStringAsFixed(0)
      : rounded
          .toStringAsFixed(2)
          .replaceAll(RegExp(r'0+$'), '')
          .replaceAll('.', ',');
  return '$text %';
}
