import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/models/client.dart';
import '../../../core/models/company.dart';
import '../../../core/models/work_situation.dart';
import '../../../core/services/amount_in_words.dart';
import '../../../core/services/party_details.dart';
import '../../../core/services/pdf_letterhead.dart';
import '../../factures/services/invoice_pdf_service.dart' show formatMoney;

/// PDF d'une situation de travaux (A4 paysage) : tableau d'avancement ligne
/// par ligne, récapitulatif et net à payer.
class SituationPdfService {
  Future<Uint8List> build({
    required WorkSituation situation,
    required List<SituationLine> lines,
    required String marketTitle,
    required String projectName,
    String? projectLocation,
    Client? client,
    String? fallbackClientName,
    Company? company,
    Uint8List? logoBytes,
  }) async {
    final regular = await PdfGoogleFonts.notoSansRegular();
    final bold = await PdfGoogleFonts.notoSansBold();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );
    final totals = SituationTotals(lines, situation);
    final day = DateFormat('dd/MM/yyyy');
    final clientName = client?.name ?? (fallbackClientName ?? '').trim();
    final clientLines =
        client == null ? const <String>[] : clientDetailLines(client);

    pw.Widget label(String text) => pw.Text(
          text,
          style: pw.TextStyle(
            font: bold,
            fontSize: 8.5,
            color: PdfLetterhead.ink,
            letterSpacing: 0.5,
          ),
        );
    pw.Widget value(String text) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 2, bottom: 6),
          child: pw.Text(text, style: const pw.TextStyle(fontSize: 10)),
        );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: pw.EdgeInsets.zero,
        build: (context) => [
          PdfLetterhead.header(
            company: company,
            logoBytes: logoBytes,
            documentTitle: 'SITUATION DE TRAVAUX',
            boldFont: bold,
            regularFont: regular,
            trailing: [
              pw.SizedBox(height: 4),
              pw.Text(
                'N° ${situation.number} — ${day.format(situation.date)}',
                style: pw.TextStyle(font: bold, fontSize: 11),
              ),
            ],
          ),
          pw.Padding(
            padding: const pw.EdgeInsets.fromLTRB(24, 14, 24, 6),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      child: pw.Container(
                        padding: const pw.EdgeInsets.all(8),
                        decoration: pw.BoxDecoration(
                          border: pw.Border.all(color: PdfColors.grey400),
                          borderRadius: pw.BorderRadius.circular(6),
                        ),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            label('MAÎTRE D’OUVRAGE'),
                            value(clientName.isEmpty ? '-' : clientName),
                            if (clientLines.isNotEmpty)
                              pw.Text(
                                clientLines.join('\n'),
                                style: const pw.TextStyle(
                                    fontSize: 8.5, lineSpacing: 1.4),
                              ),
                          ],
                        ),
                      ),
                    ),
                    pw.SizedBox(width: 16),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          label('MARCHÉ'),
                          value(marketTitle),
                          label('CHANTIER'),
                          value([
                            projectName,
                            if ((projectLocation ?? '').trim().isNotEmpty)
                              projectLocation!.trim(),
                          ].join(' — ')),
                        ],
                      ),
                    ),
                    pw.SizedBox(width: 16),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          label('MONTANT DU MARCHÉ HT'),
                          value('${formatMoney(totals.marketHt)} DA'),
                          label('AVANCEMENT GLOBAL'),
                          value(formatPercent(totals.progressPercent)),
                        ],
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 10),
                _table(lines, bold),
                pw.SizedBox(height: 12),
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            'Arrêtée la présente situation à la somme de : '
                            '${amountInWordsDzd(totals.net)} '
                            '(net à payer).',
                            style: pw.TextStyle(font: bold, fontSize: 9.5),
                          ),
                          if (situation.notes.trim().isNotEmpty) ...[
                            pw.SizedBox(height: 8),
                            pw.Text(
                              situation.notes.trim(),
                              style: const pw.TextStyle(
                                  fontSize: 9, color: PdfColors.grey800),
                            ),
                          ],
                          pw.SizedBox(height: 18),
                          pw.Row(children: [
                            pw.Expanded(
                              child: pw.Text('L’entreprise',
                                  style:
                                      pw.TextStyle(font: bold, fontSize: 10)),
                            ),
                            pw.Expanded(
                              child: pw.Text('Le maître d’ouvrage',
                                  style:
                                      pw.TextStyle(font: bold, fontSize: 10)),
                            ),
                          ]),
                          pw.SizedBox(height: 50),
                        ],
                      ),
                    ),
                    pw.SizedBox(width: 20),
                    _totals(totals, bold),
                  ],
                ),
              ],
            ),
          ),
          PdfLetterhead.footer(
            company: company,
            boldFont: bold,
            regularFont: regular,
          ),
        ],
      ),
    );
    return pdf.save();
  }

  String fileName(WorkSituation s) => 'situation_${s.number}.pdf';

  Future<void> print(Uint8List bytes, WorkSituation s) =>
      Printing.layoutPdf(name: fileName(s), onLayout: (_) async => bytes);

  Future<void> share(Uint8List bytes, WorkSituation s) =>
      Printing.sharePdf(bytes: bytes, filename: fileName(s));

  static String _qty(double q) => q == q.roundToDouble()
      ? q.toStringAsFixed(0)
      : NumberFormat('0.###', 'fr_FR').format(q);

  pw.Widget _table(List<SituationLine> lines, pw.Font bold) {
    pw.Widget cell(String text, {bool head = false, bool right = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: pw.Text(
            text,
            textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
            style: pw.TextStyle(
              font: head ? bold : null,
              fontSize: 8.5,
              color: head ? PdfColors.white : PdfColors.black,
            ),
          ),
        );
    final columns = <(String, double, bool, String Function(SituationLine))>[
      ('Désignation', 3.6, false, (l) => l.label),
      ('U', 0.6, false, (l) => l.unit),
      ('Qté', 0.9, true, (l) => _qty(l.quantity)),
      ('PU HT', 1.2, true, (l) => formatMoney(l.unitPrice)),
      ('Montant marché', 1.5, true, (l) => formatMoney(l.marketTotal)),
      ('% préc.', 0.8, true, (l) => formatPercent(l.previousPercent)),
      ('% cumul', 0.8, true, (l) => formatPercent(l.progressPercent)),
      ('Cumul HT', 1.5, true, (l) => formatMoney(l.cumulative)),
      ('Période HT', 1.5, true, (l) => formatMoney(l.period)),
    ];
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
      columnWidths: {
        for (var c = 0; c < columns.length; c++)
          c: pw.FlexColumnWidth(columns[c].$2),
      },
      children: [
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: PdfLetterhead.ink),
          children: [
            for (final c in columns) cell(c.$1, head: true, right: c.$3),
          ],
        ),
        for (var i = 0; i < lines.length; i++)
          pw.TableRow(
            decoration: i.isOdd
                ? const pw.BoxDecoration(color: PdfColors.grey100)
                : null,
            children: [
              for (final c in columns) cell(c.$4(lines[i]), right: c.$3),
            ],
          ),
      ],
    );
  }

  pw.Widget _totals(SituationTotals t, pw.Font bold) {
    pw.Widget line(String label, double value, {bool strong = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 1.6),
          child: pw.Row(children: [
            pw.Expanded(
              child: pw.Text(label,
                  style:
                      pw.TextStyle(font: strong ? bold : null, fontSize: 9.5)),
            ),
            pw.Text('${formatMoney(value)} DA',
                style: pw.TextStyle(font: strong ? bold : null, fontSize: 9.5)),
          ]),
        );
    return pw.SizedBox(
      width: 300,
      child: pw.Column(children: [
        line('Travaux cumulés HT', t.cumulativeHt),
        line('Situations précédentes HT', -t.previousHt),
        line('Travaux de la période HT', t.periodHt, strong: true),
        line('TVA ${formatPercent(t.rate)}', t.tax),
        line('Montant TTC de la période', t.periodTtc, strong: true),
        if (t.retentionPercent > 0)
          line('Retenue de garantie ${formatPercent(t.retentionPercent)}',
              -t.retention),
        if (t.advanceDeduction > 0)
          line('Remboursement de l’avance', -t.advanceDeduction),
        pw.Container(
          margin: const pw.EdgeInsets.only(top: 5),
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(
                color: PdfLetterhead.ink, width: PdfLetterhead.frameWidth),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: line('NET À PAYER', t.net, strong: true),
        ),
      ]),
    );
  }
}
