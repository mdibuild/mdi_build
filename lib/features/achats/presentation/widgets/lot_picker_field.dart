import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/presentation/select_with_create.dart';
import '../providers/purchases_providers.dart';

/// Corps d'état proposés d'office, dans l'ordre habituel d'un chantier.
const kCorpsEtatCourants = <String>[
  'Installation de chantier',
  'Terrassement',
  'Gros œuvre',
  'Maçonnerie',
  'Charpente',
  'Couverture',
  'Étanchéité',
  'Isolation',
  'Plâtrerie / Cloisons',
  'Faux plafond',
  'Menuiserie bois',
  'Menuiserie aluminium / PVC',
  'Serrurerie / Ferronnerie',
  'Plomberie / Sanitaire',
  'Chauffage / Climatisation',
  'Électricité',
  'Courants faibles',
  'Carrelage / Faïence',
  'Revêtements de sol',
  'Peinture',
  'VRD',
  'Aménagements extérieurs',
  'Divers',
];

/// Clé de comparaison : « gros oeuvre » et « Gros œuvre » sont le même lot.
String lotKey(String value) {
  const accents = {
    'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', //
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
    'î': 'i', 'ï': 'i', 'í': 'i', //
    'ô': 'o', 'ö': 'o', 'ó': 'o', //
    'ù': 'u', 'û': 'u', 'ü': 'u', 'ú': 'u', //
    'ç': 'c', 'œ': 'oe', 'æ': 'ae', //
  };
  final buffer = StringBuffer();
  for (final char in value.trim().toLowerCase().split('')) {
    buffer.write(accents[char] ?? char);
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ');
}

/// Lots proposés, en deux groupes sans doublon :
/// - `used` : ceux que l'entreprise utilise déjà (ordre alphabétique), avec
///   [extra] (saisis à l'instant) et [current] (lot de l'achat ouvert, gardé
///   tel quel pour ne rien changer en silence) ;
/// - `common` : les autres corps d'état courants, dans l'ordre du chantier.
({List<String> used, List<String> common}) lotOptions({
  required Iterable<String> usedLots,
  Iterable<String> extra = const [],
  String? current,
}) {
  final seen = <String>{};
  final used = <String>[];

  void addUsed(String raw) {
    final value = raw.trim();
    if (value.isNotEmpty && seen.add(lotKey(value))) {
      used.add(value);
    }
  }

  // Le lot de l'achat ouvert d'abord : son écriture (« gros oeuvre ») est
  // celle qui reste, même si la liste courante l'écrit autrement.
  addUsed(current ?? '');
  final named = <String, String>{
    for (final lot in kCorpsEtatCourants) lotKey(lot): lot,
  };
  // Un lot déjà utilisé prend l'écriture soignée de la liste courante.
  for (final raw in [...usedLots, ...extra]) {
    addUsed(named[lotKey(raw)] ?? raw);
  }
  used.sort((a, b) => lotKey(a).compareTo(lotKey(b)));

  final common = [
    for (final lot in kCorpsEtatCourants)
      if (!seen.contains(lotKey(lot))) lot,
  ];
  return (used: used, common: common);
}

/// Liste « Lot / corps d'état » : un lot courant, un lot déjà utilisé, ou
/// « Nouveau lot… » pour en saisir un autre sur place.
class LotPickerField extends ConsumerStatefulWidget {
  const LotPickerField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  ConsumerState<LotPickerField> createState() => _LotPickerFieldState();
}

class _LotPickerFieldState extends ConsumerState<LotPickerField> {
  static const _usedTitle = '__titre_vos_lots__';
  static const _commonTitle = '__titre_lots_courants__';

  /// Lots saisis dans ce formulaire, pas encore enregistrés dans un achat.
  final List<String> _created = [];

  ({List<String> used, List<String> common}) _options() {
    final purchases = ref.watch(activePurchasesProvider).value ?? const [];
    return lotOptions(
      usedLots: purchases.map((p) => p.lot),
      extra: _created,
      current: widget.value,
    );
  }

  /// Saisie d'un nouveau lot ; un lot déjà proposé (même écrit autrement)
  /// est repris au lieu d'être créé en double.
  Future<String?> _create(List<String> options) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _NewLotDialog(),
    );
    if (!mounted || name == null || name.trim().isEmpty) {
      return null;
    }
    final key = lotKey(name);
    final chosen = options.firstWhere(
      (o) => lotKey(o) == key,
      orElse: () => name.trim(),
    );
    if (!options.contains(chosen)) {
      setState(() => _created.add(chosen));
    }
    return chosen;
  }

  @override
  Widget build(BuildContext context) {
    final groups = _options();
    final options = [...groups.used, ...groups.common];
    final value = widget.value?.trim() ?? '';

    return SelectWithCreate<String>(
      value: value.isEmpty ? null : value,
      hint: const Text('Choisir un lot'),
      decoration: const InputDecoration(
        labelText: 'Lot / corps d’état',
        prefixIcon: Icon(Icons.work_outline),
      ),
      createLabel: 'Nouveau lot…',
      onCreate: () => _create(options),
      items: [
        if (groups.used.isNotEmpty) ...[
          dropdownSectionTitle(_usedTitle, 'VOS LOTS'),
          for (final option in groups.used) _item(option),
        ],
        if (groups.common.isNotEmpty) ...[
          dropdownSectionTitle(_commonTitle, 'CORPS D’ÉTAT COURANTS'),
          for (final option in groups.common) _item(option),
        ],
      ],
      onChanged: widget.onChanged,
    );
  }
}

DropdownMenuItem<String> _item(String lot) => DropdownMenuItem<String>(
      value: lot,
      child: Text(lot, overflow: TextOverflow.ellipsis),
    );

/// Saisie du nom d'un nouveau lot.
class _NewLotDialog extends StatefulWidget {
  const _NewLotDialog();

  @override
  State<_NewLotDialog> createState() => _NewLotDialogState();
}

class _NewLotDialogState extends State<_NewLotDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isNotEmpty) {
      Navigator.of(context).pop(name);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nouveau lot'),
      content: SizedBox(
        width: 420,
        child: TextField(
          controller: _controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Nom du lot / corps d’état',
            hintText: 'Ex. : Piscine, Ascenseur, Cuisine équipée',
            prefixIcon: Icon(Icons.work_outline),
          ),
          onSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (context, text, _) => ElevatedButton.icon(
            onPressed: text.text.trim().isEmpty ? null : _submit,
            icon: const Icon(Icons.check),
            label: const Text('Ajouter'),
          ),
        ),
      ],
    );
  }
}
