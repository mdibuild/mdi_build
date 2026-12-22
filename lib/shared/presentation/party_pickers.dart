import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/client.dart';
import '../../core/models/role_permissions.dart';
import '../../core/models/supplier.dart';
import '../../features/settings/presentation/client_form_dialog.dart';
import '../../features/settings/presentation/providers/clients_providers.dart';
import '../../features/settings/presentation/providers/role_permissions_providers.dart';
import '../../features/settings/presentation/providers/suppliers_providers.dart';
import '../../features/settings/presentation/supplier_form_dialog.dart';
import 'select_with_create.dart';

/// Vrai si le rôle connecté peut créer des clients et des fournisseurs
/// (module « Clients & Fournisseurs » en modification).
bool _canEditContacts(WidgetRef ref) =>
    ref.watch(moduleLevelProvider('contacts')) == PermissionLevel.edit;

/// Liste déroulante « Client » alimentée par la base (fiches clients actives).
///
/// [value] est l'identifiant du client choisi (null = aucun).
/// [onChanged] reçoit aussi la fiche complète (null si « Aucun »).
/// « Nouveau client… » crée la fiche sur place et la sélectionne aussitôt.
class ClientPickerField extends ConsumerWidget {
  const ClientPickerField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = 'Client (base de données)',
    this.enabled = true,
    this.allowCreate = true,
  });

  final String? value;
  final void Function(String? id, Client? client) onChanged;
  final String label;
  final bool enabled;
  final bool allowCreate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canCreate = allowCreate && enabled && _canEditContacts(ref);
    return _PartyDropdown<Client>(
      label: label,
      icon: Icons.person_outline,
      emptyHint: canCreate
          ? 'Aucun client : choisissez « Nouveau client… »'
          : 'Aucun client enregistré (Paramètres → Clients)',
      value: value,
      enabled: enabled,
      async: ref.watch(activeClientsProvider),
      idOf: (c) => c.id,
      nameOf: (c) => c.name,
      subtitleOf: (c) => c.contactName.isNotEmpty ? c.contactName : c.phone,
      onChanged: onChanged,
      createLabel: 'Nouveau client…',
      onCreate: !canCreate
          ? null
          : () async {
              final created = await showDialog<Client>(
                context: context,
                builder: (_) => const ClientFormDialog(),
              );
              if (created != null) {
                onChanged(created.id, created);
              }
            },
    );
  }
}

/// Liste déroulante « Fournisseur » alimentée par la base (fiches actives).
///
/// Si le fournisseur n'existe pas encore, « Nouveau fournisseur… » ouvre la
/// fiche de création sur place ; le fournisseur créé est aussitôt choisi.
class SupplierPickerField extends ConsumerWidget {
  const SupplierPickerField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = 'Fournisseur (base de données)',
    this.enabled = true,
    this.allowCreate = true,
  });

  final String? value;
  final void Function(String? id, Supplier? supplier) onChanged;
  final String label;
  final bool enabled;
  final bool allowCreate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canCreate = allowCreate && enabled && _canEditContacts(ref);
    return _PartyDropdown<Supplier>(
      label: label,
      icon: Icons.local_shipping_outlined,
      emptyHint: canCreate
          ? 'Aucun fournisseur : choisissez « Nouveau fournisseur… »'
          : 'Aucun fournisseur enregistré (Paramètres → Fournisseurs)',
      value: value,
      enabled: enabled,
      async: ref.watch(activeSuppliersProvider),
      idOf: (s) => s.id,
      nameOf: (s) => s.name,
      subtitleOf: (s) => s.contactName.isNotEmpty ? s.contactName : s.phone,
      onChanged: onChanged,
      createLabel: 'Nouveau fournisseur…',
      onCreate: !canCreate
          ? null
          : () async {
              final created = await showDialog<Supplier>(
                context: context,
                builder: (_) => const SupplierFormDialog(),
              );
              if (created != null) {
                onChanged(created.id, created);
              }
            },
    );
  }
}

class _PartyDropdown<T> extends StatelessWidget {
  const _PartyDropdown({
    required this.label,
    required this.icon,
    required this.emptyHint,
    required this.value,
    required this.enabled,
    required this.async,
    required this.idOf,
    required this.nameOf,
    required this.subtitleOf,
    required this.onChanged,
    required this.createLabel,
    this.onCreate,
  });

