import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mdi_build/core/enums/entity_type.dart';
import 'package:mdi_build/core/enums/user_role.dart';
import 'package:mdi_build/core/models/app_user.dart';
import 'package:mdi_build/core/models/client.dart';
import 'package:mdi_build/core/models/role_permissions.dart';
import 'package:mdi_build/features/projects/presentation/providers/current_profile_provider.dart';
import 'package:mdi_build/features/settings/data/clients_repository.dart';
import 'package:mdi_build/features/settings/presentation/client_form_dialog.dart';
import 'package:mdi_build/features/settings/presentation/providers/clients_providers.dart';
import 'package:mdi_build/features/settings/presentation/providers/role_permissions_providers.dart';
import 'package:mdi_build/shared/presentation/party_pickers.dart';
import 'package:mdi_build/shared/presentation/select_with_create.dart';

/// Liste de projets en mémoire, avec « Nouveau projet… ».
class _Host extends StatefulWidget {
  const _Host({required this.onCreate});

  final Future<String?> Function()? onCreate;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  final projects = {'p1': 'Villa Hydra'};
  String? value = 'p1';

  @override
  Widget build(BuildContext context) {
    return SelectWithCreate<String>(
      value: value,
      createLabel: 'Nouveau projet…',
      decoration: const InputDecoration(labelText: 'Projet'),
      onCreate: widget.onCreate == null
          ? null
          : () async {
              final id = await widget.onCreate!();
              if (id != null) {
                setState(() => projects[id] = 'Immeuble Oran');
              }
              return id;
            },
      items: [
        for (final e in projects.entries)
          DropdownMenuItem(value: e.key, child: Text(e.value)),
      ],
      onChanged: (v) => setState(() => value = v),
    );
  }
}

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: child)),
  ));
}

Finder _shown(String text) => find.descendant(
      of: find.byWidgetPredicate((w) => w is DropdownButtonFormField),
      matching: find.text(text),
    );

Client _client(String id, String name) => Client(
      id: id,
      companyId: 'c1',
      name: name,
      contactName: '',
      phone: '',
      email: '',
      address: '',
      entityType: EntityType.entreprise,
      legalNif: '',
      legalNis: '',
      legalRc: '',
      legalArticleImposition: '',
      notes: '',
      isArchived: false,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

class _ClientsRepo implements ClientsRepository {
  final clients = [_client('k1', 'Sonatrach')];

  @override
  Future<Client> createClient(Client entry) async {
    final created = _client('k-new', entry.name);
    clients.add(created);
    return created;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('« Nouveau… » : la fiche créée est aussitôt sélectionnée',
      (tester) async {
    await _pump(tester, _Host(onCreate: () async => 'p2'));
    expect(_shown('Villa Hydra'), findsOneWidget);

    await tester.tap(find.text('Villa Hydra'));
    await tester.pumpAndSettle();
    expect(find.text('Nouveau projet…'), findsWidgets);
    await tester.tap(find.text('Nouveau projet…').last);
    await tester.pumpAndSettle();

    expect(_shown('Immeuble Oran'), findsOneWidget);
    expect(_shown('Nouveau projet…'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('« Nouveau… » annulé : la liste revient sur le choix d’avant',
      (tester) async {
    await _pump(tester, _Host(onCreate: () async => null));
    await tester.tap(find.text('Villa Hydra'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nouveau projet…').last);
    await tester.pumpAndSettle();

    expect(_shown('Villa Hydra'), findsOneWidget);
    expect(_shown('Nouveau projet…'), findsNothing);
  });

  testWidgets('sans droit de création : pas de ligne « Nouveau… »',
      (tester) async {
    await _pump(tester, const _Host(onCreate: null));
    await tester.tap(find.text('Villa Hydra'));
    await tester.pumpAndSettle();
    expect(find.text('Nouveau projet…'), findsNothing);
  });

  testWidgets('Client : « Nouveau client… » crée la fiche et la sélectionne',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _ClientsRepo();
    String? chosenId;
    Client? chosen;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentProfileProvider.overrideWith((ref) async => const AppUser(
              id: 'u1',
              companyId: 'c1',
              email: '',
              fullName: 'Med',
              role: UserRole.directeur,
            )),
        rolePermissionsProvider
            .overrideWith((ref) async => const RolePermissions()),
        clientsRepositoryProvider.overrideWithValue(repo),
        activeClientsProvider.overrideWith((ref) async => [...repo.clients]),
        archivedClientsProvider.overrideWith((ref) async => const []),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ClientPickerField(
              value: chosenId,
              onChanged: (id, client) => setState(() {
                chosenId = id;
                chosen = client;
              }),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('— Aucun —'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nouveau client…').last);
    await tester.pumpAndSettle();
    expect(find.byType(ClientFormDialog), findsOneWidget);

    await tester.enterText(
        find.widgetWithText(TextField, 'Nom / raison sociale'), 'Cosider');
    final save = find.descendant(
        of: find.byType(ClientFormDialog), matching: find.text('Enregistrer'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(ClientFormDialog),
        matching: find.text('Enregistrer')));
    await tester.pumpAndSettle();

    expect(find.byType(ClientFormDialog), findsNothing);
    expect(chosenId, 'k-new');
    expect(chosen?.name, 'Cosider');
    expect(_shown('Cosider'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
