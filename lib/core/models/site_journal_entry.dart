/// Journal de chantier : une page par chantier et par jour (météo, effectif,
/// travaux réalisés, livraisons, problèmes, visites, photos).
library;

import 'package:flutter/material.dart';

import '../utils/formatting.dart';

/// Météo du jour (valeurs enregistrées dans la base).
enum JournalWeather {
  soleil('Soleil', Icons.wb_sunny_outlined),
  nuageux('Nuageux', Icons.cloud_outlined),
  pluie('Pluie', Icons.umbrella_outlined),
  vent('Vent', Icons.air),
  chaleur('Forte chaleur', Icons.thermostat_outlined),
  froid('Froid', Icons.ac_unit);

  const JournalWeather(this.label, this.icon);
  final String label;
  final IconData icon;

  static JournalWeather? fromKey(String? key) {
    for (final w in values) {
      if (w.name == key) {
        return w;
      }
    }
    return null;
  }
}

/// « 2026-11-23 » (format des dates de la base).
String journalDayKey(DateTime day) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${day.year}-${two(day.month)}-${two(day.day)}';
}

const journalWeekdays = [
  'Lundi',
  'Mardi',
  'Mercredi',
  'Jeudi',
  'Vendredi',
  'Samedi',
  'Dimanche',
];

