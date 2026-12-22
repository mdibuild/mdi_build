import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_palette_colors.dart';
import '../../../core/models/payroll.dart';
import '../../../core/models/role_permissions.dart';
import '../../../core/providers/module_refresh_provider.dart';
import '../../../shared/presentation/premium_ui.dart';
import '../../../shared/presentation/project_module_scaffold.dart';
import '../../projects/presentation/providers/current_profile_provider.dart';
import '../../../core/utils/formatting.dart';
import '../../settings/presentation/providers/role_permissions_providers.dart';
import '../data/payroll_repository.dart';
import '../../../shared/presentation/select_with_create.dart';

final payrollRepositoryProvider =
    Provider<PayrollRepository>((ref) => PayrollRepository());

final _payCompanyId = FutureProvider<String?>(
    (ref) async => (await ref.watch(currentProfileProvider.future))?.companyId);

final payWorkersProvider = FutureProvider<List<PayWorker>>((ref) async {
  ref.watch(moduleRefreshRevisionProvider);
  final companyId = await ref.watch(_payCompanyId.future);
  if (companyId == null) {
    return const [];
  }
  return ref.read(payrollRepositoryProvider).fetchWorkers(companyId);
});

/// Données d'un mois (clé : premier jour du mois).
final payMonthProvider =
    FutureProvider.family<PayMonthData, DateTime>((ref, month) async {
  ref.watch(moduleRefreshRevisionProvider);
  final companyId = await ref.watch(_payCompanyId.future);
  if (companyId == null) {
    return const PayMonthData();
  }
  return ref.read(payrollRepositoryProvider).fetchMonth(companyId, month);
});

final payHolidaysProvider =
    FutureProvider.family<List<PayHoliday>, int>((ref, year) async {
  ref.watch(moduleRefreshRevisionProvider);
  final companyId = await ref.watch(_payCompanyId.future);
  if (companyId == null) {
    return const [];
  }
  return ref.read(payrollRepositoryProvider).fetchHolidays(companyId, year);
});

const _months = [
  'Janvier',
  'Février',
  'Mars',
  'Avril',
  'Mai',
  'Juin',
  'Juillet',
  'Août',
  'Septembre',
  'Octobre',
  'Novembre',
  'Décembre',
];

const _weekdays = [
  'Lundi',
  'Mardi',
  'Mercredi',
  'Jeudi',
  'Vendredi',
  'Samedi',
  'Dimanche',
];

String _monthLabel(DateTime month) =>
    '${_months[month.month - 1]} ${month.year}';

String _days(double value) {
  final text = value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1).replaceAll('.', ',');
  return '$text j';
}

