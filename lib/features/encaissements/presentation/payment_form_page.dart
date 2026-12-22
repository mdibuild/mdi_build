import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_palette_colors.dart';
import '../../../core/models/payment.dart';
import '../../../core/models/project.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/utils/number_input.dart';
import '../../../shared/presentation/party_pickers.dart';
import '../../../shared/presentation/premium_ui.dart';
import '../../projects/presentation/providers/current_profile_provider.dart';
import '../../projects/presentation/providers/projects_providers.dart';
import '../../projects/presentation/providers/selected_project_provider.dart';
import '../../settings/presentation/providers/clients_providers.dart';
import 'payment_ui.dart';
import 'payments_providers.dart';
import 'receipt_actions.dart';
import '../../../shared/presentation/project_create_action.dart';
import '../../../shared/presentation/select_with_create.dart';

/// Ouvre la saisie d'un encaissement (nouveau, ou [payment] à modifier).
/// [kind] et [targetId] présélectionnent la pièce réglée. Renvoie
/// l'encaissement enregistré, ou null.
Future<Payment?> openPaymentForm(
  BuildContext context, {
  Payment? payment,
  String? projectId,
  PaymentTargetKind? kind,
  String? targetId,
}) =>
    Navigator.of(context).push<Payment>(MaterialPageRoute(
      builder: (_) => PaymentFormPage(
        payment: payment,
        projectId: projectId,
        initialKind: kind,
        initialTargetId: targetId,
      ),
    ));

class PaymentFormPage extends ConsumerStatefulWidget {
  const PaymentFormPage({
    super.key,
    this.payment,
    this.projectId,
    this.initialKind,
    this.initialTargetId,
  });

  final Payment? payment;
  final String? projectId;
  final PaymentTargetKind? initialKind;
  final String? initialTargetId;

  @override
  ConsumerState<PaymentFormPage> createState() => _PaymentFormPageState();
}

class _PaymentFormPageState extends ConsumerState<PaymentFormPage> {
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  final _bank = TextEditingController();
  final _payer = TextEditingController();
  final _notes = TextEditingController();

  String? _projectId;
  late PaymentTargetKind _kind;
  String? _targetId;
  late DateTime _date;
  PaymentMethod _method = PaymentMethod.especes;
  String? _clientId;
  bool _clientChosen = false;

  /// Le montant a été saisi : il n'est plus proposé automatiquement.
  bool _amountTouched = false;
  bool _saving = false;

  /// Pièce dont le montant et le client ont déjà été proposés.
  String? _prefilledFor;

  Payment? get _editing => widget.payment;

  @override
  void initState() {
    super.initState();
    final p = widget.payment;
    final today = DateTime.now();
    if (p != null) {
      _projectId = p.projectId;
      _kind = p.targetKind;
      _targetId = p.invoiceId ?? p.situationId ?? p.quoteId;
      _date = p.date;
      _method = p.method;
      _amount.text = formatDecimal(p.amount, maxDecimals: 2);
      _amountTouched = true;
      _reference.text = p.reference;
      _bank.text = p.bank;
      _payer.text = p.payerName;
      _notes.text = p.notes;
      _clientId = p.clientId;
      _clientChosen = true;
    } else {
      _projectId = widget.projectId;
      _kind = widget.initialKind ??
          (widget.initialTargetId == null
              ? PaymentTargetKind.invoice
              : PaymentTargetKind.none);
      _targetId = widget.initialTargetId;
      _date = DateTime(today.year, today.month, today.day);
      if (_projectId == null) {
        _loadSelectedProject();
      }
    }
  }

