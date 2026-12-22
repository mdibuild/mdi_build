import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mdi_build/app/theme/app_palette.dart';
import 'package:mdi_build/app/theme/app_palette_colors.dart';
import 'package:mdi_build/core/enums/entity_type.dart';
import 'package:mdi_build/core/enums/user_role.dart';
import 'package:mdi_build/core/models/app_user.dart';
import 'package:mdi_build/core/models/purchase.dart';
import 'package:mdi_build/core/models/role_permissions.dart';
import 'package:mdi_build/core/models/supplier.dart';
import 'package:mdi_build/features/achats/presentation/providers/purchases_providers.dart';
import 'package:mdi_build/features/achats/presentation/widgets/lot_picker_field.dart';
import 'package:mdi_build/features/achats/presentation/widgets/purchase_form.dart';
import 'package:mdi_build/features/projects/presentation/providers/current_profile_provider.dart';
import 'package:mdi_build/features/settings/data/suppliers_repository.dart';
import 'package:mdi_build/features/settings/presentation/providers/role_permissions_providers.dart';
import 'package:mdi_build/features/settings/presentation/providers/suppliers_providers.dart';
import 'package:mdi_build/features/settings/presentation/supplier_form_dialog.dart';

Supplier _supplier(String id, String name) => Supplier(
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

Purchase _purchase(String id, String lot) => Purchase.fromMap({
      'id': id,
      'company_id': 'c1',
      'project_id': 'p1',
      'title': 'Achat $id',
      'lot': lot,
      'created_at': '2026-12-01T08:00:00Z',
      'updated_at': '2026-12-01T08:00:00Z',
    });

/// Base de fournisseurs en mémoire : la création ajoute la fiche à la liste.
class _SuppliersRepo implements SuppliersRepository {
  final suppliers = [_supplier('s1', 'Lafarge')];

  @override
  Future<Supplier> createSupplier(Supplier entry) async {
    final created = _supplier('s-new', entry.name);
    suppliers.add(created);
    return created;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<List<PurchaseFormValue>> _pumpForm(
  WidgetTester tester, {
  UserRole role = UserRole.directeur,
  RolePermissions permissions = const RolePermissions(),
  _SuppliersRepo? repo,
}) async {
  tester.view.physicalSize = const Size(1280, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final suppliers = repo ?? _SuppliersRepo();
  final submitted = <PurchaseFormValue>[];
  final container = ProviderContainer(overrides: [
    currentProfileProvider.overrideWith((ref) async => AppUser(
          id: 'u1',
          companyId: 'c1',
          email: '',
          fullName: 'Med',
          role: role,
        )),
    rolePermissionsProvider.overrideWith((ref) async => permissions),
    suppliersRepositoryProvider.overrideWithValue(suppliers),
    activeSuppliersProvider
        .overrideWith((ref) async => [...suppliers.suppliers]),
    archivedSuppliersProvider.overrideWith((ref) async => const []),
    activePurchasesProvider.overrideWith((ref) async => [
          _purchase('a1', 'Piscine'),
          _purchase('a2', 'gros oeuvre'),
        ]),
  ]);
  addTearDown(container.dispose);

  final palette = appPalettes[AppPaletteId.clair]!;
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: ThemeData(extensions: [resolvePaletteColors(palette)]),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('Nouvel achat'),
                  content: SizedBox(
                    width: 760,
                    child: PurchaseForm(
                      projectOptions: const [
                        DropdownMenuItem(
                            value: 'p1', child: Text('Villa Hydra')),
                      ],
                      onSubmit: (value) async => submitted.add(value),
                    ),
                  ),
                ),
              ),
              child: const Text('Ouvrir'),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('Ouvrir'));
  await tester.pumpAndSettle();
  return submitted;
}

Finder _field(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((w) => w is DropdownButtonFormField),
    );

void main() {
  test('lots : vos lots en tête, puis les corps d’état courants, sans doublon',
      () {
    final options =
        lotOptions(usedLots: ['Piscine', 'gros oeuvre', ' ', 'Piscine']);
    // « gros oeuvre » déjà utilisé : repris avec l'écriture de la liste.
    expect(options.used, ['Gros œuvre', 'Piscine']);
    expect(options.common.first, 'Installation de chantier');
    expect(options.common, isNot(contains('Gros œuvre')));

    // L'écriture de l'achat ouvert est gardée telle quelle.
    final editing = lotOptions(
        usedLots: const ['Gros œuvre'], current: 'gros oeuvre');
    expect(editing.used, ['gros oeuvre']);
    expect([...editing.used, ...editing.common],
        isNot(contains('Gros œuvre')));
  });

  testWidgets(
      'nouvel achat : lot et fournisseur choisis ou créés sur place',
      (tester) async {
    final repo = _SuppliersRepo();
    final submitted = await _pumpForm(tester, repo: repo);

    // Lot : liste des corps d'état + lots déjà utilisés + « Nouveau lot… ».
    await tester.tap(_field('Lot / corps d’état'));
    await tester.pumpAndSettle();
    expect(find.text('Nouveau lot…'), findsWidgets);
    expect(find.text('VOS LOTS'), findsWidgets);
    expect(find.text('CORPS D’ÉTAT COURANTS'), findsWidgets);
    expect(find.text('Gros œuvre'), findsWidgets);
    expect(find.text('Piscine'), findsWidgets);
    expect(find.text('gros oeuvre'), findsNothing);
    await tester.tap(find.text('Nouveau lot…').last);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Nom du lot / corps d’état'),
        'Ascenseur');
    // Le bouton « Ajouter » s'active une fois le nom saisi.
    await tester.pump();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Ajouter'));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: _field('Lot / corps d’état'), matching: find.text('Ascenseur')),
        findsOneWidget);

    // Fournisseur absent : on le crée sans quitter l'achat.
    await tester.tap(_field('Fournisseur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nouveau fournisseur…').last);
    await tester.pumpAndSettle();
    expect(find.byType(SupplierFormDialog), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, 'Nom / raison sociale'), 'Cosider');
    await tester.tap(find.descendant(
        of: find.byType(SupplierFormDialog),
        matching: find.text('Enregistrer')));
    await tester.pumpAndSettle();
    expect(find.byType(SupplierFormDialog), findsNothing);
    expect(repo.suppliers.map((s) => s.name), contains('Cosider'));
    expect(
        find.descendant(
            of: _field('Fournisseur'), matching: find.text('Cosider')),
        findsOneWidget);

    // Enregistrement de l'achat avec ce lot et ce fournisseur.
    await tester.enterText(
        find.widgetWithText(TextField, 'Titre de l’achat'), 'Cabine');
    await tester.tap(_field('Projet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Villa Hydra').last);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Article'), 'Cabine ascenseur');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Enregistrer'));
    await tester.pumpAndSettle();

    expect(submitted, hasLength(1));
    expect(submitted.single.lot, 'Ascenseur');
    expect(submitted.single.supplierId, 's-new');
    expect(tester.takeException(), isNull);
  });

  testWidgets('sans droit sur les fournisseurs : pas de création sur place',
      (tester) async {
    await _pumpForm(
      tester,
      role: UserRole.acheteur,
      permissions: const RolePermissions({
        'acheteur': {'contacts': PermissionLevel.read},
      }),
    );
    await tester.tap(_field('Fournisseur'));
    await tester.pumpAndSettle();
    expect(find.text('Lafarge'), findsWidgets);
    expect(find.text('Nouveau fournisseur…'), findsNothing);
  });
}
