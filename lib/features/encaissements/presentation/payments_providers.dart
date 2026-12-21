import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/payment.dart';
import '../../../core/providers/missing_table.dart';
import '../../../core/providers/module_refresh_provider.dart';
import '../../factures/presentation/providers/invoices_providers.dart';
import '../../projects/presentation/providers/project_scope_provider.dart';
import '../../reports/domain/report_builder.dart' show quoteHt, quoteTaxRate;
import '../../reports/presentation/report_providers.dart';
import '../../situations/presentation/situations_providers.dart';
import '../data/payments_repository.dart';

final paymentsRepositoryProvider =
    Provider<PaymentsRepository>((ref) => PaymentsRepository());

/// Le script SQL des encaissements est appliqué. Sinon, factures et
/// situations gardent la saisie manuelle du montant réglé.
final paymentsModuleActiveProvider = FutureProvider<bool>((ref) async {
  try {
    await ref.read(paymentsRepositoryProvider).probe();
    return true;
  } catch (error) {
    if (isMissingTableError(error)) {
      return false;
    }
    // Autre souci (réseau…) : on suppose le module installé.
    return true;
  }
}, retry: (_, __) => null);

/// Encaissements d'un chantier, du plus récent au plus ancien.
final projectPaymentsProvider =
    FutureProvider.family<List<Payment>, String>((ref, projectId) async {
  ref.watch(moduleRefreshRevisionProvider);
  return ref.read(paymentsRepositoryProvider).fetchByProject(projectId);
}, retry: retryUnlessMissingTable);

/// Encaissements du chantier sélectionné, ou de tous les projets.
final scopedPaymentsProvider = FutureProvider<List<Payment>>((ref) async {
  final projects = await ref.watch(scopedProjectsProvider.future);
  final lists = await Future.wait([
    for (final p in projects) ref.watch(projectPaymentsProvider(p.id).future),
  ]);
  return [for (final l in lists) ...l]
    ..sort((a, b) => Payment.chronological(b, a));
}, retry: retryUnlessMissingTable);

typedef DocumentKey = ({String? invoiceId, String? situationId});

/// Encaissements d'une facture ou d'une situation (du premier au dernier).
final documentPaymentsProvider =
    FutureProvider.family<List<Payment>, DocumentKey>((ref, key) async {
  ref.watch(moduleRefreshRevisionProvider);
  return ref.read(paymentsRepositoryProvider).fetchForDocument(
        invoiceId: key.invoiceId,
        situationId: key.situationId,
      );
}, retry: retryUnlessMissingTable);

/// Pièce qu'un encaissement peut régler (facture, situation) ou devis
/// dont il est une avance.
class PaymentTarget {
  const PaymentTarget({
    required this.kind,
    required this.id,
    required this.projectId,
    required this.label,
    required this.total,
    required this.paid,
    required this.date,
    required this.open,
    this.clientId,
  });

  final PaymentTargetKind kind;
  final String id;
  final String projectId;

  /// « Facture FAC-2026-003 — Gros œuvre ».
  final String label;

  /// Montant de la pièce : TTC (facture, devis) ou net à payer (situation).
  final double total;

  /// Déjà réglé (facture, situation).
  final double paid;
  final DateTime date;

  /// Pièce qu'on peut encore régler (émise, validée…).
  final bool open;
  final String? clientId;

  double get remaining {
    final r = total - paid;
    return r < 0.005 ? 0 : r;
  }

  /// Objet imprimé sur le reçu.
  String get purpose => switch (kind) {
        PaymentTargetKind.invoice => 'Règlement de la $label',
        PaymentTargetKind.situation => 'Règlement de la $label',
        PaymentTargetKind.quote => 'Avance sur le $label',
        PaymentTargetKind.none => label,
      };
}

/// Factures, situations et devis d'un chantier, pour les encaissements.
class PaymentTargets {
  const PaymentTargets({
    this.invoices = const [],
    this.situations = const [],
    this.quotes = const [],
  });

  final List<PaymentTarget> invoices;
  final List<PaymentTarget> situations;
  final List<PaymentTarget> quotes;

