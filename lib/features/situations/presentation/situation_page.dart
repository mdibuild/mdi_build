import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_palette_colors.dart';
import '../../../app/theme/module_colors.dart';
import '../../../core/models/document_layout.dart';
import '../../../core/models/payment.dart';
import '../../../core/models/work_situation.dart';
import '../../../core/services/pdf_letterhead.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/utils/number_input.dart';
import '../../../shared/presentation/premium_ui.dart';
import '../../encaissements/presentation/payment_form_page.dart';
import '../../encaissements/presentation/payment_ui.dart';
import '../../encaissements/presentation/payments_providers.dart';
import '../../projects/presentation/providers/selected_project_provider.dart';
import '../../settings/presentation/providers/clients_providers.dart';
import '../../settings/presentation/providers/company_providers.dart';
import '../services/situation_pdf_service.dart';
import 'situations_providers.dart';

/// Couleur des statuts de situation.
Color situationStatusColor(BuildContext context, String status) {
  final colors = context.palette;
  return switch (status) {
    'brouillon' => colors.textSoft,
    'validee' => colors.info,
    'partielle' => colors.warning,
    'payee' => colors.success,
    _ => colors.textSoft,
  };
}

/// Une situation de travaux : avancement ligne par ligne, retenues, net à
/// payer, validation, encaissement et PDF.
class SituationPage extends ConsumerStatefulWidget {
  const SituationPage({
    super.key,
    required this.situation,
    required this.lines,
    required this.marketTitle,
    required this.isLast,
    this.canEdit = true,
    this.clientId,
  });

  final WorkSituation situation;
  final List<SituationLine> lines;
  final String marketTitle;

  /// Dernière situation du marché : seule elle peut être modifiée.
  final bool isLast;
  final bool canEdit;

  /// Client du devis (à défaut, celui du projet).
  final String? clientId;

  @override
  ConsumerState<SituationPage> createState() => _SituationPageState();
}

class _SituationPageState extends ConsumerState<SituationPage> {
  late WorkSituation _situation = widget.situation;
  late final List<SituationLine> _lines = [...widget.lines];
  late final List<TextEditingController> _percent = [
    for (final l in widget.lines)
      TextEditingController(text: formatDecimal(l.progressPercent)),
  ];
  late final _tax =
      TextEditingController(text: formatDecimal(widget.situation.taxRate));
  late final _retention = TextEditingController(
      text: formatDecimal(widget.situation.retentionPercent));
  late final _advance = TextEditingController(
      text: widget.situation.advanceDeduction == 0
          ? ''
          : formatDecimal(widget.situation.advanceDeduction, maxDecimals: 2));
  late final _notes = TextEditingController(text: widget.situation.notes);

  bool _saving = false;
  bool _changed = false;

  /// Avancement et réglages modifiables.
  bool get _editable =>
      widget.canEdit && widget.isLast && _situation.isDraft && !_saving;

