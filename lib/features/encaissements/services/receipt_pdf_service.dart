import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/models/client.dart';
import '../../../core/models/company.dart';
import '../../../core/models/payment.dart';
import '../../../core/services/amount_in_words.dart';
import '../../../core/services/party_details.dart';
import '../../../core/services/pdf_letterhead.dart';
import '../../../core/utils/formatting.dart';
import '../../factures/services/invoice_pdf_service.dart' show formatMoney;

/// Reçu d'un encaissement (A4) : qui a payé, combien (en chiffres et en
/// lettres), comment, pour quoi, et le reste à payer sur la pièce réglée.
class ReceiptPdfService {
  Future<Uint8List> build({
    required Payment payment,
    required String purpose,
    required String projectName,
    String? projectLocation,
    String payerName = '',
    Client? client,
    PaymentBalance? balance,
    Company? company,
    Uint8List? logoBytes,
    pw.Font? regular,
    pw.Font? bold,
  }) async {
    final regularFont = regular ?? await PdfGoogleFonts.notoSansRegular();
    final boldFont = bold ?? await PdfGoogleFonts.notoSansBold();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: regularFont, bold: boldFont),
      title: 'Reçu ${payment.number}',
    );
    final payer = payerName.trim().isNotEmpty
        ? payerName.trim()
        : (client?.name.trim() ?? '');
    final clientLines =
        client == null ? const <String>[] : clientDetailLines(client);

    pw.Widget label(String text) => pw.Text(
          text,
          style: pw.TextStyle(
            font: boldFont,
            fontSize: 8.5,
            color: PdfLetterhead.ink,
            letterSpacing: 0.5,
          ),
        );

    pw.Widget detail(String name, String value) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(
                width: 150,
                child: pw.Text(name,
                    style: const pw.TextStyle(
                        fontSize: 10, color: PdfColors.grey700)),
              ),
              pw.Expanded(
                child: pw.Text(value,
                    style: pw.TextStyle(font: boldFont, fontSize: 10.5)),
              ),
            ],
          ),
        );

    final reference = payment.reference.trim();
    final bank = payment.bank.trim();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (context) => [
          PdfLetterhead.header(
            company: company,
            logoBytes: logoBytes,
            documentTitle: 'REÇU DE PAIEMENT',
            boldFont: boldFont,
            regularFont: regularFont,
            trailing: [
              pw.SizedBox(height: 4),
              pw.Text(
                'N° ${payment.number}',
                style: pw.TextStyle(font: boldFont, fontSize: 11),
              ),
              pw.Text(
                'Le ${formatDay(payment.date)}',
                style: const pw.TextStyle(fontSize: 10),
              ),
            ],
          ),
          pw.Padding(
            padding: const pw.EdgeInsets.fromLTRB(28, 22, 28, 6),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      child: pw.Container(
                        padding: const pw.EdgeInsets.all(10),
                        decoration: pw.BoxDecoration(
                          border: pw.Border.all(color: PdfColors.grey400),
                          borderRadius: pw.BorderRadius.circular(6),
                        ),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            label('REÇU DE'),
                            pw.SizedBox(height: 3),
                            pw.Text(payer.isEmpty ? '-' : payer,
                                style: pw.TextStyle(
                                    font: boldFont, fontSize: 11.5)),
                            if (clientLines.isNotEmpty) ...[
                              pw.SizedBox(height: 4),
                              pw.Text(
                                clientLines.join('\n'),
                                style: const pw.TextStyle(
                                    fontSize: 8.5, lineSpacing: 1.4),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    pw.SizedBox(width: 18),
                    pw.Container(
                      width: 210,
                      padding: const pw.EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: pw.BoxDecoration(
                        color: PdfLetterhead.goldSoft,
                        border: pw.Border.all(
                            color: PdfLetterhead.ink,
                            width: PdfLetterhead.frameWidth),
                        borderRadius: pw.BorderRadius.circular(6),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          label('MONTANT REÇU'),
                          pw.SizedBox(height: 4),
                          pw.Text(
                            '${formatMoney(payment.amount)} DA',
                            style: pw.TextStyle(font: boldFont, fontSize: 17),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 16),
                pw.Text(
                  'La somme de : ${amountInWordsDzd(payment.amount)}.',
                  style: pw.TextStyle(font: boldFont, fontSize: 10.5),
                ),
                pw.SizedBox(height: 14),
                detail('Objet', purpose),
                detail(
                  'Chantier',
                  [
                    projectName,
                    if ((projectLocation ?? '').trim().isNotEmpty)
                      projectLocation!.trim(),
                  ].join(' — '),
                ),
                detail('Date du paiement', formatDay(payment.date)),
                detail('Mode de paiement', payment.method.label),
                if (reference.isNotEmpty)
                  detail(
                      payment.method.referenceLabel ?? 'Référence', reference),
                if (bank.isNotEmpty) detail('Banque', bank),
                if (balance != null) ...[
                  pw.SizedBox(height: 14),
                  _balance(balance, boldFont),
                ],
                if (payment.notes.trim().isNotEmpty &&
                    payment.notes.trim() != purpose) ...[
                  pw.SizedBox(height: 12),
                  pw.Text(
                    payment.notes.trim(),
                    style: const pw.TextStyle(
                        fontSize: 9, color: PdfColors.grey800),
                  ),
                ],
                if (payment.invoiceId == null) ...[
                  pw.SizedBox(height: 12),
                  pw.Text(
                    'Ce reçu atteste du paiement ; il ne tient pas lieu de '
                    'facture.',
                    style: const pw.TextStyle(
                        fontSize: 8.5, color: PdfColors.grey700),
                  ),
                ],
                pw.SizedBox(height: 26),
                pw.Row(children: [
                  pw.Expanded(
                    child: pw.Text('Le client',
                        style: pw.TextStyle(font: boldFont, fontSize: 10)),
                  ),
                  pw.Expanded(
                    child: pw.Text('Cachet et signature de l’entreprise',
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(font: boldFont, fontSize: 10)),
                  ),
                ]),
                pw.SizedBox(height: 60),
              ],
            ),
          ),
          PdfLetterhead.footer(
            company: company,
            boldFont: boldFont,
            regularFont: regularFont,
          ),
        ],
      ),
    );
    return pdf.save();
  }

  static String fileName(Payment p) => 'recu_${p.number}.pdf';

  Future<void> print(Uint8List bytes, Payment p) =>
      Printing.layoutPdf(name: fileName(p), onLayout: (_) async => bytes);

  Future<void> share(Uint8List bytes, Payment p) =>
      Printing.sharePdf(bytes: bytes, filename: fileName(p));

  pw.Widget _balance(PaymentBalance b, pw.Font bold) {
    pw.Widget row(String name, double value, {bool strong = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          child: pw.Row(children: [
            pw.Expanded(
              child: pw.Text(name,
                  style:
                      pw.TextStyle(font: strong ? bold : null, fontSize: 9.5)),
            ),
            pw.Text('${formatMoney(value)} DA',
                style: pw.TextStyle(font: strong ? bold : null, fontSize: 9.5)),
          ]),
        );
    return pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Container(
        width: 300,
        padding: const pw.EdgeInsets.symmetric(vertical: 4),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey400),
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Column(children: [
          row('Montant de la pièce', b.documentTotal),
          row('Déjà réglé avant ce paiement', b.paidBefore),
          row('Ce paiement', b.amount, strong: true),
          pw.Divider(color: PdfColors.grey400, height: 6),
          row('Reste à payer', b.remainingAfter, strong: true),
        ]),
      ),
    );
  }
}
