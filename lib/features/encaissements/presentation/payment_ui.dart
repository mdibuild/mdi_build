import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_palette_colors.dart';
import '../../../app/theme/module_colors.dart';
import '../../../core/models/payment.dart';
import '../../../core/models/role_permissions.dart';
import '../../../core/utils/formatting.dart';
import '../../../shared/presentation/premium_ui.dart';
import '../../factures/presentation/providers/invoices_providers.dart';
import '../../settings/presentation/providers/role_permissions_providers.dart';
import '../../situations/presentation/situations_providers.dart';
import 'payment_form_page.dart';
import 'payments_providers.dart';
import 'receipt_actions.dart';

IconData paymentMethodIcon(PaymentMethod m) => switch (m) {
      PaymentMethod.especes => Icons.payments_outlined,
      PaymentMethod.cheque => Icons.edit_note_outlined,
      PaymentMethod.virement => Icons.account_balance_outlined,
      PaymentMethod.versement => Icons.account_balance_wallet_outlined,
      PaymentMethod.effet => Icons.description_outlined,
      PaymentMethod.carte => Icons.credit_card_outlined,
      PaymentMethod.autre => Icons.more_horiz,
    };

/// « facture FAC-… » → « Facture FAC-… ».
String capitalizeFirst(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

/// Relit tout ce qu'un encaissement fait bouger sur un chantier.
void invalidatePaymentData(WidgetRef ref, String projectId) {
  ref.invalidate(projectPaymentsProvider(projectId));
  ref.invalidate(documentPaymentsProvider);
  ref.invalidate(projectInvoicesProvider(projectId));
  ref.invalidate(projectSituationsProvider(projectId));
}

/// L'utilisateur peut saisir des encaissements.
bool canEditPayments(WidgetRef ref) =>
    ref.watch(moduleLevelProvider('encaissements')) == PermissionLevel.edit;

/// Demande confirmation puis supprime l'encaissement.
Future<bool> confirmDeletePayment(
  BuildContext context,
  WidgetRef ref,
  Payment payment,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Supprimer le reçu ${payment.number} ?'),
      content: Text(
        '${formatAmount(payment.amount)} du ${formatDay(payment.date)}.'
        '${payment.settlesDocument ? '\nLe montant sera retiré du « déjà réglé » de la pièce.' : ''}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Supprimer'),
        ),
      ],
    ),
  );
  if (ok != true) {
    return false;
  }
  try {
    await ref.read(paymentsRepositoryProvider).delete(payment.id);
    invalidatePaymentData(ref, payment.projectId);
    return true;
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Suppression impossible : $error')));
    }
    return false;
  }
}

/// Un encaissement : montant, date, mode, objet, et ses actions (reçu,
/// modifier, supprimer).
class PaymentTile extends ConsumerWidget {
  const PaymentTile({
    super.key,
    required this.payment,
    this.subtitle,
  });

  final Payment payment;

