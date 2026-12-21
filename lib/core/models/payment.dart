/// Encaissement : une somme reçue d'un client pour un chantier, avec son
/// reçu numéroté (REC-AAAA-NNN). Il peut régler une facture ou une
/// situation de travaux, être une avance sur un devis, ou n'être lié à
/// aucune pièce.
library;

/// Mode de paiement.
enum PaymentMethod {
  especes('Espèces'),
  cheque('Chèque'),
  virement('Virement bancaire'),
  versement('Versement bancaire'),
  effet('Effet / traite'),
  carte('Carte bancaire'),
  autre('Autre');

  const PaymentMethod(this.label);

  final String label;

  String get dbValue => name;

  static PaymentMethod fromDb(String? value) => PaymentMethod.values
      .firstWhere((m) => m.name == value, orElse: () => PaymentMethod.autre);

  /// Libellé du champ « référence » (null : pas de référence à saisir).
  String? get referenceLabel => switch (this) {
        PaymentMethod.cheque => 'N° du chèque',
        PaymentMethod.virement => 'Référence du virement',
        PaymentMethod.versement => 'Référence du versement',
        PaymentMethod.effet => 'N° de l’effet',
        PaymentMethod.carte => 'N° de transaction',
        PaymentMethod.especes || PaymentMethod.autre => null,
      };

  /// Le paiement passe par une banque (champ « banque » proposé).
  bool get hasBank => switch (this) {
        PaymentMethod.cheque ||
        PaymentMethod.virement ||
        PaymentMethod.versement ||
        PaymentMethod.effet =>
          true,
        _ => false,
      };
}

/// Ce que règle un encaissement.
enum PaymentTargetKind {
  invoice('Facture'),
  situation('Situation de travaux'),
  quote('Avance sur devis'),
  none('Sans pièce');

  const PaymentTargetKind(this.label);

  final String label;
}

