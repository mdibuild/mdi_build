// Budget et rentabilité d'un chantier (logique pure) : ce qui est prévu
// (budget, devis signés), ce qui est dépensé (achats) et ce qui est facturé
// et encaissé (factures, situations de travaux).

import '../../../core/models/payment.dart';
import '../../../core/models/project.dart';
import '../../../core/models/project_invoice.dart';
import '../../../core/models/project_quote.dart';
import '../../../core/models/purchase.dart';
import '../../../core/models/purchase_item.dart';
import '../../../core/models/quote_line_item.dart';
import '../../../core/models/work_situation.dart';
import '../../reports/domain/report_builder.dart' show quoteHt;

/// Achats en cours de circuit (pas encore commandés).
const pendingPurchaseStatuses = {'brouillon', 'dg_valide', 'en_traitement'};

/// Achats engagés (commandés, livrés, puis archivés).
const committedPurchaseStatuses = {'commande', 'livre', 'archive'};

class ProjectBudget {
  ProjectBudget({
    required this.project,
    required List<ProjectQuote> quotes,
    required Map<String, List<QuoteLineItem>> quoteItems,
    required List<Purchase> purchases,
    required Map<String, List<PurchaseItem>> purchaseItems,
    required List<ProjectInvoice> invoices,
    required Map<String, List<InvoiceLineItem>> invoiceItems,
    required List<WorkSituation> situations,
    required Map<String, List<SituationLine>> situationLines,
    List<Payment> payments = const [],
  }) {
    for (final q in quotes) {
      final ht = quoteHt(q, quoteItems[q.id] ?? const []) ?? 0;
      if (q.status == 'signe') {
        marketHt += ht;
        signedQuotes++;
      } else if (q.status != 'annule' && q.status != 'archive') {
        unsignedHt += ht;
      }
    }
    for (final p in purchases) {
      final total = (purchaseItems[p.id] ?? const [])
          .fold<double>(0, (s, i) => s + i.total);
      if (committedPurchaseStatuses.contains(p.status)) {
        committed += total;
      } else if (pendingPurchaseStatuses.contains(p.status)) {
        pending += total;
      }
    }
    for (final i in invoices) {
      if (i.status == 'brouillon' || i.status == 'annulee') {
        continue;
      }
      final t = InvoiceTotals(
          invoiceItems[i.id] ?? const [], i.taxRate, i.amountPaid,
          globalDiscountPercent: i.discountPercent);
      billed += t.ttc;
      collected += i.amountPaid;
    }
    // Avances sur devis et paiements sans pièce : les encaissements d'une
    // facture ou d'une situation sont déjà dans son « déjà réglé ».
    for (final p in payments) {
      if (!p.settlesDocument) {
        collected += p.amount;
        advances += p.amount;
      }
    }
    // Avancement : dernière situation de chaque marché.
    final lastByQuote = <String, WorkSituation>{};
    for (final s in situations) {
      if (!s.isDraft) {
        final t = SituationTotals(situationLines[s.id] ?? const [], s);
        billed += t.net;
        collected += s.amountPaid;
        retentions += t.retention;
      }
      final last = lastByQuote[s.quoteId];
      if (last == null || s.number > last.number) {
        lastByQuote[s.quoteId] = s;
      }
    }
    var done = 0.0, total = 0.0;
    for (final s in lastByQuote.values) {
      final t = SituationTotals(situationLines[s.id] ?? const [], s);
      done += t.cumulativeHt;
      total += t.marketHt;
    }
    progressPercent = total > 0
        ? done / total * 100
        : (project.progress <= 1 ? project.progress * 100 : project.progress);
    progressFromSituations = total > 0;
  }

  final Project project;

  /// Budget saisi sur la fiche du projet.
  double get budget => project.budgetInitial;

  /// Devis signés HT (le chiffre d'affaires du chantier).
  double marketHt = 0;
  int signedQuotes = 0;

  /// Devis en attente de signature HT.
  double unsignedHt = 0;

  /// Achats commandés ou livrés HT.
  double committed = 0;

  /// Achats en cours (besoin émis, validé, en traitement).
  double pending = 0;

  /// Factures émises TTC + situations validées (net à payer).
  double billed = 0;
  double collected = 0;

  /// Avances sur devis et paiements sans pièce (compris dans [collected]).
  double advances = 0;

  /// Retenues de garantie des situations (à récupérer en fin de chantier).
  double retentions = 0;

  /// Avancement (0 à 100) : situations s'il y en a, sinon fiche projet.
  double progressPercent = 0;
  bool progressFromSituations = false;

  double get toCollect => (billed - collected).clamp(0, double.infinity);

  /// Au moins un devis signé : sans marché, la marge n'a pas de sens.
  bool get hasMarket => marketHt > 0;

  /// Marge brute : marché signé − achats engagés.
  double get margin => marketHt - committed;

  /// Marge en % du marché (null sans marché signé).
  double? get marginPercent => marketHt > 0 ? margin / marketHt * 100 : null;

  /// Marge si tous les achats en cours sont commandés.
  double get projectedMargin => marketHt - committed - pending;

  /// Référence des dépenses : le budget saisi, sinon le marché signé.
  double get spendingReference => budget > 0 ? budget : marketHt;

  /// Part du budget consommée par les achats engagés (0 à …).
  double? get budgetUsedPercent =>
      spendingReference > 0 ? committed / spendingReference * 100 : null;

  /// Les achats (engagés + en cours) dépassent le budget.
  bool get overBudget =>
      spendingReference > 0 && committed + pending > spendingReference + 0.005;

  /// Marge faible (moins de 10 % du marché) ou négative.
  bool get lowMargin => marginPercent != null && marginPercent! < 10;

  /// Les dépenses avancent plus vite que les travaux (10 points d'écart).
  bool get spendingAhead {
    final used = budgetUsedPercent;
    return used != null && used > progressPercent + 10;
  }
}

/// Totaux de plusieurs chantiers.
class BudgetTotals {
  BudgetTotals(List<ProjectBudget> list) {
    for (final b in list) {
      marketHt += b.marketHt;
      committed += b.committed;
      pending += b.pending;
      billed += b.billed;
      collected += b.collected;
      if (b.hasMarket) {
        _marginOfMarkets += b.margin;
      }
    }
  }

  double marketHt = 0;
  double committed = 0;
  double pending = 0;
  double billed = 0;
  double collected = 0;
  double _marginOfMarkets = 0;

  /// Au moins un chantier a un devis signé.
  bool get hasMarket => marketHt > 0;

  /// Marge brute des chantiers qui ont un devis signé (les achats des
  /// chantiers sans marché ne la faussent pas).
  double get margin => _marginOfMarkets;
  double? get marginPercent => marketHt > 0 ? margin / marketHt * 100 : null;
  double get toCollect => (billed - collected).clamp(0, double.infinity);
}