double? _parseAmount(String text) =>
    double.tryParse(text.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'));

/// Module Paye : on coche le pointage du jour, la paye du mois se calcule
/// toute seule (jours × prix unitaire + partie fixe − acomptes et avances).
class PayePage extends ConsumerStatefulWidget {
  const PayePage({super.key});

  @override
  ConsumerState<PayePage> createState() => _PayePageState();
}

class _PayePageState extends ConsumerState<PayePage> {
  late DateTime _day = _today();
  late DateTime _month = DateTime(_day.year, _day.month);

  /// Pointages cochés à l'instant, affichés sans attendre le serveur
  /// (clé : personne|jour).
  final Map<String, double> _local = {};

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  void _snack(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  void _reload() {
    ref.invalidate(payWorkersProvider);
    ref.invalidate(payMonthProvider);
    ref.invalidate(payHolidaysProvider);
  }

  /// Exécute une écriture puis relit les données ; false en cas d'échec.
  Future<bool> _write(Future<void> Function(String companyId) action) async {
    try {
      final companyId = await ref.read(_payCompanyId.future);
      if (companyId == null) {
        throw StateError('Profil introuvable');
      }
      await action(companyId);
      _reload();
      return true;
    } catch (error) {
      _snack('Enregistrement impossible : $error');
      return false;
    }
  }

  Future<void> _setAttendance(List<String> workerIds, double value) async {
    final day = _day;
    final keys = [for (final id in workerIds) '$id|${payDayKey(day)}'];
    setState(() {
      for (final key in keys) {
        _local[key] = value;
      }
    });
    final ok = await _write(
        (companyId) => ref.read(payrollRepositoryProvider).setAttendance(
              companyId: companyId,
              workerIds: workerIds,
              day: day,
              value: value,
            ));
    if (!ok && mounted) {
      setState(() => keys.forEach(_local.remove));
    }
  }

  @override
  Widget build(BuildContext context) {
    final workersAsync = ref.watch(payWorkersProvider);
    final canEdit =
        ref.watch(moduleLevelProvider('paye')) == PermissionLevel.edit;

    return DefaultTabController(
      length: 5,
      child: ProjectModuleScaffold(
        appBar: AppBar(
          title: const Text('Paye'),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(icon: Icon(Icons.fact_check_outlined), text: 'Pointage'),
              Tab(icon: Icon(Icons.payments_outlined), text: 'Paye du mois'),
              Tab(icon: Icon(Icons.savings_outlined), text: 'Acomptes'),
              Tab(icon: Icon(Icons.groups_outlined), text: 'Personnel'),
              Tab(icon: Icon(Icons.celebration_outlined), text: 'Jours fériés'),
            ],
          ),
        ),
        body: workersAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                '$error'.contains('payroll_')
                    ? 'Le module Paye n’est pas encore activé dans la base '
                        '(script SQL 2026_paye.sql).'
                    : 'Paye indisponible : $error',
                textAlign: TextAlign.center,
              ),
            ),
          ),
          data: (workers) => TabBarView(children: [
            _buildPointage(workers, canEdit),
            _buildRecap(workers),
            _buildAdvances(workers, canEdit),
            _buildWorkers(workers, canEdit),
            _buildHolidays(canEdit),
          ]),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ Pointage

  Widget _buildPointage(List<PayWorker> workers, bool canEdit) {
    final month = DateTime(_day.year, _day.month);
    final data = ref.watch(payMonthProvider(month)).value;
    final dayKey = payDayKey(_day);
    final active = workers.where((w) => w.isActive).toList();
    final holiday =
        data?.holidays.where((h) => payDayKey(h.day) == dayKey).firstOrNull;

    double valueOf(PayWorker w) =>
        _local['${w.id}|$dayKey'] ??
        data?.attendance
            .where((a) => a.workerId == w.id && payDayKey(a.day) == dayKey)
            .firstOrNull
            ?.value ??
        0;
    double monthDays(PayWorker w) {
      var total = 0.0;
      final seen = <String>{};
      for (final a in data?.attendance ?? const <PayAttendance>[]) {
        if (a.workerId == w.id) {
          final key = '${w.id}|${payDayKey(a.day)}';
          seen.add(key);
          total += _local[key] ?? a.value;
        }
      }
      for (final e in _local.entries) {
        if (e.key.startsWith('${w.id}|${dayKey.substring(0, 7)}') &&
            !seen.contains(e.key)) {
          total += e.value;
        }
      }
      return total;
    }

    final present = active.where((w) => valueOf(w) > 0).length;
    final cost =
        active.fold<double>(0, (sum, w) => sum + valueOf(w) * w.dailyRate);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        PremiumSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(children: [
            IconButton(
              tooltip: 'Jour précédent',
              onPressed: () =>
                  setState(() => _day = _day.subtract(const Duration(days: 1))),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _day,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null && mounted) {
                    setState(() => _day = picked);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(children: [
                    Text(
                      '${_weekdays[_day.weekday - 1]} ${formatDay(_day)}',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      _day == _today() ? 'Aujourd’hui' : 'Toucher pour choisir',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ]),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Jour suivant',
              onPressed: () =>
                  setState(() => _day = _day.add(const Duration(days: 1))),
              icon: const Icon(Icons.chevron_right),
            ),
          ]),
        ),
        if (holiday != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              const Icon(Icons.celebration_outlined, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Jour férié : ${holiday.label}'
                  '${holiday.isPaid ? ' (payé sans pointage)' : ' (non payé)'}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ]),
          ),
        const SizedBox(height: 12),
        if (active.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Ajoutez d’abord vos ouvriers dans l’onglet « Personnel ».',
              textAlign: TextAlign.center,
            ),
          )
        else ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '$present présent(s) sur ${active.length} · '
                '${formatAmount(cost)} pour la journée',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (canEdit)
                TextButton.icon(
                  onPressed: () => _setAttendance(
                    [for (final w in active) w.id],
                    present == active.length ? 0 : 1,
                  ),
                  icon: Icon(present == active.length
                      ? Icons.remove_done
                      : Icons.done_all),
                  label: Text(present == active.length
                      ? 'Tout décocher'
                      : 'Tout cocher'),
                ),
            ],
          ),
          const SizedBox(height: 4),
          PremiumSurfaceCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              for (final w in active)
                _AttendanceTile(
                  key: ValueKey(w.id),
                  worker: w,
                  value: valueOf(w),
                  monthDays: monthDays(w),
                  enabled: canEdit,
                  onChanged: (value) => _setAttendance([w.id], value),
                ),
            ]),
          ),
        ],
      ],
    );
  }

  // --------------------------------------------------------- Paye du mois

  Widget _monthBar() => PremiumSurfaceCard(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(children: [
          IconButton(
            tooltip: 'Mois précédent',
            onPressed: () => setState(
                () => _month = DateTime(_month.year, _month.month - 1)),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Text(
              _monthLabel(_month),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
          IconButton(
            tooltip: 'Mois suivant',
            onPressed: () => setState(
                () => _month = DateTime(_month.year, _month.month + 1)),
            icon: const Icon(Icons.chevron_right),
          ),
        ]),
      );

  Widget _buildRecap(List<PayWorker> workers) {
    final dataAsync = ref.watch(payMonthProvider(_month));
    final data = dataAsync.value;
    final colors = context.palette;
    final lines =
        data == null ? const <PayLine>[] : computePayroll(workers, data);
    double sum(double Function(PayLine) f) =>
        lines.fold<double>(0, (total, l) => total + f(l));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _monthBar(),
        const SizedBox(height: 12),
        if (data == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (lines.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('Aucune personne à payer ce mois-ci.',
                textAlign: TextAlign.center),
          )
        else ...[
          PremiumSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Récapitulatif · ${_monthLabel(_month)}',
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                _AmountRow('Jours pointés', _days(sum((l) => l.daysWorked))),
                _AmountRow('Salaires (jours + fixe)',
                    formatAmount(sum((l) => l.gross))),
                _AmountRow('Acomptes et avances',
                    '− ${formatAmount(sum((l) => l.deductions))}'),
                const Divider(height: 16),
                _AmountRow(
                  'Net à payer',
                  formatAmount(sum((l) => l.net)),
                  strong: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: PremiumSurfaceCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(
                          line.worker.fullName,
                          style: const TextStyle(
                              fontSize: 15.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                      Text(
                        formatAmount(line.net),
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w900,
                          color: line.net < 0 ? colors.danger : null,
                        ),
                      ),
                    ]),
                    if (line.worker.jobTitle.isNotEmpty)
                      Text(line.worker.jobTitle,
                          style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 6),
                    _AmountRow(
                      '${_days(line.daysWorked)}'
                      '${line.paidHolidays > 0 ? ' + ${line.paidHolidays} férié(s)' : ''}'
                      ' × ${formatAmount(line.worker.dailyRate)}',
                      formatAmount(line.dailyPart),
                    ),
                    if (line.fixedPart > 0)
                      _AmountRow('Partie fixe', formatAmount(line.fixedPart)),
                    if (line.acomptes > 0)
                      _AmountRow(
                          'Acomptes', '− ${formatAmount(line.acomptes)}'),
                    if (line.avances > 0)
                      _AmountRow('Avances', '− ${formatAmount(line.avances)}'),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  // ------------------------------------------------- Acomptes et avances

  Widget _buildAdvances(List<PayWorker> workers, bool canEdit) {
    final data = ref.watch(payMonthProvider(_month)).value;
    final names = {for (final w in workers) w.id: w.fullName};
    final advances = data?.advances ?? const <PayAdvance>[];
    final total = advances.fold<double>(0, (sum, a) => sum + a.amount);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _monthBar(),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: Text(
              '${advances.length} versement(s) · ${formatAmount(total)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          if (canEdit)
            FilledButton.icon(
              // Sans personne enregistrée, la fenêtre propose « Nouvelle
              // personne… ».
              onPressed: () => _editAdvance(workers),
              icon: const Icon(Icons.add),
              label: const Text('Acompte / avance'),
            ),
        ]),
        const SizedBox(height: 8),
        if (data == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (advances.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('Aucun acompte ni avance ce mois-ci.',
                textAlign: TextAlign.center),
          )
        else
          PremiumSurfaceCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              for (final a in advances)
                ListTile(
                  leading: Icon(a.isAvance
                      ? Icons.account_balance_wallet_outlined
                      : Icons.savings_outlined),
                  title: Text(names[a.workerId] ?? 'Personne supprimée'),
                  subtitle: Text([
                    a.kindLabel,
                    formatDay(a.day),
                    if (a.note.isNotEmpty) a.note,
                  ].join(' · ')),
                  trailing: Text(
                    formatAmount(a.amount),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  onTap:
                      canEdit ? () => _editAdvance(workers, advance: a) : null,
                ),
            ]),
          ),
      ],
    );
  }

  Future<void> _editAdvance(List<PayWorker> workers,
      {PayAdvance? advance}) async {
    final inMonth =
        _today().year == _month.year && _today().month == _month.month;
    final result = await showModalBottomSheet<_AdvanceResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AdvanceSheet(
        workers: workers,
        advance: advance,
        initialDay: inMonth ? _today() : _month,
        onCreateWorker: () => _editWorker(null),
      ),
    );
    if (result == null) {
      return;
    }
    final repo = ref.read(payrollRepositoryProvider);
    if (result.delete) {
      await _write((_) => repo.deleteAdvance(advance!.id));
      return;
    }
    await _write((companyId) => repo.saveAdvance(
          companyId: companyId,
          id: advance?.id,
          workerId: result.workerId!,
          day: result.day!,
          amount: result.amount!,
          kind: result.kind!,
          note: result.note!,
        ));
  }

  // ----------------------------------------------------------- Personnel

  Widget _buildWorkers(List<PayWorker> workers, bool canEdit) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(children: [
          Expanded(
            child: Text(
              '${workers.where((w) => w.isActive).length} personne(s) '
              'active(s) sur ${workers.length}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          if (canEdit)
            FilledButton.icon(
              onPressed: () => _editWorker(null),
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: const Text('Ajouter'),
            ),
        ]),
        const SizedBox(height: 8),
        if (workers.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Aucune personne. Ajoutez vos ouvriers avec leur prix par jour.',
              textAlign: TextAlign.center,
            ),
          )
        else
          PremiumSurfaceCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              for (final w in workers)
                ListTile(
                  leading: Icon(w.isActive
                      ? Icons.person_outline
                      : Icons.person_off_outlined),
                  title: Text(
                    w.fullName,
                    style: TextStyle(
                      color:
                          w.isActive ? null : Theme.of(context).disabledColor,
                    ),
                  ),
                  subtitle: Text([
                    if (w.jobTitle.isNotEmpty) w.jobTitle,
                    '${formatAmount(w.dailyRate)} / jour',
                    if (w.fixedSalary > 0)
                      'fixe ${formatAmount(w.fixedSalary)} / mois',
                    if (!w.isActive) 'inactif',
                  ].join(' · ')),
                  trailing: canEdit ? const Icon(Icons.edit_outlined) : null,
                  onTap: canEdit ? () => _editWorker(w) : null,
                ),
            ]),
          ),
      ],
    );
  }

  /// Fiche d'une personne (création si [worker] est null). Renvoie la
  /// personne enregistrée, ou null (annulation, suppression, erreur).
  Future<PayWorker?> _editWorker(PayWorker? worker) async {
    final result = await showModalBottomSheet<_WorkerResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _WorkerSheet(worker: worker),
    );
    if (result == null) {
      return null;
    }
    final repo = ref.read(payrollRepositoryProvider);
    if (result.delete) {
      await _write((_) => repo.deleteWorker(worker!.id));
      return null;
    }
    PayWorker? saved;
    await _write((companyId) async {
      final draft = PayWorker(
        id: worker?.id ?? '',
        companyId: companyId,
        fullName: result.fullName!,
        jobTitle: result.jobTitle!,
        dailyRate: result.dailyRate!,
        fixedSalary: result.fixedSalary!,
        isActive: result.isActive!,
      );
      final id = await repo.saveWorker(draft);
      saved = PayWorker(
        id: id,
        companyId: companyId,
        fullName: draft.fullName,
        jobTitle: draft.jobTitle,
        dailyRate: draft.dailyRate,
        fixedSalary: draft.fixedSalary,
        isActive: draft.isActive,
      );
    });
    return saved;
  }

  // -------------------------------------------------------- Jours fériés

  Widget _buildHolidays(bool canEdit) {
    final year = _month.year;
    final holidays = ref.watch(payHolidaysProvider(year)).value;
    final known = {
      for (final h in holidays ?? const <PayHoliday>[]) payDayKey(h.day)
    };
    final missing = algerianFixedHolidays(year)
        .where((h) => !known.contains(payDayKey(h.day)))
        .toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        PremiumSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(children: [
            IconButton(
              tooltip: 'Année précédente',
              onPressed: () => setState(
                  () => _month = DateTime(_month.year - 1, _month.month)),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                'Jours fériés $year',
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
            IconButton(
              tooltip: 'Année suivante',
              onPressed: () => setState(
                  () => _month = DateTime(_month.year + 1, _month.month)),
              icon: const Icon(Icons.chevron_right),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        if (canEdit)
          Wrap(spacing: 8, runSpacing: 4, children: [
            FilledButton.icon(
              onPressed: () => _editHoliday(null),
              icon: const Icon(Icons.add),
              label: const Text('Jour férié'),
            ),
            if (holidays != null && missing.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => _write((companyId) async {
                  final repo = ref.read(payrollRepositoryProvider);
                  for (final h in missing) {
                    await repo.saveHoliday(
                      companyId: companyId,
                      day: h.day,
                      label: h.label,
                      isPaid: true,
                    );
                  }
                }),
                icon: const Icon(Icons.flag_outlined),
                label: Text('Ajouter les fêtes nationales $year'),
              ),
          ]),
        const SizedBox(height: 8),
        if (holidays == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (holidays.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Aucun jour férié enregistré pour cette année. Les fêtes '
              'religieuses (Aïd…) changent chaque année : ajoutez-les à la '
              'main.',
              textAlign: TextAlign.center,
            ),
          )
        else
          PremiumSurfaceCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              for (final h in holidays)
                ListTile(
                  leading: const Icon(Icons.celebration_outlined),
                  title: Text(h.label.isEmpty ? 'Jour férié' : h.label),
                  subtitle: Text(
                    '${_weekdays[h.day.weekday - 1]} ${formatDay(h.day)} · '
                    '${h.isPaid ? 'payé' : 'non payé'}',
                  ),
                  trailing: canEdit ? const Icon(Icons.edit_outlined) : null,
                  onTap: canEdit ? () => _editHoliday(h) : null,
                ),
            ]),
          ),
      ],
    );
  }

  Future<void> _editHoliday(PayHoliday? holiday) async {
    final result = await showModalBottomSheet<_HolidayResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _HolidaySheet(
        holiday: holiday,
        initialDay:
            _today().year == _month.year ? _today() : DateTime(_month.year),
      ),
    );
    if (result == null) {
      return;
    }
    final repo = ref.read(payrollRepositoryProvider);
    if (result.delete) {
      await _write((_) => repo.deleteHoliday(holiday!.id));
      return;
    }
    await _write((companyId) => repo.saveHoliday(
          companyId: companyId,
          id: holiday?.id,
          day: result.day!,
          label: result.label!,
          isPaid: result.isPaid!,
        ));
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow(this.label, this.value, {this.strong = false});

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: strong ? FontWeight.w900 : FontWeight.w500,
      fontSize: strong ? 16 : null,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        Expanded(child: Text(label, style: style)),
        const SizedBox(width: 8),
        Text(value, style: style),
      ]),
    );
  }
}

