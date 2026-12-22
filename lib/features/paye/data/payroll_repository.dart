import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/payroll.dart';
import '../../../core/services/supabase_service.dart';

class PayrollRepository {
  final SupabaseClient _client = SupabaseService.client;

  Future<List<PayWorker>> fetchWorkers(String companyId) async {
    final rows = await _client
        .from('payroll_workers')
        .select()
        .eq('company_id', companyId)
        .order('full_name');
    return [for (final r in rows) PayWorker.fromMap(r)];
  }

  /// Crée ou met à jour une personne ; renvoie son identifiant.
  Future<String> saveWorker(PayWorker worker) async {
    if (worker.id.isEmpty) {
      final row = await _client
          .from('payroll_workers')
          .insert(worker.toMap())
          .select('id')
          .single();
      return row['id'].toString();
    }
    await _client
        .from('payroll_workers')
        .update(worker.toMap())
        .eq('id', worker.id);
    return worker.id;
  }

  /// Supprime la personne, son pointage et ses acomptes.
  Future<void> deleteWorker(String id) async {
    await _client.from('payroll_workers').delete().eq('id', id);
  }

  /// Pointage, jours fériés et retenues du mois de [month].
  Future<PayMonthData> fetchMonth(String companyId, DateTime month) async {
    final from = payDayKey(DateTime(month.year, month.month));
    final to = payDayKey(DateTime(month.year, month.month + 1, 0));
    PostgrestFilterBuilder<List<Map<String, dynamic>>> inMonth(String table) =>
        _client
            .from(table)
            .select()
            .eq('company_id', companyId)
            .gte('day', from)
            .lte('day', to);
    final results = await Future.wait([
      inMonth('payroll_attendance'),
      inMonth('payroll_holidays').order('day'),
      inMonth('payroll_advances').order('day'),
    ]);
    return PayMonthData(
      attendance: [for (final r in results[0]) PayAttendance.fromMap(r)],
      holidays: [for (final r in results[1]) PayHoliday.fromMap(r)],
      advances: [for (final r in results[2]) PayAdvance.fromMap(r)],
    );
  }

  Future<List<PayHoliday>> fetchHolidays(String companyId, int year) async {
    final rows = await _client
        .from('payroll_holidays')
        .select()
        .eq('company_id', companyId)
        .gte('day', payDayKey(DateTime(year)))
        .lte('day', payDayKey(DateTime(year, 12, 31)))
        .order('day');
    return [for (final r in rows) PayHoliday.fromMap(r)];
  }

  /// Pointe [workerIds] pour [day] ([value] 0 = absent : pointage retiré).
  Future<void> setAttendance({
    required String companyId,
    required List<String> workerIds,
    required DateTime day,
    required double value,
  }) async {
    if (workerIds.isEmpty) {
      return;
    }
    final key = payDayKey(day);
    if (value <= 0) {
      await _client
          .from('payroll_attendance')
          .delete()
          .eq('day', key)
          .inFilter('worker_id', workerIds);
      return;
    }
    await _client.from('payroll_attendance').upsert(
      [
        for (final id in workerIds)
          {
            'company_id': companyId,
            'worker_id': id,
            'day': key,
            'value': value,
          },
      ],
      onConflict: 'worker_id,day',
    );
  }

  Future<void> saveHoliday({
    required String companyId,
    String? id,
    required DateTime day,
    required String label,
    required bool isPaid,
  }) async {
    final row = {
      'company_id': companyId,
      'day': payDayKey(day),
      'label': label,
      'is_paid': isPaid,
    };
    if (id == null) {
      await _client
          .from('payroll_holidays')
          .upsert(row, onConflict: 'company_id,day');
    } else {
      await _client.from('payroll_holidays').update(row).eq('id', id);
    }
  }

  Future<void> deleteHoliday(String id) async {
    await _client.from('payroll_holidays').delete().eq('id', id);
  }

  Future<void> saveAdvance({
    required String companyId,
    String? id,
    required String workerId,
    required DateTime day,
    required double amount,
    required String kind,
    required String note,
  }) async {
    final row = {
      'company_id': companyId,
      'worker_id': workerId,
      'day': payDayKey(day),
      'amount': amount,
      'kind': kind,
      'note': note,
    };
    if (id == null) {
      await _client.from('payroll_advances').insert(row);
    } else {
      await _client.from('payroll_advances').update(row).eq('id', id);
    }
  }

  Future<void> deleteAdvance(String id) async {
    await _client.from('payroll_advances').delete().eq('id', id);
  }
}