  @override
  void dispose() {
    for (final c in [..._percent, _tax, _retention, _advance, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  void _snack(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  /// Situation avec les réglages saisis.
  WorkSituation get _current => _situation.copyWith(
        taxRate: parseDecimal(_tax.text) ?? 0,
        retentionPercent: clampPercent(parseDecimal(_retention.text)),
        advanceDeduction: (parseDecimal(_advance.text) ?? 0).abs(),
        notes: _notes.text,
      );

  void _setProgress(int i, double value, {bool fromField = false}) {
    setState(() {
      _lines[i] = _lines[i].withProgress(value);
      _changed = true;
      if (!fromField) {
        _percent[i].text = formatDecimal(_lines[i].progressPercent);
      }
    });
  }

  Future<bool> _save({String? status, bool quiet = false}) async {
    final next = _current.copyWith(status: status);
    if (SituationTotals(_lines, next).periodHt < -0.005) {
      _snack('Le montant de la période ne peut pas être négatif.');
      return false;
    }
    setState(() => _saving = true);
    try {
      final saved =
          await ref.read(situationsRepositoryProvider).save(next, _lines);
      ref.invalidate(projectSituationsProvider(saved.projectId));
      if (mounted) {
        setState(() {
          _situation = saved;
          _changed = false;
        });
      }
      if (!quiet) {
        _snack(status == 'validee'
            ? 'Situation n°${saved.number} validée.'
            : 'Situation enregistrée.');
      }
      return true;
    } catch (error) {
      _snack('Enregistrement impossible : $error');
      return false;
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _validate() async {
    final totals = SituationTotals(_lines, _current);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Valider la situation n°${_situation.number} ?'),
        content: Text('Net à payer : ${formatAmount(totals.net)}.\n\n'
            'Une fois validée, l’avancement ne peut plus être modifié. '
            'La situation suivante repartira de cet avancement.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Valider'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _save(status: 'validee');
    }
  }

  Future<void> _backToDraft() async {
    await _updateHeader(_situation.copyWith(status: 'brouillon'),
        'Situation repassée en brouillon.');
  }

  Future<void> _recordPayment() async {
    final totals = SituationTotals(_lines, _situation);
    final controller = TextEditingController(
        text: _situation.amountPaid == 0
            ? ''
            : formatDecimal(_situation.amountPaid, maxDecimals: 2));
    final amount = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Montant encaissé'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Net à payer : ${formatAmount(totals.net)}'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Total encaissé à ce jour (DA)',
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () =>
                  controller.text = formatDecimal(totals.net, maxDecimals: 2),
              child: const Text('Tout est encaissé'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
                context, (parseDecimal(controller.text) ?? 0).abs()),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (amount == null) {
      return;
    }
    await _updateHeader(
      _situation.copyWith(
        amountPaid: amount,
        status: WorkSituation.statusFor('validee', totals.net, amount),
      ),
      'Encaissement enregistré.',
    );
  }

  /// Relit le « déjà encaissé » et le statut tenus à jour par les
  /// encaissements.
  Future<void> _reloadPaid() async {
    if (!_situation.isSaved) {
      return;
    }
    try {
      final fresh =
          await ref.read(situationsRepositoryProvider).fetchById(_situation.id);
      if (fresh == null || !mounted) {
        return;
      }
      setState(() => _situation = _situation.copyWith(
            amountPaid: fresh.amountPaid,
            status: fresh.status,
          ));
    } catch (_) {
      // La fiche garde l'ancien montant ; la liste sera relue au retour.
    }
  }

  Future<void> _collect() async {
    final saved = await openPaymentForm(
      context,
      projectId: _situation.projectId,
      kind: PaymentTargetKind.situation,
      targetId: _situation.id,
    );
    if (saved != null) {
      await _reloadPaid();
    }
  }

  Future<void> _updateHeader(WorkSituation next, String message) async {
    setState(() => _saving = true);
    try {
      final saved =
          await ref.read(situationsRepositoryProvider).updateHeader(next);
      ref.invalidate(projectSituationsProvider(saved.projectId));
      if (mounted) {
        setState(() => _situation = saved);
      }
      _snack(message);
    } catch (error) {
      _snack('Enregistrement impossible : $error');
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Supprimer la situation n°${_situation.number} ?'),
        content: const Text('Elle sera supprimée définitivement.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: context.palette.danger,
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true) {
      return;
    }
    try {
      await ref.read(situationsRepositoryProvider).delete(_situation.id);
      ref.invalidate(projectSituationsProvider(_situation.projectId));
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      _snack('Suppression impossible : $error');
    }
  }

  Future<void> _pdf({required bool share}) async {
    try {
      final situation = _current;
      final company = await ref.read(currentCompanyProvider.future);
      final logo = await PdfLetterhead.fetchLogoBytes(company);
      final project =
          await ref.read(projectByIdProvider(situation.projectId).future);
      final clients = [
        ...await ref.read(activeClientsProvider.future),
        ...await ref.read(archivedClientsProvider.future),
      ];
      final clientId = widget.clientId ?? project?.clientId;
      final client = clients.where((c) => c.id == clientId).firstOrNull;
      final service = SituationPdfService();
      final bytes = await service.build(
        situation: situation,
        lines: _lines,
        marketTitle: widget.marketTitle,
        projectName: project?.name ?? '',
        projectLocation: project?.location,
        client: client,
        fallbackClientName: project?.clientName,
        company: company,
        logoBytes: logo,
      );
      share
          ? await service.share(bytes, situation)
          : await service.print(bytes, situation);
    } catch (error) {
      _snack('Erreur PDF : $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final situation = _current;
    final totals = SituationTotals(_lines, situation);
    final statusColor = situationStatusColor(context, _situation.status);
    final canDelete = widget.canEdit &&
        widget.isLast &&
        _situation.isDraft &&
        _situation.isSaved;
    // Encaissements installés : le « déjà encaissé » vient des reçus.
    final paymentsActive =
        ref.watch(paymentsModuleActiveProvider).value ?? false;
    final showPayments =
        paymentsActive && _situation.isSaved && !_situation.isDraft;
    final remaining = totals.net - _situation.amountPaid;
    if (showPayments) {
      ref.listen(
        documentPaymentsProvider((invoiceId: null, situationId: _situation.id)),
        (previous, next) {
          if (previous?.hasValue == true &&
              next.hasValue &&
              !identical(previous!.value, next.value)) {
            _reloadPaid();
          }
        },
      );
    }

    return PopScope(
      canPop: !_changed || !_editable,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) {
          return;
        }
        final leave = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Quitter sans enregistrer ?'),
            content: const Text('L’avancement saisi sera perdu.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Rester'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Quitter'),
              ),
            ],
          ),
        );
        if (leave == true && context.mounted) {
          _changed = false;
          Navigator.of(context).pop(true);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('Situation n°${_situation.number}'),
          actions: [
            IconButton(
              tooltip: 'Imprimer',
              onPressed: _saving ? null : () => _pdf(share: false),
              icon: const Icon(Icons.print_outlined),
            ),
            IconButton(
              tooltip: 'Partager le PDF',
              onPressed: _saving ? null : () => _pdf(share: true),
              icon: const Icon(Icons.share_outlined),
            ),
            if (canDelete)
              IconButton(
                tooltip: 'Supprimer',
                onPressed: _saving ? null : _delete,
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
        bottomNavigationBar: _BottomBar(
          net: totals.net,
          children: [
            if (_editable) ...[
              OutlinedButton.icon(
                onPressed: () => _save(),
                icon: const Icon(Icons.save_outlined),
                label: const Text('Enregistrer'),
              ),
              FilledButton.icon(
                onPressed: _validate,
                icon: const Icon(Icons.verified_outlined),
                label: const Text('Valider'),
              ),
            ] else if (widget.canEdit && !_situation.isDraft && !_saving) ...[
              if (widget.isLast && _situation.amountPaid == 0)
                OutlinedButton(
                  onPressed: _backToDraft,
                  child: const Text('Modifier'),
                ),
              if (!paymentsActive)
                FilledButton.icon(
                  onPressed: _recordPayment,
                  icon: const Icon(Icons.payments_outlined),
                  label: const Text('Encaissement'),
                )
              else if (canEditPayments(ref) && remaining > 0.005)
                FilledButton.icon(
                  onPressed: _collect,
                  icon: const Icon(Icons.point_of_sale_outlined),
                  label: const Text('Encaisser'),
                ),
            ],
          ],
        ),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              children: [
                if (_saving) const LinearProgressIndicator(),
                PremiumSurfaceCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                          child: Text(
                            widget.marketTitle,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: colors.title,
                            ),
                          ),
                        ),
                        PremiumStatusBadge(
                          label: WorkSituation.statusLabel(_situation.status),
                          backgroundColor: colors.tint(statusColor, 0.18),
                          foregroundColor: statusColor,
                        ),
                      ]),
                      const SizedBox(height: 4),
                      Text(
                        'Situation n°${_situation.number} du '
                        '${formatDay(_situation.date)} · '
                        'marché ${formatAmount(totals.marketHt)} HT',
                        style: TextStyle(color: colors.textSoft),
                      ),
                      const SizedBox(height: 12),
                      _ProgressBar(percent: totals.progressPercent),
                      if (!widget.isLast) ...[
                        const SizedBox(height: 10),
                        Text(
                          'Une situation plus récente existe : celle-ci ne '
                          'peut plus être modifiée.',
                          style: TextStyle(color: colors.textSoft),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _SettingsCard(
                  enabled: _editable,
                  date: _situation.date,
                  onDate: (d) => setState(() {
                    _situation = _situation.copyWith(date: d);
                    _changed = true;
                  }),
                  tax: _tax,
                  retention: _retention,
                  advance: _advance,
                  notes: _notes,
                  onChanged: () => setState(() => _changed = true),
                ),
                const SizedBox(height: 18),
                PremiumSectionHeader(
                  title: 'Avancement des travaux',
                  subtitle: _editable
                      ? 'Indiquez l’avancement cumulé de chaque ligne '
                          '(depuis le début du chantier).'
                      : null,
                ),
                const SizedBox(height: 8),
                if (_lines.isEmpty)
                  const PremiumSurfaceCard(
                    child: Text('Le devis n’a aucune ligne.'),
                  ),
                for (var i = 0; i < _lines.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _LineCard(
                      key: ValueKey('situation-line-$i'),
                      line: _lines[i],
                      controller: _percent[i],
                      enabled: _editable,
                      onChanged: (v, {bool fromField = false}) =>
                          _setProgress(i, v, fromField: fromField),
                    ),
                  ),
                const SizedBox(height: 8),
                _TotalsCard(totals: totals),
                if (showPayments) ...[
                  const SizedBox(height: 14),
                  DocumentPaymentsCard(
                    projectId: _situation.projectId,
                    kind: PaymentTargetKind.situation,
                    documentId: _situation.id,
                    total: totals.net,
                    paid: _situation.amountPaid,
                    open: true,
                    onChanged: _reloadPaid,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.percent});

  final double percent;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    return Row(children: [
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: percent / 100,
            minHeight: 12,
            backgroundColor: colors.surfaceAlt,
            color: percent >= 99.995 ? colors.success : ModuleColors.factures,
          ),
        ),
      ),
      const SizedBox(width: 10),
      Text(
        formatPercent(percent),
        style: TextStyle(fontWeight: FontWeight.w800, color: colors.title),
      ),
    ]);
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.enabled,
    required this.date,
    required this.onDate,
    required this.tax,
    required this.retention,
    required this.advance,
    required this.notes,
    required this.onChanged,
  });

  final bool enabled;
  final DateTime date;
  final ValueChanged<DateTime> onDate;
  final TextEditingController tax;
  final TextEditingController retention;
  final TextEditingController advance;
  final TextEditingController notes;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final numbers = [
      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\s]')),
    ];
    return PremiumSurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(builder: (context, constraints) {
            // Deux champs par ligne sur téléphone, quatre sur grand écran.
            const gap = 12.0;
            final perRow = constraints.maxWidth < 600 ? 2 : 4;
            final width = (constraints.maxWidth - gap * (perRow - 1)) / perRow;
            Widget field(TextEditingController c, String label,
                    {String? suffix}) =>
                SizedBox(
                  width: width,
                  child: TextField(
                    controller: c,
                    enabled: enabled,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: numbers,
                    onChanged: (_) => onChanged(),
                    decoration:
                        InputDecoration(labelText: label, suffixText: suffix),
                  ),
                );
            return Wrap(spacing: gap, runSpacing: gap, children: [
              SizedBox(
                width: width,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  onPressed: enabled
                      ? () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: date,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) {
                            onDate(dateOnly(picked));
                          }
                        }
                      : null,
                  icon: const Icon(Icons.event_outlined),
                  label: Text(formatDay(date)),
                ),
              ),
              field(tax, 'TVA', suffix: '%'),
              field(retention, 'Retenue garantie', suffix: '%'),
              field(advance, 'Avance (DA)'),
            ]);
          }),
          const SizedBox(height: 12),
          TextField(
            controller: notes,
            enabled: enabled,
            minLines: 1,
            maxLines: 4,
            onChanged: (_) => onChanged(),
            decoration: const InputDecoration(
              labelText: 'Remarques (imprimées sur la situation)',
            ),
          ),
        ],
      ),
    );
  }
}