/// Ligne de pointage : case cochée = journée ; « ½ » = demi-journée.
class _AttendanceTile extends StatelessWidget {
  const _AttendanceTile({
    super.key,
    required this.worker,
    required this.value,
    required this.monthDays,
    required this.enabled,
    required this.onChanged,
  });

  final PayWorker worker;
  final double value;
  final double monthDays;
  final bool enabled;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final present = value > 0;
    final half = present && value < 1;
    return ListTile(
      onTap: enabled ? () => onChanged(present ? 0 : 1) : null,
      leading: Checkbox(
        value: present,
        onChanged: enabled ? (v) => onChanged(v == true ? 1 : 0) : null,
      ),
      title: Text(worker.fullName),
      subtitle: Text([
        if (worker.jobTitle.isNotEmpty) worker.jobTitle,
        '${formatAmount(worker.dailyRate)} / jour',
        '${_days(monthDays)} ce mois',
      ].join(' · ')),
      trailing: ChoiceChip(
        label: const Text('½'),
        tooltip: 'Demi-journée',
        selected: half,
        onSelected: enabled ? (_) => onChanged(half ? 1 : 0.5) : null,
      ),
    );
  }
}

// ------------------------------------------------------------- Fenêtres

Widget _sheet(BuildContext context, String title, List<Widget> children) =>
    Padding(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );

/// Boutons du bas : Supprimer (avec confirmation) et Enregistrer.
class _SheetActions extends StatefulWidget {
  const _SheetActions({
    required this.onSave,
    this.onDelete,
    this.deleteQuestion = 'Supprimer définitivement ?',
  });

  final VoidCallback onSave;
  final VoidCallback? onDelete;
  final String deleteQuestion;

  @override
  State<_SheetActions> createState() => _SheetActionsState();
}

class _SheetActionsState extends State<_SheetActions> {
  bool _confirm = false;

  @override
  Widget build(BuildContext context) {
    final danger = context.palette.danger;
    if (_confirm) {
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(widget.deleteQuestion,
              style: TextStyle(color: danger, fontWeight: FontWeight.w700)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: danger),
            onPressed: widget.onDelete,
            child: const Text('Oui, supprimer'),
          ),
          TextButton(
            onPressed: () => setState(() => _confirm = false),
            child: const Text('Non'),
          ),
        ],
      );
    }
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 8,
      runSpacing: 8,
      children: [
        if (widget.onDelete != null)
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: danger),
            onPressed: () => setState(() => _confirm = true),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Supprimer'),
          ),
        FilledButton.icon(
          onPressed: widget.onSave,
          icon: const Icon(Icons.save_outlined),
          label: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

Widget _dayButton(
  BuildContext context,
  DateTime day,
  ValueChanged<DateTime> onPicked,
) =>
    OutlinedButton.icon(
      onPressed: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: day,
          firstDate: DateTime(2020),
          lastDate: DateTime(2100),
        );
        if (picked != null) {
          onPicked(picked);
        }
      },
      icon: const Icon(Icons.event_outlined),
      label: Text('Date : ${formatDay(day)}'),
    );