  /// Objet (pièce réglée), chantier…
  final String? subtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.palette;
    final canEdit = canEditPayments(ref);
    final p = payment;
    final details = [
      formatDay(p.date),
      p.method.label,
      if (p.reference.trim().isNotEmpty) p.reference.trim(),
      if (p.payerName.trim().isNotEmpty) p.payerName.trim(),
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => printOrShareReceipt(context, ref, p, share: false),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor:
                      colors.tint(ModuleColors.encaissements, 0.18),
                  child: Icon(paymentMethodIcon(p.method),
                      size: 18, color: ModuleColors.encaissements),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                          child: Text(
                            formatAmount(p.amount),
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 15.5,
                              color: colors.title,
                            ),
                          ),
                        ),
                        Text(
                          p.number,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: colors.textSoft,
                          ),
                        ),
                      ]),
                      if (subtitle != null && subtitle!.isNotEmpty)
                        Text(
                          subtitle!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: colors.text),
                        ),
                      Text(
                        details,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style:
                            TextStyle(fontSize: 12.5, color: colors.textSoft),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Actions',
                  onSelected: (action) async {
                    switch (action) {
                      case 'print':
                        await printOrShareReceipt(context, ref, p,
                            share: false);
                      case 'share':
                        await printOrShareReceipt(context, ref, p, share: true);
                      case 'edit':
                        await openPaymentForm(context, payment: p);
                      case 'delete':
                        await confirmDeletePayment(context, ref, p);
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'print',
                      child: ListTile(
                        leading: Icon(Icons.print_outlined),
                        title: Text('Imprimer le reçu'),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'share',
                      child: ListTile(
                        leading: Icon(Icons.send_outlined),
                        title: Text('Envoyer le reçu au client'),
                      ),
                    ),
                    if (canEdit) ...[
                      const PopupMenuItem(
                        value: 'edit',
                        child: ListTile(
                          leading: Icon(Icons.edit_outlined),
                          title: Text('Modifier'),
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: ListTile(
                          leading: Icon(Icons.delete_outline),
                          title: Text('Supprimer'),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Encaissements d'une facture ou d'une situation, avec le bouton
/// « Encaisser » (fiche facture, fiche situation).
class DocumentPaymentsCard extends ConsumerWidget {
  const DocumentPaymentsCard({
    super.key,
    required this.projectId,
    required this.kind,
    required this.documentId,
    required this.total,
    required this.paid,
    required this.open,
    this.onChanged,
  });

  final String projectId;
  final PaymentTargetKind kind;
  final String documentId;

  /// Montant de la pièce (TTC ou net à payer) et déjà réglé.
  final double total;
  final double paid;

  /// La pièce peut être encaissée (émise, validée…).
  final bool open;

  /// Après un encaissement (pour relire la pièce).
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.palette;
    final canEdit = canEditPayments(ref);
    final canSee =
        ref.watch(moduleLevelProvider('encaissements')) != PermissionLevel.none;
    final key = (
      invoiceId: kind == PaymentTargetKind.invoice ? documentId : null,
      situationId: kind == PaymentTargetKind.situation ? documentId : null,
    );
    final paymentsAsync = canSee
        ? ref.watch(documentPaymentsProvider(key))
        : const AsyncValue<List<Payment>>.data([]);
    final remaining = (total - paid) < 0.005 ? 0.0 : total - paid;

    return PremiumSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PremiumSectionHeader(
            title: 'Encaissements',
            subtitle: 'Déjà réglé ${formatAmount(paid)} · '
                'reste ${formatAmount(remaining)}',
            trailing: canEdit && open && remaining > 0.005
                ? FilledButton.icon(
                    onPressed: () async {
                      final saved = await openPaymentForm(
                        context,
                        projectId: projectId,
                        kind: kind,
                        targetId: documentId,
                      );
                      if (saved != null) {
                        onChanged?.call();
                      }
                    },
                    icon: const Icon(Icons.point_of_sale_outlined),
                    label: const Text('Encaisser'),
                  )
                : null,
          ),
          const SizedBox(height: 10),
          if (!canSee)
            Text(
              'Le détail des reçus est réservé aux personnes autorisées '
              '(module Encaissements).',
              style: TextStyle(color: colors.textSoft),
            )
          else
            paymentsAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (error, _) => Text('Encaissements illisibles : $error'),
              data: (payments) => payments.isEmpty
                  ? Text(
                      paid > 0.005
                          ? 'Montant réglé avant la mise en place des '
                              'encaissements : aucun reçu.'
                          : 'Aucun encaissement pour le moment.',
                      style: TextStyle(color: colors.textSoft),
                    )
                  : Column(children: [
                      for (final p in payments.reversed)
                        PaymentTile(payment: p),
                    ]),
            ),
          if (!open)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Une pièce en brouillon ou annulée ne s’encaisse pas.',
                style: TextStyle(fontSize: 12.5, color: colors.textSoft),
              ),
            ),
        ],
      ),
    );
  }
}