  final String label;
  final IconData icon;
  final String emptyHint;
  final String? value;
  final bool enabled;
  final AsyncValue<List<T>> async;
  final String Function(T) idOf;
  final String Function(T) nameOf;
  final String Function(T) subtitleOf;
  final void Function(String? id, T? item) onChanged;
  final String createLabel;

  /// Création sur place (la fiche créée est déjà transmise à [onChanged]) ;
  /// null : pas de ligne « Nouveau… ».
  final Future<void> Function()? onCreate;

  @override
  Widget build(BuildContext context) {
    final decoration = InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
    );
    final create = onCreate;
    return async.when(
      loading: () => InputDecorator(
        decoration: decoration,
        child: const LinearProgressIndicator(),
      ),
      error: (error, _) => InputDecorator(
        decoration: decoration.copyWith(errorText: 'Chargement impossible'),
        child: const SizedBox.shrink(),
      ),
      // Une fiche archivée n'est plus dans la liste : elle s'affiche alors
      // « — Aucun — » (SelectWithCreate ignore une valeur inconnue).
      data: (items) => SelectWithCreate<String>(
        value: value,
        decoration: decoration.copyWith(
          helperText: items.isEmpty ? emptyHint : null,
        ),
        createLabel: createLabel,
        onCreate: create == null
            ? null
            : () async {
                await create();
                return null;
              },
        items: [
          const DropdownMenuItem<String>(
            value: null,
            child: Text('— Aucun —'),
          ),
          for (final item in items)
            DropdownMenuItem<String>(
              value: idOf(item),
              child: Text(
                subtitleOf(item).isEmpty
                    ? nameOf(item)
                    : '${nameOf(item)} · ${subtitleOf(item)}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: !enabled
            ? null
            : (id) {
                T? found;
                for (final e in items) {
                  if (idOf(e) == id) {
                    found = e;
                  }
                }
                onChanged(id, found);
              },
      ),
    );
  }
}

/// Raccourcis de contact d'un client ou d'un fournisseur de la base :
/// appeler, écrire un e-mail. N'affiche rien si la fiche est introuvable
/// ou sans coordonnées.
class PartyContactChips extends ConsumerWidget {
  const PartyContactChips.client(this.id, {super.key}) : isClient = true;
  const PartyContactChips.supplier(this.id, {super.key}) : isClient = false;

  final String? id;
  final bool isClient;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = this.id;
    if (id == null) {
      return const SizedBox.shrink();
    }
    String? name;
    String phone = '';
    String email = '';
    if (isClient) {
      final all = [
        ...?ref.watch(activeClientsProvider).value,
        ...?ref.watch(archivedClientsProvider).value,
      ];
      for (final c in all) {
        if (c.id == id) {
          name = c.name;
          phone = c.phone.trim();
          email = c.email.trim();
        }
      }
    } else {
      final all = [
        ...?ref.watch(activeSuppliersProvider).value,
        ...?ref.watch(archivedSuppliersProvider).value,
      ];
      for (final s in all) {
        if (s.id == id) {
          name = s.name;
          phone = s.phone.trim();
          email = s.email.trim();
        }
      }
    }
    if (name == null || (phone.isEmpty && email.isEmpty)) {
      return const SizedBox.shrink();
    }

    Future<void> open(Uri uri) async {
      try {
        if (!await launchUrl(uri)) {
          throw StateError('aucune application');
        }
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Impossible d’ouvrir ${uri.path}')),
          );
        }
      }
    }

    return Wrap(spacing: 8, runSpacing: 6, children: [
      if (phone.isNotEmpty)
        ActionChip(
          avatar: const Icon(Icons.call_outlined, size: 18),
          label: Text(phone),
          tooltip: 'Appeler $name',
          onPressed: () =>
              open(Uri(scheme: 'tel', path: phone.replaceAll(' ', ''))),
        ),
      if (email.isNotEmpty)
        ActionChip(
          avatar: const Icon(Icons.mail_outline, size: 18),
          label: Text(email),
          tooltip: 'Écrire à $name',
          onPressed: () => open(Uri(scheme: 'mailto', path: email)),
        ),
    ]);
  }
}