class _WorkerResult {
  const _WorkerResult.delete()
      : delete = true,
        fullName = null,
        jobTitle = null,
        dailyRate = null,
        fixedSalary = null,
        isActive = null;
  const _WorkerResult.save({
    required String this.fullName,
    required String this.jobTitle,
    required double this.dailyRate,
    required double this.fixedSalary,
    required bool this.isActive,
  }) : delete = false;

  final bool delete;
  final String? fullName;
  final String? jobTitle;
  final double? dailyRate;
  final double? fixedSalary;
  final bool? isActive;
}

class _WorkerSheet extends StatefulWidget {
  const _WorkerSheet({this.worker});

  final PayWorker? worker;

  @override
  State<_WorkerSheet> createState() => _WorkerSheetState();
}

class _WorkerSheetState extends State<_WorkerSheet> {
  static String _amount(double? v) => v == null || v == 0
      ? ''
      : v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2);

  late final _name = TextEditingController(text: widget.worker?.fullName);
  late final _job = TextEditingController(text: widget.worker?.jobTitle);
  late final _rate =
      TextEditingController(text: _amount(widget.worker?.dailyRate));
  late final _fixed =
      TextEditingController(text: _amount(widget.worker?.fixedSalary));
  late bool _active = widget.worker?.isActive ?? true;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _job.dispose();
    _rate.dispose();
    _fixed.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    final rate = _rate.text.trim().isEmpty ? 0.0 : _parseAmount(_rate.text);
    final fixed = _fixed.text.trim().isEmpty ? 0.0 : _parseAmount(_fixed.text);
    if (name.isEmpty ||
        rate == null ||
        fixed == null ||
        rate < 0 ||
        fixed < 0) {
      setState(() => _error = name.isEmpty
          ? 'Indiquez le nom de la personne.'
          : 'Montant invalide : chiffres uniquement.');
      return;
    }
    Navigator.of(context).pop(_WorkerResult.save(
      fullName: name,
      jobTitle: _job.text.trim(),
      dailyRate: rate,
      fixedSalary: fixed,
      isActive: _active,
    ));
  }

  @override
  Widget build(BuildContext context) {
    const numeric = TextInputType.numberWithOptions(decimal: true);
    return _sheet(
      context,
      widget.worker == null ? 'Nouvelle personne' : 'Modifier la personne',
      [
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Nom et prénom',
            prefixIcon: Icon(Icons.person_outline),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _job,
          decoration: const InputDecoration(
            labelText: 'Poste (maçon, manœuvre…)',
            prefixIcon: Icon(Icons.construction_outlined),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _rate,
              keyboardType: numeric,
              decoration: const InputDecoration(
                labelText: 'Prix par jour (DA)',
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _fixed,
              keyboardType: numeric,
              decoration: const InputDecoration(
                labelText: 'Fixe par mois (DA)',
              ),
            ),
          ),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Actif'),
          subtitle: const Text(
              'Inactif : retiré du pointage, son historique est conservé.'),
          value: _active,
          onChanged: (v) => setState(() => _active = v),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child:
                Text(_error!, style: TextStyle(color: context.palette.danger)),
          ),
        const SizedBox(height: 8),
        _SheetActions(
          onSave: _save,
          deleteQuestion:
              'Supprimer cette personne, son pointage et ses acomptes ?',
          onDelete: widget.worker == null
              ? null
              : () => Navigator.of(context).pop(const _WorkerResult.delete()),
        ),
      ],
    );
  }
}