typedef _ProgressChanged = void Function(double value, {bool fromField});

class _LineCard extends StatelessWidget {
  const _LineCard({
    super.key,
    required this.line,
    required this.controller,
    required this.enabled,
    required this.onChanged,
  });

  final SituationLine line;
  final TextEditingController controller;
  final bool enabled;
  final _ProgressChanged onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final done = line.progressPercent >= 99.995;
    final moved = line.periodPercent > 0.004;
    final accent = done
        ? colors.success
        : moved
            ? ModuleColors.factures
            : colors.border;
    return PremiumSurfaceCard(
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 5, color: accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            line.label.isEmpty
                                ? 'Ligne sans titre'
                                : line.label,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: colors.title,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatAmount(line.period),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color:
                                moved ? ModuleColors.factures : colors.textSoft,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${formatQuantity(line.quantity)} ${line.unit} × '
                      '${formatAmount(line.unitPrice)} = '
                      '${formatAmount(line.marketTotal)}',
                      style: TextStyle(fontSize: 12.5, color: colors.textSoft),
                    ),
                    Row(children: [
                      Expanded(
                        child: Slider(
                          value: line.progressPercent,
                          min: 0,
                          max: 100,
                          divisions: 20,
                          label: formatPercent(line.progressPercent),
                          onChanged: enabled
                              ? (v) => onChanged(v < line.previousPercent
                                  ? line.previousPercent
                                  : v)
                              : null,
                        ),
                      ),
                      SizedBox(
                        width: 76,
                        child: TextField(
                          controller: controller,
                          enabled: enabled,
                          textAlign: TextAlign.center,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9.,]')),
                          ],
                          decoration: const InputDecoration(
                            isDense: true,
                            suffixText: '%',
                          ),
                          onChanged: (text) {
                            final v = parseDecimal(text);
                            if (v != null) {
                              onChanged(v, fromField: true);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Ligne terminée (100 %)',
                        onPressed:
                            enabled && !done ? () => onChanged(100) : null,
                        icon: Icon(Icons.task_alt,
                            color: done ? colors.success : null),
                      ),
                    ]),
                    Text(
                      'Précédent : ${formatPercent(line.previousPercent)} · '
                      'Cette situation : +${formatPercent(line.periodPercent)}',
                      style: TextStyle(fontSize: 12.5, color: colors.textSoft),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TotalsCard extends StatelessWidget {
  const _TotalsCard({required this.totals});

  final SituationTotals totals;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    Widget row(String label, double value,
            {bool strong = false, Color? color}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(
              child: Text(label,
                  style: TextStyle(
                    color: colors.text,
                    fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
                  )),
            ),
            Text(
              formatAmount(value),
              style: TextStyle(
                color: color ?? colors.text,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ]),
        );
    return PremiumSurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PremiumSectionHeader(title: 'Décompte'),
          const SizedBox(height: 8),
          row('Travaux cumulés HT', totals.cumulativeHt),
          row('Situations précédentes HT', -totals.previousHt),
          const Divider(),
          row('Travaux de cette situation HT', totals.periodHt, strong: true),
          row('TVA ${formatPercent(totals.rate)}', totals.tax),
          row('Montant TTC', totals.periodTtc, strong: true),
          if (totals.retentionPercent > 0)
            row(
                'Retenue de garantie '
                '${formatPercent(totals.retentionPercent)}',
                -totals.retention,
                color: colors.danger),
          if (totals.advanceDeduction > 0)
            row('Remboursement d’avance', -totals.advanceDeduction,
                color: colors.danger),
          const Divider(),
          row('Net à payer', totals.net, strong: true, color: colors.title),
          if (totals.amountPaid > 0) ...[
            row('Déjà encaissé', totals.amountPaid, color: colors.success),
            row('Reste à encaisser', totals.remaining,
                strong: true,
                color: totals.remaining > 0.005 ? colors.warning : null),
          ],
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.net, required this.children});

  final double net;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final amount = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text('Net à payer  ',
            style: TextStyle(fontSize: 12.5, color: colors.textSoft)),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatAmount(net),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: colors.title,
              ),
            ),
          ),
        ),
      ],
    );
    return Material(
      color: colors.surface,
      elevation: 8,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: LayoutBuilder(builder: (context, constraints) {
            // Écran étroit : le montant au-dessus, les boutons en dessous.
            if (constraints.maxWidth < 560) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  amount,
                  if (children.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(children: [
                      for (var i = 0; i < children.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(child: children[i]),
                      ],
                    ]),
                  ],
                ],
              );
            }
            return Row(children: [
              Expanded(child: amount),
              for (final child in children) ...[
                const SizedBox(width: 8),
                child,
              ],
            ]);
          }),
        ),
      ),
    );
  }
}
