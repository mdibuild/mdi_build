import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/payment.dart';
import '../../../core/services/supabase_service.dart';

/// Encaissements (table payments). Le « déjà réglé » et l'état de la
/// facture ou de la situation réglée sont tenus à jour par la base.
class PaymentsRepository {
  PaymentsRepository({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;
  SupabaseClient get _db => _client ?? SupabaseService.client;

  static const _table = 'payments';

  /// Lecture minimale : échoue si la table n'existe pas encore.
  Future<void> probe() async {
    await _db.from(_table).select('id').limit(1);
  }

  Future<List<Payment>> fetchByProject(String projectId) async {
    final rows = await _db
        .from(_table)
        .select()
        .eq('project_id', projectId)
        .order('payment_date', ascending: false)
        .order('created_at', ascending: false);
    return [for (final r in rows) Payment.fromMap(r)];
  }

  /// Encaissements d'une facture ou d'une situation.
  Future<List<Payment>> fetchForDocument({
    String? invoiceId,
    String? situationId,
  }) async {
    if (invoiceId == null && situationId == null) {
      return const [];
    }
    final rows = await _db
        .from(_table)
        .select()
        .eq(invoiceId != null ? 'invoice_id' : 'situation_id',
            invoiceId ?? situationId!)
        .order('payment_date')
        .order('created_at');
    return [for (final r in rows) Payment.fromMap(r)];
  }

  /// Numéro suivant pour l'entreprise et l'année.
  Future<String> nextNumber(String companyId, int year) async {
    final rows = await _db
        .from(_table)
        .select('number')
        .eq('company_id', companyId)
        .like('number', 'REC-$year-%');
    return nextReceiptNumber(
      [for (final r in rows) r['number'].toString()],
      year,
    );
  }

  /// Crée l'encaissement avec le numéro suivant ; si un collègue vient de
  /// prendre ce numéro, un nouveau est calculé (3 essais).
  Future<Payment> create(Payment payment) async {
    for (var attempt = 0;; attempt++) {
      final numbered = payment.copyWith(
        number: await nextNumber(payment.companyId, payment.date.year),
      );
      try {
        final row =
            await _db.from(_table).insert(numbered.toMap()).select().single();
        return Payment.fromMap(row);
      } on PostgrestException catch (error) {
        if (error.code != '23505' || attempt == 2) {
          rethrow;
        }
      }
    }
  }

  Future<Payment> update(Payment payment) async {
    final row = await _db
        .from(_table)
        .update(payment.toMap())
        .eq('id', payment.id)
        .select()
        .single();
    return Payment.fromMap(row);
  }

  Future<void> delete(String id) async {
    await _db.from(_table).delete().eq('id', id);
  }
}
