/// Module Paye : personnel, pointage journalier, jours fériés, acomptes et
/// avances, et calcul de la paye du mois. Paye interne (non déclarée) : un
/// net par jour pointé, plus une éventuelle partie fixe mensuelle.
library;

double _toDouble(dynamic value) =>
    value is num ? value.toDouble() : double.tryParse('$value') ?? 0;

/// Jour sans heure, au format de la base (`2026-11-05`).
String payDayKey(DateTime day) => '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

DateTime _parseDay(dynamic value) {
  final parts = '$value'.substring(0, 10).split('-');
  return DateTime(
      int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
}

/// Personne payée (ouvrier, chef d'équipe, gardien…).
class PayWorker {
  const PayWorker({
    required this.id,
    required this.companyId,
    required this.fullName,
    this.jobTitle = '',
    this.dailyRate = 0,
    this.fixedSalary = 0,
    this.isActive = true,
  });

  final String id;
  final String companyId;
  final String fullName;
  final String jobTitle;

  /// Prix unitaire : net payé par jour pointé.
  final double dailyRate;

  /// Partie fixe du salaire, par mois (0 = aucune).
  final double fixedSalary;

  /// Inactif : n'apparaît plus au pointage, son historique est conservé.
  final bool isActive;

  factory PayWorker.fromMap(Map<String, dynamic> map) => PayWorker(
        id: map['id'] as String,
        companyId: map['company_id'] as String,
        fullName: (map['full_name'] as String?) ?? '',
        jobTitle: (map['job_title'] as String?) ?? '',
        dailyRate: _toDouble(map['daily_rate']),
        fixedSalary: _toDouble(map['fixed_salary']),
        isActive: map['is_active'] != false,
      );

  Map<String, dynamic> toMap() => {
        'company_id': companyId,
        'full_name': fullName,
        'job_title': jobTitle,
        'daily_rate': dailyRate,
        'fixed_salary': fixedSalary,
        'is_active': isActive,
      };

  PayWorker copyWith({
    String? fullName,
    String? jobTitle,
    double? dailyRate,
    double? fixedSalary,
    bool? isActive,
  }) =>
      PayWorker(
        id: id,
        companyId: companyId,
        fullName: fullName ?? this.fullName,
        jobTitle: jobTitle ?? this.jobTitle,
        dailyRate: dailyRate ?? this.dailyRate,
        fixedSalary: fixedSalary ?? this.fixedSalary,
        isActive: isActive ?? this.isActive,
      );
}

/// Pointage d'une personne pour un jour : 1 = journée, 0,5 = demi-journée.
class PayAttendance {
  const PayAttendance({
    required this.workerId,
    required this.day,
    required this.value,
  });

  final String workerId;
  final DateTime day;
  final double value;

  factory PayAttendance.fromMap(Map<String, dynamic> map) => PayAttendance(
        workerId: map['worker_id'] as String,
        day: _parseDay(map['day']),
        value: _toDouble(map['value']),
      );
}

/// Jour férié de l'entreprise. Payé : compté comme une journée pour chaque
/// personne pointée au moins une fois dans le mois.
class PayHoliday {
  const PayHoliday({
    required this.id,
    required this.day,
    required this.label,
    this.isPaid = true,
  });

  final String id;
  final DateTime day;
  final String label;
  final bool isPaid;

  factory PayHoliday.fromMap(Map<String, dynamic> map) => PayHoliday(
        id: map['id'] as String,
        day: _parseDay(map['day']),
        label: (map['label'] as String?) ?? '',
        isPaid: map['is_paid'] != false,
      );
}

/// Acompte (sur le mois en cours) ou avance, déduit de la paye du mois de
/// sa date.
class PayAdvance {
  const PayAdvance({
    required this.id,
    required this.workerId,
    required this.day,
    required this.amount,
    this.kind = 'acompte',
    this.note = '',
  });

  final String id;
  final String workerId;
  final DateTime day;
  final double amount;

  /// `acompte` ou `avance`.
  final String kind;
  final String note;

  bool get isAvance => kind == 'avance';
  String get kindLabel => isAvance ? 'Avance' : 'Acompte';

  factory PayAdvance.fromMap(Map<String, dynamic> map) => PayAdvance(
        id: map['id'] as String,
        workerId: map['worker_id'] as String,
        day: _parseDay(map['day']),
        amount: _toDouble(map['amount']),
        kind: (map['kind'] as String?) ?? 'acompte',
        note: (map['note'] as String?) ?? '',
      );
}

/// Données d'un mois, telles que lues dans la base.
class PayMonthData {
  const PayMonthData({
    this.attendance = const [],
    this.holidays = const [],
    this.advances = const [],
  });

  final List<PayAttendance> attendance;
  final List<PayHoliday> holidays;
  final List<PayAdvance> advances;
}

/// Paye d'une personne pour un mois.
class PayLine {
  const PayLine({
    required this.worker,
    required this.daysWorked,
    required this.paidHolidays,
    required this.acomptes,
    required this.avances,
  });

  final PayWorker worker;
  final double daysWorked;

  /// Jours fériés payés non travaillés.
  final int paidHolidays;
  final double acomptes;
  final double avances;

  double get paidDays => daysWorked + paidHolidays;
  double get dailyPart => paidDays * worker.dailyRate;
  double get fixedPart => worker.isActive ? worker.fixedSalary : 0;
  double get gross => dailyPart + fixedPart;
  double get deductions => acomptes + avances;

  /// Reste à payer (négatif : la personne doit de l'argent).
  double get net => gross - deductions;
}

/// Paye du mois, générée à partir du pointage. Une personne apparaît si
/// elle est active, ou si elle a un pointage ou une retenue ce mois-là.
List<PayLine> computePayroll(List<PayWorker> workers, PayMonthData data) {
  final lines = <PayLine>[];
  for (final worker in workers) {
    final mine = data.attendance
        .where((a) => a.workerId == worker.id && a.value > 0)
        .toList();
    final workedDays = {for (final a in mine) payDayKey(a.day)};
    final daysWorked = mine.fold<double>(0, (sum, a) => sum + a.value);
    // Un férié payé n'est dû qu'à une personne présente dans le mois, et
    // ne s'ajoute pas à un jour déjà pointé.
    final paidHolidays = daysWorked == 0
        ? 0
        : data.holidays
            .where((h) => h.isPaid && !workedDays.contains(payDayKey(h.day)))
            .length;
    double total(bool avance) => data.advances
        .where((a) => a.workerId == worker.id && a.isAvance == avance)
        .fold<double>(0, (sum, a) => sum + a.amount);
    final line = PayLine(
      worker: worker,
      daysWorked: daysWorked,
      paidHolidays: paidHolidays,
      acomptes: total(false),
      avances: total(true),
    );
    if (worker.isActive || daysWorked > 0 || line.deductions > 0) {
      lines.add(line);
    }
  }
  return lines;
}

/// Fêtes nationales algériennes à date fixe (les fêtes religieuses changent
/// chaque année : à ajouter à la main).
List<({DateTime day, String label})> algerianFixedHolidays(int year) => [
      (day: DateTime(year, 1, 1), label: 'Nouvel an'),
      (day: DateTime(year, 1, 12), label: 'Yennayer'),
      (day: DateTime(year, 5, 1), label: 'Fête du travail'),
      (day: DateTime(year, 7, 5), label: 'Fête de l’indépendance'),
      (day: DateTime(year, 11, 1), label: 'Fête de la Révolution'),
    ];
