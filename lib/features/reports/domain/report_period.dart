import '../../../core/utils/formatting.dart';

/// Raccourcis de période du module Rapports. Chaque période est un bloc du
/// calendrier (semaine du lundi au dimanche, mois, deux mois…), que les
/// flèches ‹ › font avancer ou reculer.
enum ReportPreset {
  week('Semaine'),
  month('Mois'),
  bimester('Bimestre'),
  quarter('Trimestre'),
  semester('Semestre'),
  year('Année'),
  all('Depuis le début'),
  custom('Dates choisies');

  const ReportPreset(this.label);
  final String label;

  /// Durée d'un bloc en mois (0 : pas un bloc de mois).
  int get months => switch (this) {
        month => 1,
        bimester => 2,
        quarter => 3,
        semester => 6,
        year => 12,
        _ => 0,
      };
}

const _monthNames = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

/// Période d'un rapport : du [start] au [end] inclus. Bornes nulles :
/// « depuis le début » (aucune limite).
class ReportPeriod {
  const ReportPeriod._(this.preset, this.start, this.end);

  /// Bloc [preset] contenant [day] (aujourd'hui par défaut).
  factory ReportPeriod.of(ReportPreset preset, {DateTime? day}) {
    final d = dateOnly(day ?? DateTime.now());
    if (preset == ReportPreset.week) {
      final monday = d.subtract(Duration(days: d.weekday - 1));
      return ReportPeriod._(
          preset, monday, monday.add(const Duration(days: 6)));
    }
    final months = preset.months;
    if (months == 0) {
      return const ReportPeriod._(ReportPreset.all, null, null);
    }
    final firstMonth = ((d.month - 1) ~/ months) * months + 1;
    return ReportPeriod._(
      preset,
      DateTime(d.year, firstMonth),
      DateTime(d.year, firstMonth + months, 0),
    );
  }

  factory ReportPeriod.custom(DateTime from, DateTime to) {
    final a = dateOnly(from);
    final b = dateOnly(to);
    return a.isAfter(b)
        ? ReportPeriod._(ReportPreset.custom, b, a)
        : ReportPeriod._(ReportPreset.custom, a, b);
  }

  final ReportPreset preset;
  final DateTime? start;
  final DateTime? end;

  bool get isUnbounded => start == null;

  /// Le bloc peut-il avancer/reculer avec les flèches ?
  bool get canShift =>
      preset != ReportPreset.all && preset != ReportPreset.custom;

  /// Bloc précédent (-1) ou suivant (+1).
  ReportPeriod shift(int step) {
    if (!canShift) {
      return this;
    }
    if (preset == ReportPreset.week) {
      return ReportPeriod.of(preset, day: start!.add(Duration(days: 7 * step)));
    }
    return ReportPeriod.of(preset,
        day: DateTime(start!.year, start!.month + preset.months * step));
  }

  /// Le jour donné est-il dans la période (bornes incluses) ?
  bool contains(DateTime? value) {
    if (value == null) {
      return isUnbounded;
    }
    if (isUnbounded) {
      return true;
    }
    final d = dateOnly(value);
    return !d.isBefore(start!) && !d.isAfter(end!);
  }

  /// La plage [from]..[to] croise-t-elle la période ?
  bool overlaps(DateTime? from, DateTime? to) {
    if (isUnbounded) {
      return true;
    }
    final a = from ?? to;
    final b = to ?? from;
    if (a == null || b == null) {
      return false;
    }
    return !dateOnly(b).isBefore(start!) && !dateOnly(a).isAfter(end!);
  }

  /// Libellé lisible : « Novembre 2026 », « Semaine du 02/11/2026 au
  /// 08/11/2026 », « Depuis le début »…
  String get label {
    if (isUnbounded) {
      return 'Depuis le début';
    }
    final s = start!;
    String month(DateTime d) => '${_monthNames[d.month - 1]} ${d.year}';
    switch (preset) {
      case ReportPreset.month:
        final m = month(s);
        return '${m[0].toUpperCase()}${m.substring(1)}';
      case ReportPreset.year:
        return 'Année ${s.year}';
      case ReportPreset.bimester:
      case ReportPreset.quarter:
      case ReportPreset.semester:
        final index = (s.month - 1) ~/ preset.months + 1;
        final rank = index == 1 ? '1er' : '$indexᵉ';
        return '$rank ${preset.label.toLowerCase()} ${s.year} '
            '(${_monthNames[s.month - 1]} – ${month(end!)})';
      case ReportPreset.week:
        return 'Semaine du ${formatDay(s)} au ${formatDay(end!)}';
      default:
        return 'Du ${formatDay(s)} au ${formatDay(end!)}';
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ReportPeriod &&
      other.preset == preset &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(preset, start, end);
}