  Future<void> _loadSelectedProject() async {
    final project = await ref.read(selectedProjectProvider.future);
    if (mounted && _projectId == null && project != null) {
      setState(() => _projectId = project.id);
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    _bank.dispose();
    _payer.dispose();
    _notes.dispose();
    super.dispose();
  }

  /// Ce qui reste à régler sur la pièce choisie, en comptant comme non
  /// payé l'ancien montant de l'encaissement modifié.
  double? _remainingFor(PaymentTarget? target) {
    if (target == null || _kind == PaymentTargetKind.quote) {
      return null;
    }
    final old = _editing;
    final back = old != null &&
            (old.invoiceId == target.id || old.situationId == target.id)
        ? old.amount
        : 0.0;
    final r = target.total - target.paid + back;
    return r < 0.005 ? 0 : r;
  }

  void _chooseTarget(PaymentTarget? target) {
    _prefilledFor = target?.id;
    setState(() {
      _targetId = target?.id;
      if (target != null && !_clientChosen) {
        _clientId = target.clientId;
      }
      final remaining = _remainingFor(target);
      if (!_amountTouched && remaining != null && remaining > 0) {
        _amount.text = formatDecimal(remaining, maxDecimals: 2);
      }
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _date = picked);
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _save(PaymentTargets? targets, Project? project) async {
    final projectId = _projectId;
    if (projectId == null) {
      _snack('Choisissez le chantier.');
      return;
    }
    final amount = parseDecimal(_amount.text);
    if (amount == null || amount <= 0) {
      _snack('Saisissez le montant reçu.');
      return;
    }
    if (_kind != PaymentTargetKind.none && _targetId == null) {
      _snack('Choisissez la pièce réglée, ou « Sans pièce ».');
      return;
    }
    final target = _kind == PaymentTargetKind.none
        ? null
        : targets?.of(_kind).where((t) => t.id == _targetId).firstOrNull;
    final remaining = _remainingFor(target);
    if (remaining != null && amount > remaining + 0.005) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Montant supérieur au reste à payer'),
          content: Text('Il reste ${formatAmount(remaining)} à régler sur '
              'cette pièce. Enregistrer ${formatAmount(amount)} quand même ?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Corriger'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      );
      if (ok != true) {
        return;
      }
    }

    setState(() => _saving = true);
    try {
      final profile = await ref.read(currentProfileProvider.future);
      if (profile == null) {
        throw StateError('Profil introuvable.');
      }
      final clientId =
          _clientChosen ? _clientId : (_clientId ?? project?.clientId);
      final draft = Payment(
        id: _editing?.id ?? '',
        companyId: _editing?.companyId ?? profile.companyId,
        projectId: projectId,
        clientId: clientId,
        invoiceId: _kind == PaymentTargetKind.invoice ? _targetId : null,
        situationId: _kind == PaymentTargetKind.situation ? _targetId : null,
        quoteId: _kind == PaymentTargetKind.quote ? _targetId : null,
        number: _editing?.number ?? '',
        date: _date,
        amount: amount,
        method: _method,
        reference: _method.referenceLabel == null ? '' : _reference.text,
        bank: _bank.text,
        payerName: _payer.text,
        notes: _notes.text,
        createdBy: _editing?.createdBy ?? profile.id,
        createdAt: _editing?.createdAt,
      );
      final repo = ref.read(paymentsRepositoryProvider);
      final saved =
          draft.isSaved ? await repo.update(draft) : await repo.create(draft);
      invalidatePaymentData(ref, saved.projectId);
      final previousProject = _editing?.projectId;
      if (previousProject != null && previousProject != saved.projectId) {
        invalidatePaymentData(ref, previousProject);
      }
      if (!mounted) {
        return;
      }
      await _offerReceipt(saved);
      if (mounted) {
        Navigator.of(context).pop(saved);
      }
    } catch (error) {
      if (mounted) {
        _snack('Enregistrement impossible : $error');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  /// Après l'enregistrement : imprimer ou envoyer le reçu tout de suite.
  Future<void> _offerReceipt(Payment saved) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheetContext) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Encaissement enregistré',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text('Reçu ${saved.number} · ${formatAmount(saved.amount)}'),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () =>
                      printOrShareReceipt(context, ref, saved, share: true),
                  icon: const Icon(Icons.send_outlined),
                  label: const Text('Envoyer le reçu au client'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () =>
                      printOrShareReceipt(context, ref, saved, share: false),
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('Imprimer le reçu'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: const Text('Terminer'),
                ),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final projects = ref.watch(projectsProvider).value ?? const <Project>[];
    final projectId = _projectId;
    final project = projects.where((p) => p.id == projectId).firstOrNull;
    final targetsAsync = projectId == null
        ? null
        : ref.watch(projectPaymentTargetsProvider(projectId));
    final targets = targetsAsync?.value;
    final choices = [
      for (final t in targets?.of(_kind) ?? const <PaymentTarget>[])
        if (t.open || t.id == _targetId) t,
    ];
    final target = choices.where((t) => t.id == _targetId).firstOrNull;
    final remaining = _remainingFor(target);
    // Ouvert depuis une facture ou une situation : montant et client
    // proposés dès que la pièce est lue.
    if (target != null && _editing == null && _prefilledFor != target.id) {
      _prefilledFor = target.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _chooseTarget(target);
        }
      });
    }
    final clients = ref.watch(activeClientsProvider).value ?? const [];
    final effectiveClientId =
        _clientChosen ? _clientId : (_clientId ?? project?.clientId);
    final clientName =
        clients.where((c) => c.id == effectiveClientId).firstOrNull?.name ??
            project?.clientName ??
            '';

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing == null
            ? 'Nouvel encaissement'
            : 'Encaissement ${_editing!.number}'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          PremiumSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PremiumSectionHeader(title: 'Chantier et pièce réglée'),
                const SizedBox(height: 12),
                SelectWithCreate<String>(
                  value: projectId,
                  createLabel: 'Nouveau projet…',
                  onCreate: newProjectAction(context, ref),
                  decoration: const InputDecoration(
                    labelText: 'Chantier',
                    prefixIcon: Icon(Icons.apartment_outlined),
                  ),
                  items: [
                    for (final p in projects)
                      DropdownMenuItem(
                        value: p.id,
                        child: Text(p.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (id) => setState(() {
                    _projectId = id;
                    _targetId = null;
                  }),
                ),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final k in PaymentTargetKind.values)
                    ChoiceChip(
                      label: Text(k.label),
                      selected: _kind == k,
                      onSelected: (_) => setState(() {
                        _kind = k;
                        _targetId = null;
                      }),
                    ),
                ]),
                if (_kind != PaymentTargetKind.none) ...[
                  const SizedBox(height: 12),
                  if (targetsAsync != null && targetsAsync.isLoading)
                    const LinearProgressIndicator()
                  else if (choices.isEmpty)
                    Text(
                      projectId == null
                          ? 'Choisissez d’abord le chantier.'
                          : 'Aucune pièce à encaisser de ce type sur ce '
                              'chantier.',
                      style: TextStyle(color: colors.textSoft),
                    )
                  else
                    DropdownButtonFormField<String>(
                      key: ValueKey('target:$_kind:$projectId:$_targetId'),
                      initialValue: target?.id,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: _kind.label,
                        prefixIcon: const Icon(Icons.receipt_long_outlined),
                      ),
                      items: [
                        for (final t in choices)
                          DropdownMenuItem(
                            value: t.id,
                            child: Text(
                              _kind == PaymentTargetKind.quote
                                  ? capitalizeFirst(t.label)
                                  : '${capitalizeFirst(t.label)} · reste '
                                      '${formatAmount(t.remaining)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (id) => _chooseTarget(
                          choices.where((t) => t.id == id).firstOrNull),
                    ),
                  if (target != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _kind == PaymentTargetKind.quote
                          ? 'Montant du devis : ${formatAmount(target.total)} TTC'
                          : 'Montant ${formatAmount(target.total)} · déjà '
                              'réglé ${formatAmount(target.paid)} · reste '
                              '${formatAmount(remaining ?? 0)}',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, color: colors.text),
                    ),
                  ],
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          PremiumSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PremiumSectionHeader(title: 'Paiement'),
                const SizedBox(height: 12),
                TextField(
                  controller: _amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => _amountTouched = true,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800),
                  decoration: const InputDecoration(
                    labelText: 'Montant reçu (DA)',
                    prefixIcon: Icon(Icons.payments_outlined),
                  ),
                ),
                if (remaining != null && remaining > 0.005)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => setState(() {
                        _amount.text = formatDecimal(remaining, maxDecimals: 2);
                        _amountTouched = true;
                      }),
                      child: Text('Solde : ${formatAmount(remaining)}'),
                    ),
                  ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.event_outlined),
                    label: Text('Reçu le ${formatDay(_date)}'),
                  ),
                ),
                const SizedBox(height: 14),
                Text('Mode de paiement',
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: colors.text)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final m in PaymentMethod.values)
                    ChoiceChip(
                      avatar: Icon(paymentMethodIcon(m), size: 18),
                      label: Text(m.label),
                      selected: _method == m,
                      onSelected: (_) => setState(() => _method = m),
                    ),
                ]),
                if (_method.referenceLabel != null) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _reference,
                    decoration: InputDecoration(
                      labelText: _method.referenceLabel,
                      prefixIcon: const Icon(Icons.tag),
                    ),
                  ),
                ],
                if (_method.hasBank) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _bank,
                    decoration: const InputDecoration(
                      labelText: 'Banque',
                      prefixIcon: Icon(Icons.account_balance_outlined),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          PremiumSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PremiumSectionHeader(title: 'Client et reçu'),
                const SizedBox(height: 12),
                ClientPickerField(
                  label: 'Client',
                  value: effectiveClientId,
                  onChanged: (id, _) => setState(() {
                    _clientId = id;
                    _clientChosen = true;
                  }),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _payer,
                  decoration: InputDecoration(
                    labelText: 'Reçu de (imprimé sur le reçu)',
                    hintText: clientName.isEmpty ? null : clientName,
                    helperText: clientName.isEmpty
                        ? null
                        : 'Vide : « $clientName » sera imprimé.',
                    prefixIcon: const Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _notes,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Objet ou remarque (imprimé sur le reçu)',
                    prefixIcon: Icon(Icons.notes_outlined),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _saving ? null : () => _save(targets, project),
            icon: _saving
                ? const PremiumButtonProgress()
                : const Icon(Icons.save_outlined),
            label: Text(_saving
                ? 'Enregistrement…'
                : _editing == null
                    ? 'Enregistrer l’encaissement'
                    : 'Enregistrer les modifications'),
          ),
        ],
      ),
    );
  }
}
