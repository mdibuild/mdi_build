import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/models/company.dart';
import '../../../core/services/pdf_letterhead.dart';
import '../../../core/utils/formatting.dart';
import '../../planning/services/gantt_pdf.dart';
import '../domain/report_builder.dart';
import '../domain/report_period.dart';

/// Rapport imprimable : en-tête de l'entreprise, fiche du rapport
/// (période, projet, rubriques), synthèse, puis une partie par rubrique
/// (chiffres clés, tableaux paginés avec en-tête répété, totaux, remarques).
/// Les diagrammes de Gantt suivent sur des planches A4 paysage.
class ReportPdf {
  ReportPdf._();

  static const _ink = PdfLetterhead.ink;
  static const _alert = PdfColor.fromInt(0xFFB3261E);
  static const _zebra = PdfColor.fromInt(0xFFF4F6F8);
  static const _line = PdfColor.fromInt(0xFFCBD2D9);

  static Future<Uint8List> build({
    required List<ReportSectionResult> sections,
    required ReportPeriod period,
    required String projectLabel,
    required String author,
    Company? company,
    Uint8List? logoBytes,
    DateTime? now,
    pw.Font? regular,
    pw.Font? bold,
  }) async {
    final r = regular ?? await PdfGoogleFonts.notoSansRegular();
    final b = bold ?? await PdfGoogleFonts.notoSansBold();
    final stamp = now ?? DateTime.now();
    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: r, bold: b),
      title: 'Rapport ${period.label}',
      author: PdfLetterhead.companyName(company),
    );
    final companyName = PdfLetterhead.companyName(company);
    String time(DateTime d) =>
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.fromLTRB(0, 0, 0, 16),
        header: (context) => context.pageNumber == 1
            ? pw.SizedBox()
            : pw.Container(
                margin: const pw.EdgeInsets.fromLTRB(28, 14, 28, 10),
                padding: const pw.EdgeInsets.only(bottom: 4),
                decoration: const pw.BoxDecoration(
                  border:
                      pw.Border(bottom: pw.BorderSide(color: _ink, width: 1)),
                ),
                child: pw.Row(children: [
                  pw.Expanded(
                    child: pw.Text('$companyName · Rapport · ${period.label}',
                        style: pw.TextStyle(font: b, fontSize: 8.5)),
                  ),
                  pw.Text(projectLabel,
                      style: const pw.TextStyle(fontSize: 8.5)),
                ]),
              ),
        footer: (context) => pw.Container(
          margin: const pw.EdgeInsets.symmetric(horizontal: 28),
          padding: const pw.EdgeInsets.only(top: 4),
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: _line, width: 0.6)),
          ),
          child: pw.Row(children: [
            pw.Expanded(
              child: pw.Text(
                'Édité le ${formatDay(stamp)} à ${time(stamp)}'
                '${author.isEmpty ? '' : ' par $author'}',
                style:
                    const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700),
              ),
            ),
            pw.Text('Page ${context.pageNumber} / ${context.pagesCount}',
                style: const pw.TextStyle(
                    fontSize: 7.5, color: PdfColors.grey700)),
          ]),
        ),
        build: (context) => [
          PdfLetterhead.header(
            company: company,
            logoBytes: logoBytes,
            documentTitle: 'RAPPORT',
            boldFont: b,
            regularFont: r,
            trailing: [
              pw.SizedBox(height: 4),
              pw.Text(period.label, style: pw.TextStyle(font: b, fontSize: 10)),
            ],
          ),
          pw.Padding(
            padding: const pw.EdgeInsets.fromLTRB(28, 16, 28, 0),
            child: _cover(sections, period, projectLabel, b),
          ),
          for (final s in sections) ...[
            pw.SizedBox(height: 18),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 28),
              child: PdfLetterhead.sectionBar(s.section.label.toUpperCase(),
                  boldFont: b),
            ),
            pw.SizedBox(height: 8),
            if (s.figures.isNotEmpty)
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 28),
                child: _figures(s.figures, b),
              ),
            if (s.section == ReportSection.gantt)
              pw.Padding(
                padding: const pw.EdgeInsets.fromLTRB(28, 8, 28, 0),
                child: pw.Text(
                  s.gantts.isEmpty
                      ? 'Aucune tâche datée sur la période.'
                      : 'Le diagramme de Gantt est imprimé sur les planches '
                          'suivantes (une par projet, à assembler de gauche '
                          'à droite si besoin).',
                  style: const pw.TextStyle(fontSize: 9),
                ),
              ),
            for (final t in s.tables) ...[
              pw.SizedBox(height: 10),
              if (t.title != null)
                pw.Padding(
                  padding: const pw.EdgeInsets.fromLTRB(28, 0, 28, 4),
                  child: pw.Text(t.title!,
                      style: pw.TextStyle(font: b, fontSize: 10, color: _ink)),
                ),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 28),
                child: _table(t, b),
              ),
            ],
            for (final note in s.notes)
              pw.Padding(
                padding: const pw.EdgeInsets.fromLTRB(28, 6, 28, 0),
                child: pw.Text('• $note',
                    style: const pw.TextStyle(
                        fontSize: 8, color: PdfColors.grey700)),
              ),
          ],
        ],
      ),
    );

    for (final s in sections) {
      for (final g in s.gantts) {
        for (final page in ganttPdfPages(
          rows: g.rows,
          scale: autoGanttScale(g.rows),
          title: 'Diagramme de Gantt — ${g.projectName}',
          subtitle: period.label,
          companyName: companyName,
          today: stamp,
          regular: r,
          bold: b,
        )) {
          doc.addPage(page);
        }
      }
    }
    return Uint8List.fromList(await doc.save());
  }

  /// Fiche du rapport et synthèse des rubriques (un chiffre clé chacune).
  static pw.Widget _cover(
    List<ReportSectionResult> sections,
    ReportPeriod period,
    String projectLabel,
    pw.Font bold,
  ) {
    pw.Widget info(String label, String value) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 3),
          child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(
                  width: 90,
                  child: pw.Text(label,
                      style: const pw.TextStyle(
                          fontSize: 9, color: PdfColors.grey700)),
                ),
                pw.Expanded(
                  child: pw.Text(value,
                      style: pw.TextStyle(font: bold, fontSize: 9.5)),
                ),
              ]),
        );
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _ink, width: 1.2),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            flex: 4,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                info('Période', period.label),
                info('Projet', projectLabel),
                info('Rubriques',
                    sections.map((s) => s.section.label).join(' · ')),
              ],
            ),
          ),
          pw.SizedBox(width: 16),
          pw.Expanded(
            flex: 5,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Synthèse',
                    style: pw.TextStyle(font: bold, fontSize: 10, color: _ink)),
                pw.SizedBox(height: 4),
                for (final s in sections)
                  if (s.figures.isNotEmpty)
                    info(
                      s.section.label,
                      s.figures
                          .take(s.section == ReportSection.gantt ? 1 : 2)
                          .map((f) => '${f.label} : ${f.value}')
                          .join('  ·  '),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Chiffres clés en cases.
  static pw.Widget _figures(List<ReportFigure> figures, pw.Font bold) {
    return pw.Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final f in figures)
          pw.Container(
            width: 122,
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(
                  color: f.alert ? _alert : _line, width: f.alert ? 1.2 : 0.8),
              borderRadius: pw.BorderRadius.circular(3),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(f.label,
                    maxLines: 1,
                    style: const pw.TextStyle(
                        fontSize: 7.5, color: PdfColors.grey700)),
                pw.SizedBox(height: 2),
                pw.Text(f.value,
                    maxLines: 1,
                    style: pw.TextStyle(
                        font: bold,
                        fontSize: 11,
                        color: f.alert ? _alert : _ink)),
              ],
            ),
          ),
      ],
    );
  }

  /// Tableau paginé : l'en-tête est répété en haut de chaque page.
  static pw.Widget _table(ReportTable t, pw.Font bold) {
    if (t.rows.isEmpty) {
      return pw.Text(t.emptyText,
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700));
    }
    final total = t.totalRow;
    return pw.TableHelper.fromTextArray(
      headers: [for (final c in t.columns) c.label],
      data: [...t.rows, if (total != null) total],
      headerCount: 1,
      border: pw.TableBorder.all(color: _line, width: 0.5),
      headerStyle:
          pw.TextStyle(font: bold, fontSize: 8.5, color: PdfColors.white),
      headerDecoration: const pw.BoxDecoration(color: _ink),
      cellStyle: const pw.TextStyle(fontSize: 8.5),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      oddRowDecoration: const pw.BoxDecoration(color: _zebra),
      columnWidths: {
        for (var i = 0; i < t.columns.length; i++)
          i: pw.FlexColumnWidth(t.columns[i].flex),
      },
      cellAlignments: {
        for (var i = 0; i < t.columns.length; i++)
          i: t.columns[i].numeric
              ? pw.Alignment.centerRight
              : pw.Alignment.centerLeft,
      },
      headerAlignments: {
        for (var i = 0; i < t.columns.length; i++)
          i: t.columns[i].numeric
              ? pw.Alignment.centerRight
              : pw.Alignment.centerLeft,
      },
      textStyleBuilder: total == null
          ? null
          : (index, data, rowNum) => rowNum == t.rows.length + 1
              ? pw.TextStyle(font: bold, fontSize: 8.5)
              : null,
    );
  }
}