const journalMonths = [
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

/// « Lundi 23 novembre 2026 ».
String journalDayLabel(DateTime day) =>
    '${journalWeekdays[day.weekday - 1]} ${day.day} '
    '${journalMonths[day.month - 1]} ${day.year}';

/// « Novembre 2026 ».
String journalMonthLabel(DateTime month) {
  final name = journalMonths[month.month - 1];
  return '${name[0].toUpperCase()}${name.substring(1)} ${month.year}';
}

class SiteJournalEntry {
  const SiteJournalEntry({
    required this.id,
    required this.companyId,
    required this.projectId,
    required this.day,
    this.weather,
    this.workersCount = 0,
    this.isStopped = false,
    this.workDone = '',
    this.deliveries = '',
    this.issues = '',
    this.visits = '',
    this.photoPaths = const [],
    this.authorId,
    this.authorName = '',
    this.updatedAt,
  });

  /// Vide tant que la page n'est pas enregistrée.
  final String id;
  final String companyId;
  final String projectId;
  final DateTime day;
  final JournalWeather? weather;

  /// Personnes présentes sur le chantier ce jour-là.
  final int workersCount;

  /// Chantier arrêté (intempérie, attente…) : la raison va dans [issues].
  final bool isStopped;
  final String workDone;
  final String deliveries;
  final String issues;
  final String visits;

  /// Chemins des photos dans le stockage « project-documents ».
  final List<String> photoPaths;
  final String? authorId;
  final String authorName;
  final DateTime? updatedAt;

  static const bucketId = 'project-documents';

  bool get hasIssues => issues.trim().isNotEmpty;

  /// Rien n'est encore saisi (page vierge).
  bool get isBlank =>
      weather == null &&
      workersCount == 0 &&
      !isStopped &&
      workDone.trim().isEmpty &&
      deliveries.trim().isEmpty &&
      issues.trim().isEmpty &&
      visits.trim().isEmpty &&
      photoPaths.isEmpty;

  factory SiteJournalEntry.fromMap(Map<String, dynamic> map) {
    String text(String key) => (map[key] as String?) ?? '';
    return SiteJournalEntry(
      id: map['id'] as String,
      companyId: map['company_id'] as String,
      projectId: map['project_id'] as String,
      day: dateOnly(DateTime.parse(map['day'] as String)),
      weather: JournalWeather.fromKey(map['weather'] as String?),
      workersCount: (map['workers_count'] as num?)?.toInt() ?? 0,
      isStopped: map['is_stopped'] == true,
      workDone: text('work_done'),
      deliveries: text('deliveries'),
      issues: text('issues'),
      visits: text('visits'),
      photoPaths: [
        for (final p in (map['photo_paths'] as List?) ?? const []) '$p',
      ],
      authorId: map['author_id'] as String?,
      authorName: text('author_name'),
      updatedAt: map['updated_at'] == null
          ? null
          : DateTime.tryParse(map['updated_at'] as String)?.toLocal(),
    );
  }

  /// Colonnes enregistrées (sans l'identifiant ni les dates automatiques).
  Map<String, dynamic> toMap() => {
        'company_id': companyId,
        'project_id': projectId,
        'day': journalDayKey(day),
        'weather': weather?.name ?? '',
        'workers_count': workersCount,
        'is_stopped': isStopped,
        'work_done': workDone.trim(),
        'deliveries': deliveries.trim(),
        'issues': issues.trim(),
        'visits': visits.trim(),
        'photo_paths': photoPaths,
        'author_id': authorId,
        'author_name': authorName,
      };

  SiteJournalEntry copyWith({
    String? id,
    String? projectId,
    DateTime? day,
    JournalWeather? Function()? weather,
    int? workersCount,
    bool? isStopped,
    String? workDone,
    String? deliveries,
    String? issues,
    String? visits,
    List<String>? photoPaths,
    String? authorId,
    String? authorName,
  }) =>
      SiteJournalEntry(
        id: id ?? this.id,
        companyId: companyId,
        projectId: projectId ?? this.projectId,
        day: day ?? this.day,
        weather: weather == null ? this.weather : weather(),
        workersCount: workersCount ?? this.workersCount,
        isStopped: isStopped ?? this.isStopped,
        workDone: workDone ?? this.workDone,
        deliveries: deliveries ?? this.deliveries,
        issues: issues ?? this.issues,
        visits: visits ?? this.visits,
        photoPaths: photoPaths ?? this.photoPaths,
        authorId: authorId ?? this.authorId,
        authorName: authorName ?? this.authorName,
        updatedAt: updatedAt,
      );
}

/// Chiffres d'une liste de pages (bandeau du module et Rapports).
class JournalSummary {
  const JournalSummary({
    required this.days,
    required this.averageWorkers,
    required this.stoppedDays,
    required this.issueDays,
    required this.photos,
    required this.workerDays,
  });

  factory JournalSummary.of(List<SiteJournalEntry> entries) {
    final staffed = entries.where((e) => e.workersCount > 0).toList();
    final workerDays = staffed.fold<int>(0, (s, e) => s + e.workersCount);
    return JournalSummary(
      days: entries.length,
      averageWorkers: staffed.isEmpty ? 0 : workerDays / staffed.length,
      stoppedDays: entries.where((e) => e.isStopped).length,
      issueDays: entries.where((e) => e.hasIssues).length,
      photos: entries.fold<int>(0, (s, e) => s + e.photoPaths.length),
      workerDays: workerDays,
    );
  }

  /// Pages renseignées.
  final int days;

  /// Effectif moyen des jours où l'effectif est renseigné.
  final double averageWorkers;

  /// « 11,2 », « 12 » ou « — » sans effectif.
  String get averageLabel {
    if (averageWorkers == 0) {
      return '—';
    }
    final rounded = (averageWorkers * 10).round() / 10;
    return rounded == rounded.roundToDouble()
        ? rounded.toStringAsFixed(0)
        : rounded.toStringAsFixed(1).replaceAll('.', ',');
  }

  final int stoppedDays;

  /// Jours avec un problème signalé.
  final int issueDays;
  final int photos;

  /// Total des présences (homme × jour).
  final int workerDays;
}

/// Chemin de stockage d'une photo : projects/<projet>/journal/<jour>/…
String journalPhotoPath({
  required String projectId,
  required DateTime day,
  required String fileName,
  DateTime? now,
}) {
  final stamp = (now ?? DateTime.now()).microsecondsSinceEpoch;
  final safe = fileName
      .trim()
      .replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '_')
      .replaceAll(RegExp(r'_+'), '_');
  return 'projects/$projectId/journal/${journalDayKey(day)}/'
      '${stamp}_${safe.isEmpty ? 'photo.jpg' : safe}';
}

/// Type d'image d'après l'extension du fichier.
String journalPhotoMime(String fileName) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.png')) {
    return 'image/png';
  }
  if (lower.endsWith('.webp')) {
    return 'image/webp';
  }
  if (lower.endsWith('.heic')) {
    return 'image/heic';
  }
  return 'image/jpeg';
}
