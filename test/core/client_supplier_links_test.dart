import 'package:flutter_test/flutter_test.dart';

import 'package:mdi_build/core/enums/entity_type.dart';
import 'package:mdi_build/core/models/project.dart';
import 'package:mdi_build/core/models/project_quote.dart';
import 'package:mdi_build/core/models/purchase.dart';
import 'package:mdi_build/core/services/party_details.dart';
import 'package:mdi_build/features/reports/domain/report_builder.dart';
import 'package:mdi_build/features/reports/domain/report_period.dart';

const _ts = '2026-10-05T12:00:00Z';

Purchase _purchase(String id, {String? supplierId}) => Purchase.fromMap({
      'id': id,
      'company_id': 'c1',
      'project_id': 'p1',
      'title': 'Achat $id',
      'lot': 'Gros œuvre',
      'notes': '',
      'status': 'commande',
      'supplier_id': supplierId,
      'created_at': _ts,
      'updated_at': _ts,
    });

ProjectQuote _quote(String id, {String? clientId}) => ProjectQuote.fromMap({
      'id': id,
      'company_id': 'c1',
      'project_id': 'p1',
      'title': 'Devis $id',
      'mode': 'piece',
      'status': 'envoye',
      'unit_price_walls': 0,
      'unit_price_ceiling': 0,
      'client_id': clientId,
      'created_at': '2026-10-05T10:00:00',
      'updated_at': '2026-10-05T10:00:00',
    });

void main() {
  final october =
      ReportPeriod.custom(DateTime(2026, 10, 1), DateTime(2026, 10, 31));

  test('le lien est lu, enregistré et peut être vidé', () {
    final project = Project.fromMap({
      'id': 'p1',
      'company_id': 'c1',
      'name': 'Villa',
      'client_name': 'M. Benali',
      'client_id': 'cl1',
    });
    expect(project.clientId, 'cl1');
    expect(project.toInsertMap()['client_id'], 'cl1');
    expect(project.toUpdateMap()['client_id'], 'cl1');
    expect(project.copyWith(name: 'X').clientId, 'cl1');
    final cleared = project.copyWith(clientId: null);
    expect(cleared.clientId, isNull);
    expect(cleared.toUpdateMap().containsKey('client_id'), isTrue);

    final purchase = _purchase('a1', supplierId: 's1');
    expect(purchase.toUpdateMap()['supplier_id'], 's1');
    expect(purchase.copyWith(supplierId: 's2').supplierId, 's2');
  });

  ReportContext ctx(ReportNames names) => ReportContext(
        period: october,
        names: names,
        allProjects: false,
        today: DateTime(2026, 10, 20),
      );

  test('achats : fournisseur affiché et répartition par fournisseur', () {
    final r = buildPurchasesReport(
      [
        _purchase('a1', supplierId: 's1'),
        _purchase('a2', supplierId: 's1'),
        _purchase('a3'),
      ],
      const {},
      ctx(const ReportNames(suppliers: {'s1': 'Cosider Matériaux'})),
    );
    final main = r.tables.first;
    expect(
        main.rows.where((row) => row.contains('Cosider Matériaux')).length, 2);
    final bySupplier = r.tables.firstWhere((t) => t.title == 'Par fournisseur');
    final counts = {for (final row in bySupplier.rows) row[0]: row[1]};
    expect(counts['Cosider Matériaux'], '2');
    expect(counts['Non renseigné'], '1');
  });

  test('devis : client du devis, sinon celui du projet', () {
    final r = buildQuotesReport(
      [_quote('q1', clientId: 'cl2'), _quote('q2')],
      const {},
      ctx(const ReportNames(
        clients: {'cl2': 'Client devis'},
        projectClients: {'p1': 'Client projet'},
      )),
    );
    final clients = [for (final row in r.tables.first.rows) row[2]];
    expect(clients, ['Client devis', 'Client projet']);
  });

  test('coordonnées : champs vides omis, identifiants légaux pour entreprise',
      () {
    final lines = partyDetailLines(
      contactName: 'Karim',
      phone: '0555 00 00 00',
      email: '',
      address: 'Alger',
      entityType: EntityType.entreprise,
      legalNif: '123',
      legalNis: '',
      legalRc: 'RC9',
      legalArticleImposition: '',
    );
    expect(lines, [
      'Contact : Karim',
      'Alger',
      'Tél. : 0555 00 00 00',
      'NIF : 123',
      'RC : RC9',
    ]);
    final particulier = partyDetailLines(
      contactName: '',
      phone: '',
      email: '',
      address: '',
      entityType: EntityType.particulier,
      legalNif: '123',
      legalNis: '',
      legalRc: '',
      legalArticleImposition: '',
    );
    expect(particulier, isEmpty);
  });
}