class Payment {
  const Payment({
    required this.id,
    required this.companyId,
    required this.projectId,
    required this.number,
    required this.date,
    required this.amount,
    required this.method,
    this.clientId,
    this.invoiceId,
    this.situationId,
    this.quoteId,
    this.reference = '',
    this.bank = '',
    this.payerName = '',
    this.notes = '',
    this.createdBy,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String companyId;
  final String projectId;
  final String? clientId;
  final String? invoiceId;
  final String? situationId;
  final String? quoteId;

  /// N° du reçu, ex. REC-2026-004.
  final String number;
  final DateTime date;
  final double amount;
  final PaymentMethod method;

  /// N° de chèque, référence du virement…
  final String reference;
  final String bank;

  /// Personne ou société qui a payé (imprimée sur le reçu).
  final String payerName;
  final String notes;
  final String? createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isSaved => id.isNotEmpty;

  PaymentTargetKind get targetKind => invoiceId != null
      ? PaymentTargetKind.invoice
      : situationId != null
          ? PaymentTargetKind.situation
          : quoteId != null
              ? PaymentTargetKind.quote
              : PaymentTargetKind.none;

  /// Règle une facture ou une situation (le « déjà réglé » de la pièce suit
  /// alors les encaissements).
  bool get settlesDocument => invoiceId != null || situationId != null;

  factory Payment.fromMap(Map<String, dynamic> map) => Payment(
        id: map['id'] as String,
        companyId: map['company_id'] as String,
        projectId: map['project_id'] as String,
        clientId: map['client_id']?.toString(),
        invoiceId: map['invoice_id']?.toString(),
        situationId: map['situation_id']?.toString(),
        quoteId: map['quote_id']?.toString(),
        number: map['number'] as String? ?? '',
        date: DateTime.parse(map['payment_date'] as String),
        amount: (map['amount'] as num?)?.toDouble() ?? 0,
        method: PaymentMethod.fromDb(map['method'] as String?),
        reference: map['reference'] as String? ?? '',
        bank: map['bank'] as String? ?? '',
        payerName: map['payer_name'] as String? ?? '',
        notes: map['notes'] as String? ?? '',
        createdBy: map['created_by']?.toString(),
        createdAt: _time(map['created_at']),
        updatedAt: _time(map['updated_at']),
      );

  /// Colonnes enregistrées (création et modification).
  Map<String, dynamic> toMap() => {
        'company_id': companyId,
        'project_id': projectId,
        'client_id': clientId,
        'invoice_id': invoiceId,
        'situation_id': situationId,
        'quote_id': quoteId,
        'number': number,
        'payment_date': _dateText(date),
        'amount': double.parse(amount.toStringAsFixed(2)),
        'method': method.dbValue,
        'reference': reference.trim(),
        'bank': method.hasBank ? bank.trim() : '',
        'payer_name': payerName.trim(),
        'notes': notes.trim(),
        if (!isSaved) 'created_by': createdBy,
      };

  Payment copyWith({
    String? id,
    String? number,
    String? projectId,
    String? clientId,
    bool clearClient = false,
    String? invoiceId,
    String? situationId,
    String? quoteId,
    bool clearTarget = false,
    DateTime? date,
    double? amount,
    PaymentMethod? method,
    String? reference,
    String? bank,
    String? payerName,
    String? notes,
  }) =>
      Payment(
        id: id ?? this.id,
        companyId: companyId,
        projectId: projectId ?? this.projectId,
        clientId: clearClient ? null : (clientId ?? this.clientId),
        invoiceId: clearTarget ? invoiceId : (invoiceId ?? this.invoiceId),
        situationId:
            clearTarget ? situationId : (situationId ?? this.situationId),
        quoteId: clearTarget ? quoteId : (quoteId ?? this.quoteId),
        number: number ?? this.number,
        date: date ?? this.date,
        amount: amount ?? this.amount,
        method: method ?? this.method,
        reference: reference ?? this.reference,
        bank: bank ?? this.bank,
        payerName: payerName ?? this.payerName,
        notes: notes ?? this.notes,
        createdBy: createdBy,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

  /// Ordre chronologique : date du paiement, puis heure de saisie.
  static int chronological(Payment a, Payment b) {
    final byDate = a.date.compareTo(b.date);
    if (byDate != 0) {
      return byDate;
    }
    final at = a.createdAt, bt = b.createdAt;
    if (at != null && bt != null) {
      return at.compareTo(bt);
    }
    return a.number.compareTo(b.number);
  }

  static DateTime? _time(Object? value) =>
      value == null ? null : DateTime.tryParse(value.toString());

  static String _dateText(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

/// Prochain numéro de reçu de l'année : REC-AAAA-NNN.
String nextReceiptNumber(Iterable<String> existing, int year) {
  final prefix = 'REC-$year-';
  var max = 0;
  for (final number in existing) {
    if (!number.startsWith(prefix)) {
      continue;
    }
    final n = int.tryParse(number.substring(prefix.length)) ?? 0;
    if (n > max) {
      max = n;
    }
  }
  return '$prefix${(max + 1).toString().padLeft(3, '0')}';
}

/// Situation de la pièce réglée au moment d'un encaissement (imprimée sur
/// le reçu) : montant de la pièce, déjà réglé avant, reste après.
class PaymentBalance {
  const PaymentBalance({
    required this.documentTotal,
    required this.paidBefore,
    required this.amount,
  });

  /// [currentPaid] : « déjà réglé » actuel de la pièce (il comprend ce
  /// paiement et ceux qui ont suivi) ; [others] : les autres encaissements
  /// de la même pièce.
  factory PaymentBalance.of({
    required Payment payment,
    required double documentTotal,
    required double currentPaid,
    required Iterable<Payment> others,
  }) {
    var later = 0.0;
    for (final o in others) {
      if (o.id != payment.id && Payment.chronological(o, payment) > 0) {
        later += o.amount;
      }
    }
    final before = currentPaid - later - payment.amount;
    return PaymentBalance(
      documentTotal: documentTotal,
      paidBefore: before < 0.005 ? 0 : before,
      amount: payment.amount,
    );
  }

  final double documentTotal;
  final double paidBefore;
  final double amount;

  double get paidAfter => paidBefore + amount;
  double get remainingAfter {
    final r = documentTotal - paidAfter;
    return r < 0.005 ? 0 : r;
  }
}