  List<PaymentTarget> of(PaymentTargetKind kind) => switch (kind) {
        PaymentTargetKind.invoice => invoices,
        PaymentTargetKind.situation => situations,
        PaymentTargetKind.quote => quotes,
        PaymentTargetKind.none => const [],
      };

  /// Pièce réglée par [p] (null : aucune, ou pièce supprimée).
  PaymentTarget? targetOf(Payment p) {
    final (list, id) = switch (p.targetKind) {
      PaymentTargetKind.invoice => (invoices, p.invoiceId),
      PaymentTargetKind.situation => (situations, p.situationId),
      PaymentTargetKind.quote => (quotes, p.quoteId),
      PaymentTargetKind.none => (const <PaymentTarget>[], null),
    };
    return list.where((t) => t.id == id).firstOrNull;
  }

  /// Factures et situations ouvertes qui restent à encaisser.
  List<PaymentTarget> get toCollect => [
        for (final t in [...invoices, ...situations])
          if (t.open && t.remaining > 0.005) t,
      ]..sort((a, b) => a.date.compareTo(b.date));
}

final projectPaymentTargetsProvider =
    FutureProvider.family<PaymentTargets, String>((ref, projectId) async {
  final (invoices, quotes) = await (
    ref.watch(projectInvoicesProvider(projectId).future),
    ref.watch(reportQuotesProvider(projectId).future),
  ).wait;
  SituationsData situations;
  try {
    situations = await ref.watch(projectSituationsProvider(projectId).future);
  } catch (_) {
    // Situations pas encore activées dans la base.
    situations = const SituationsData([], {});
  }
  final quoteById = {for (final q in quotes.records) q.id: q};

  return PaymentTargets(
    invoices: [
      for (final i in invoices.invoices)
        PaymentTarget(
          kind: PaymentTargetKind.invoice,
          id: i.id,
          projectId: i.projectId,
          label: 'facture ${i.number}'
              '${i.title.trim().isEmpty || i.title == 'Facture' ? '' : ' — ${i.title.trim()}'}',
          total: invoices.totalsOf(i).ttc,
          paid: i.amountPaid,
          date: i.issueDate,
          open: i.status != 'brouillon' && i.status != 'annulee',
          clientId: i.clientId,
        ),
    ],
    situations: [
      for (final s in situations.situations)
        PaymentTarget(
          kind: PaymentTargetKind.situation,
          id: s.id,
          projectId: s.projectId,
          label: 'situation n° ${s.number}'
              '${quoteById[s.quoteId] == null ? '' : ' — ${quoteById[s.quoteId]!.title}'}',
          total: situations.totalsOf(s).net,
          paid: s.amountPaid,
          date: s.date,
          open: !s.isDraft,
          clientId: quoteById[s.quoteId]?.clientId,
        ),
    ],
    quotes: [
      for (final q in quotes.records)
        PaymentTarget(
          kind: PaymentTargetKind.quote,
          id: q.id,
          projectId: q.projectId,
          label: 'devis « ${q.title} »',
          total: (quoteHt(q, quotes.lines[q.id] ?? const []) ?? 0) *
              (1 + quoteTaxRate),
          paid: 0,
          date: q.createdAt,
          open: q.status != 'annule' && q.status != 'archive',
          clientId: q.clientId,
        ),
    ],
  );
});

/// Ce qui reste à encaisser sur les chantiers de la portée.
final scopedToCollectProvider =
    FutureProvider<List<PaymentTarget>>((ref) async {
  final projects = await ref.watch(scopedProjectsProvider.future);
  final all = await Future.wait([
    for (final p in projects)
      ref.watch(projectPaymentTargetsProvider(p.id).future),
  ]);
  return [for (final t in all) ...t.toCollect]
    ..sort((a, b) => a.date.compareTo(b.date));
});

/// Totaux d'une liste d'encaissements.
class PaymentTotals {
  PaymentTotals(Iterable<Payment> payments, {required DateTime today}) {
    for (final p in payments) {
      total += p.amount;
      count++;
      if (p.date.year == today.year && p.date.month == today.month) {
        thisMonth += p.amount;
      }
      byMethod.update(p.method, (v) => v + p.amount, ifAbsent: () => p.amount);
    }
  }

  double total = 0;
  double thisMonth = 0;
  int count = 0;
  final byMethod = <PaymentMethod, double>{};
}