class _AdvanceResult {
  const _AdvanceResult.delete()
      : delete = true,
        workerId = null,
        day = null,
        amount = null,
        kind = null,
        note = null;
  const _AdvanceResult.save({
    required String this.workerId,
    required DateTime this.day,
    required double this.amount,
    required String this.kind,
    required String this.note,
  }) : delete = false;

  final bool delete;
  final String? workerId;
  final DateTime? day;
  final double? amount;
  final String? kind;
  final String? note;
}

class _AdvanceSheet extends StatefulWidget {
  const _AdvanceSheet({
    required this.workers,
    required this.initialDay,
    this.advance,
    this.onCreateWorker,
  });

  final List<PayWorker> workers;

  /// « Nouvelle personne… » : fiche personne, puis sélection.
  final Future<PayWorker?> Function()? onCreateWorker;
  final DateTime initialDay;
  final PayAdvance? advance;

  @override
  State<_AdvanceSheet> createState() => _AdvanceSheetState();
}

class _AdvanceSheetState extends State<_AdvanceSheet> {
  late String? _workerId = widget.advance?.workerId;

  /// Personnes créées depuis cette fenêtre (« Nouvelle personne… »).
  final List<PayWorker> _created = [];
  late DateTime _day = widget.advance?.day ?? widget.initialDay;
  late String _kind = widget.advance?.kind ?? 'acompte';
  late final _amount = TextEditingController(
      text: widget.advance == null
          ? ''
          : widget.advance!.amount.toStringAsFixed(0));
  late final _note = TextEditingController(text: widget.advance?.note);
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    final amount = _parseAmount(_amount.text);
    if (_workerId == null || amount == null || amount <= 0) {
      setState(() => _error = _workerId == null
          ? 'Choisissez la personne.'
          : 'Indiquez un montant supérieur à zéro.');
      return;
    }
    Navigator.of(context).pop(_AdvanceResult.save(
      workerId: _workerId!,
      day: _day,
      amount: amount,
      kind: _kind,
      note: _note.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    // Une personne inactive reste proposée si le versement la concerne.
    final choices = [
      ...widget.workers,
      ..._created,
    ].where((w) => w.isActive || w.id == _workerId).toList();
    final onCreateWorker = widget.onCreateWorker;
    return _sheet(
      context,
      widget.advance == null ? 'Acompte ou avance' : 'Modifier le versement',
      [
        SelectWithCreate<String>(
          value: _workerId,
          createLabel: 'Nouvelle personne…',
          onCreate: onCreateWorker == null
              ? null
              : () async {
                  final worker = await onCreateWorker();
                  if (worker == null || !mounted) {
                    return null;
                  }
                  setState(() => _created.add(worker));
                  return worker.id;
                },
          decoration: const InputDecoration(
            labelText: 'Personne',
            prefixIcon: Icon(Icons.person_outline),
          ),
          items: [
            for (final w in choices)
              DropdownMenuItem(
                value: w.id,
                child: Text(w.fullName, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() => _workerId = v),
        ),
        const SizedBox(height: 12),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'acompte', label: Text('Acompte')),
            ButtonSegment(value: 'avance', label: Text('Avance')),
          ],
          selected: {_kind},
          onSelectionChanged: (s) => setState(() => _kind = s.first),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Montant (DA)',
            prefixIcon: Icon(Icons.payments_outlined),
          ),
        ),
        const SizedBox(height: 12),
        _dayButton(context, _day, (d) => setState(() => _day = d)),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          decoration: const InputDecoration(
            labelText: 'Remarque (facultatif)',
            prefixIcon: Icon(Icons.notes_outlined),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child:
                Text(_error!, style: TextStyle(color: context.palette.danger)),
          ),
        const SizedBox(height: 16),
        _SheetActions(
          onSave: _save,
          deleteQuestion: 'Supprimer ce versement ?',
          onDelete: widget.advance == null
              ? null
              : () => Navigator.of(context).pop(const _AdvanceResult.delete()),
        ),
      ],
    );
  }
}

