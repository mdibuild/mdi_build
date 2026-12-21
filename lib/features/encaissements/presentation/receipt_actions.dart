import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/payment.dart';
import '../../../core/services/pdf_letterhead.dart';
import '../../projects/presentation/providers/selected_project_provider.dart';
import '../../settings/presentation/providers/clients_providers.dart';
import '../../settings/presentation/providers/company_providers.dart';
import '../services/receipt_pdf_service.dart';
import 'payments_providers.dart';

/// Fabrique le reçu de [payment] puis l'imprime, ou l'envoie ([share] :
/// WhatsApp, e-mail… sur téléphone, téléchargement sur ordinateur).
Future<void> printOrShareReceipt(
  BuildContext context,
  WidgetRef ref,
  Payment payment, {
  required bool share,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    final company = await ref.read(currentCompanyProvider.future);
    final logo = await PdfLetterhead.fetchLogoBytes(company);
    final project =
        await ref.read(projectByIdProvider(payment.projectId).future);
    final clients = [
      ...await ref.read(activeClientsProvider.future),
      ...await ref.read(archivedClientsProvider.future),
    ];
    final targets =
        await ref.read(projectPaymentTargetsProvider(payment.projectId).future);
    final target = targets.targetOf(payment);
    final clientId = payment.clientId ?? target?.clientId ?? project?.clientId;
    final client = clients.where((c) => c.id == clientId).firstOrNull;

    PaymentBalance? balance;
    if (target != null && payment.settlesDocument) {
      final others = await ref.read(documentPaymentsProvider((
        invoiceId: payment.invoiceId,
        situationId: payment.situationId,
      )).future);
      balance = PaymentBalance.of(
        payment: payment,
        documentTotal: target.total,
        currentPaid: target.paid,
        others: others,
      );
    }

    final service = ReceiptPdfService();
    final bytes = await service.build(
      payment: payment,
      purpose: target?.purpose ?? receiptPurposeFallback(payment),
      projectName: project?.name ?? '',
      projectLocation: project?.location,
      payerName: payment.payerName.trim().isNotEmpty
          ? payment.payerName
          : (client?.name ?? project?.clientName ?? ''),
      client: client,
      balance: balance,
      company: company,
      logoBytes: logo,
    );
    share
        ? await service.share(bytes, payment)
        : await service.print(bytes, payment);
  } catch (error) {
    messenger?.showSnackBar(SnackBar(content: Text('Erreur reçu : $error')));
  }
}

/// Objet du reçu quand la pièce n'est plus trouvée (ou sans pièce).
String receiptPurposeFallback(Payment p) => switch (p.targetKind) {
      PaymentTargetKind.invoice => 'Règlement de facture',
      PaymentTargetKind.situation => 'Règlement de situation de travaux',
      PaymentTargetKind.quote => 'Avance sur devis',
      PaymentTargetKind.none =>
        p.notes.trim().isNotEmpty ? p.notes.trim() : 'Paiement reçu',
    };
