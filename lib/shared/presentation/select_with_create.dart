import 'package:flutter/material.dart';

/// Liste déroulante avec, en tête, une ligne « ⊕ Nouveau… » qui crée la
/// fiche sur place (projet, client, fournisseur…) puis la sélectionne.
///
/// - [onCreate] ouvre la fiche de création et renvoie la valeur de la fiche
///   créée (null si l'on annule). Sans [onCreate] (rôle sans droit d'écriture),
///   la ligne « Nouveau… » n'apparaît pas.
/// - Une [value] absente de [items] (fiche archivée, liste en rechargement)
///   n'est pas affichée, au lieu de faire planter la liste.
class SelectWithCreate<T> extends StatefulWidget {
  const SelectWithCreate({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.decoration = const InputDecoration(),
    this.createLabel = 'Nouveau…',
    this.onCreate,
    this.hint,
    this.selectedItemBuilder,
    this.validator,
    this.menuMaxHeight = 420,
    this.isDense = false,
    this.style,
    this.borderRadius,
    this.dropdownColor,
    this.icon,
  });

  final T? value;
  final List<DropdownMenuItem<T>> items;

  /// null : liste désactivée.
  final ValueChanged<T?>? onChanged;
  final InputDecoration decoration;
  final String createLabel;
  final Future<T?> Function()? onCreate;
  final Widget? hint;
  final DropdownButtonBuilder? selectedItemBuilder;
  final FormFieldValidator<T>? validator;
  final double? menuMaxHeight;

  /// Apparence (barre d'outils compacte…), transmise telle quelle.
  final bool isDense;
  final TextStyle? style;
  final BorderRadius? borderRadius;
  final Color? dropdownColor;
  final Widget? icon;

  @override
  State<SelectWithCreate<T>> createState() => _SelectWithCreateState<T>();
}

/// Valeur interne de la ligne « Nouveau… » (jamais renvoyée à l'appelant).
const Object _createToken = _CreateToken();

class _CreateToken {
  const _CreateToken();
}

class _SelectWithCreateState<T> extends State<SelectWithCreate<T>> {
  /// Change après la fiche de création : la liste quitte la ligne
  /// « Nouveau… » et revient sur la valeur choisie (ou l'ancienne).
  int _resetCount = 0;
  bool _creating = false;

  Future<void> _create() async {
    final onCreate = widget.onCreate;
    if (onCreate == null || _creating) {
      return;
    }
    _creating = true;
    T? created;
    try {
      created = await onCreate();
    } finally {
      _creating = false;
    }
    if (!mounted) {
      return;
    }
    setState(() => _resetCount++);
    if (created != null) {
      widget.onChanged?.call(created);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canCreate = widget.onCreate != null && widget.onChanged != null;
    final known = widget.value != null &&
        widget.items.any((item) => item.value == widget.value);
    final selectedItemBuilder = widget.selectedItemBuilder;

    return DropdownButtonFormField<Object?>(
      key: ValueKey(_resetCount),
      initialValue: known ? widget.value : null,
      isExpanded: true,
      menuMaxHeight: widget.menuMaxHeight,
      isDense: widget.isDense,
      style: widget.style,
      borderRadius: widget.borderRadius,
      dropdownColor: widget.dropdownColor,
      icon: widget.icon,
      hint: widget.hint,
      decoration: widget.decoration,
      validator: widget.validator == null
          ? null
          : (value) => widget.validator!(value is T ? value : null),
      selectedItemBuilder: selectedItemBuilder == null
          ? null
          : (context) => [
                if (canCreate) const SizedBox.shrink(),
                ...selectedItemBuilder(context),
              ],
      items: [
        if (canCreate)
          DropdownMenuItem<Object?>(
            value: _createToken,
            child: CreateEntryLabel(widget.createLabel),
          ),
        for (final item in widget.items)
          DropdownMenuItem<Object?>(
            value: item.value,
            enabled: item.enabled,
            onTap: item.onTap,
            alignment: item.alignment,
            child: item.child,
          ),
      ],
      onChanged: widget.onChanged == null
          ? null
          : (value) {
              if (identical(value, _createToken)) {
                _create();
                return;
              }
              widget.onChanged!(value as T?);
            },
    );
  }
}

/// Libellé « ⊕ Nouveau… » d'une liste déroulante, dans la couleur d'accent.
class CreateEntryLabel extends StatelessWidget {
  const CreateEntryLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Row(
      children: [
        Icon(Icons.add_circle_outline, size: 20, color: accent),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: accent, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

/// Intertitre non sélectionnable d'une liste (« VOS LOTS »…). [value] doit
/// être unique dans la liste et ne jamais servir de vraie valeur.
DropdownMenuItem<T> dropdownSectionTitle<T>(T value, String label) =>
    DropdownMenuItem<T>(
      value: value,
      enabled: false,
      child: Builder(
        builder: (context) => Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: Theme.of(context).hintColor,
              ),
        ),
      ),
    );