class _HolidayResult {
  const _HolidayResult.delete()
      : delete = true,
        day = null,
        label = null,
        isPaid = null;
  const _HolidayResult.save({
    required DateTime this.day,
    required String this.label,
    required bool this.isPaid,
  }) : delete = false;

  final bool delete;
  final DateTime? day;
  final String? label;
  final bool? isPaid;
}

class _HolidaySheet extends StatefulWidget {
  const _HolidaySheet({required this.initialDay, this.holiday});

  final DateTime initialDay;
  final PayHoliday? holiday;

  @override
  State<_HolidaySheet> createState() => _HolidaySheetState();
}

class _HolidaySheetState extends State<_HolidaySheet> {
  late DateTime _day = widget.holiday?.day ?? widget.initialDay;
  late bool _paid = widget.holiday?.isPaid ?? true;
  late final _label = TextEditingController(text: widget.holiday?.label);

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _sheet(
      context,
      widget.holiday == null ? 'Nouveau jour férié' : 'Modifier le jour férié',
      [
        TextField(
          controller: _label,
          decoration: const InputDecoration(
            labelText: 'Nom (Aïd el-Fitr, 1er Mai…)',
            prefixIcon: Icon(Icons.celebration_outlined),
          ),
        ),
        const SizedBox(height: 12),
        _dayButton(context, _day, (d) => setState(() => _day = d)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Jour payé'),
          subtitle: const Text(
              'Compté comme une journée pour chaque personne pointée au '
              'moins une fois dans le mois.'),
          value: _paid,
          onChanged: (v) => setState(() => _paid = v),
        ),
        const SizedBox(height: 8),
        _SheetActions(
          onSave: () => Navigator.of(context).pop(_HolidayResult.save(
            day: _day,
            label: _label.text.trim(),
            isPaid: _paid,
          )),
          deleteQuestion: 'Supprimer ce jour férié ?',
          onDelete: widget.holiday == null
              ? null
              : () => Navigator.of(context).pop(const _HolidayResult.delete()),
        ),
      ],
    );
  }
}
