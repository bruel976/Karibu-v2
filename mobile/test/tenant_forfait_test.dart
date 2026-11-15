import 'package:flutter_test/flutter_test.dart';

import 'package:karibu_dagoni/core/models/forfait.dart';
import 'package:karibu_dagoni/core/models/tenant.dart';

/// Réponse type de `GET /admin/tenants` : le forfait n'est qu'un slug, le
/// backend n'expose ni prix ni quotas ici.
Map<String, dynamic> tenantJson({required String forfait}) => {
      'id': 't1',
      'nom': 'Association Mlezi',
      'siret': '12345678900012',
      'adresse': '12 rue de Mamoudzou, 97600',
      'contact': {
        'nom': 'Jean Dupont',
        'email': 'contact@example.com',
        'telephone': '0639112233',
      },
      'forfait': forfait,
      'employesCount': 40,
      'status': 'active',
      'dateCreation': '2026-01-05',
      'dateExpiration': '2027-01-05',
      'mrr': 180,
    };

/// Réponse type de `GET /forfaits` pour un super admin : catalogue libre,
/// forfaits désactivés inclus.
final catalogueJson = <Map<String, dynamic>>[
  {
    'id': 'starter',
    'nom': 'Starter',
    'prix': 29,
    'maxEmployes': 5,
    'admins': 2,
    'actif': true,
    'ordre': 1,
  },
  {
    'id': 'asso_2026',
    'nom': 'Associatif 2026',
    'prix': 180,
    'maxEmployes': 60,
    'admins': 5,
    'actif': true,
    'ordre': 2,
  },
  {
    'id': 'legacy-pro',
    'nom': 'Pro (historique)',
    'prix': 49,
    'maxEmployes': 15,
    'admins': 3,
    'actif': false,
    'ordre': 3,
  },
];

void main() {
  group('Tenant.fromJson — le forfait est un slug libre', () {
    test('un forfait custom survit à fromJson sans devenir starter', () {
      final t = Tenant.fromJson(tenantJson(forfait: 'asso_2026'));
      expect(t.forfait, 'asso_2026');
      expect(t.forfait, isNot('starter'));
    });

    test('aller-retour fromJson / toJson : le slug est préservé tel quel', () {
      final t = Tenant.fromJson(tenantJson(forfait: 'asso_2026'));
      final round = Tenant.fromJson(t.toJson());
      expect(round.forfait, 'asso_2026');
      expect(t.toJson()['forfait'], 'asso_2026');
      // Les autres champs ne sont pas perdus au passage.
      expect(round.nom, 'Association Mlezi');
      expect(round.employesCount, 40);
      expect(round.status, TenantStatus.active);
      expect(round.contact.email, 'contact@example.com');
    });

    test('un slug arbitraire non conventionnel est conservé', () {
      for (final slug in ['x', 'forfait-sur-mesure-2027', 'a_b-c9']) {
        expect(Tenant.fromJson(tenantJson(forfait: slug)).forfait, slug);
      }
    });

    test('forfait absent ou vide : chaîne vide, pas de repli sur un forfait',
        () {
      final missing = Tenant.fromJson({'id': 't1', 'nom': 'Sans forfait'});
      expect(missing.forfait, isEmpty);

      final blank = Tenant.fromJson(tenantJson(forfait: '   '));
      expect(blank.forfait, isEmpty);
    });
  });

  group('ForfaitCatalog — croisement slug / catalogue serveur', () {
    final catalog = ForfaitCatalog.fromList(catalogueJson);

    test('libellé et quota justes pour un forfait custom', () {
      final t = Tenant.fromJson(tenantJson(forfait: 'asso_2026'));
      expect(catalog.labelFor(t.forfait), 'Associatif 2026');
      expect(catalog.maxEmployesFor(t.forfait), 60);
    });

    test('un forfait désactivé reste lisible, avec son vrai quota', () {
      final t = Tenant.fromJson(tenantJson(forfait: 'legacy-pro'));
      expect(catalog.labelFor(t.forfait), 'Pro (historique)');
      expect(catalog.maxEmployesFor(t.forfait), 15);
      expect(catalog.isInactive(t.forfait), isTrue);
      // Non assignable, mais toujours présent dans le catalogue complet.
      expect(catalog.assignables.map((f) => f.id), isNot(contains('legacy-pro')));
      expect(catalog.all.map((f) => f.id), contains('legacy-pro'));
    });

    test('forfait absent du catalogue : lisible, sans plantage ni repli', () {
      final t = Tenant.fromJson(tenantJson(forfait: 'forfait_supprime'));
      final label = catalog.labelFor(t.forfait);
      expect(label, 'Forfait Supprime');
      expect(label, isNot('Starter'));
      expect(catalog.isInactive(t.forfait), isFalse);
    });

    test('quota d\'un forfait inconnu : null, jamais celui d\'un autre', () {
      expect(catalog.maxEmployesFor('forfait_supprime'), isNull);
      expect(catalog.maxEmployesFor(''), isNull);
      // Le quota de starter ne fuit pas sur les slugs inconnus.
      expect(catalog.maxEmployesFor('starter'), 5);
      expect(catalog.maxEmployesFor('sTaRtEr'), isNull);
    });

    test('catalogue vide (échec réseau) : aucun quota, libellé = slug', () {
      const empty = ForfaitCatalog.empty;
      expect(empty.isEmpty, isTrue);
      expect(empty.assignables, isEmpty);
      expect(empty.maxEmployesFor('asso_2026'), isNull);
      expect(empty.labelFor('asso_2026'), 'Asso 2026');
      expect(empty.labelFor(''), 'Aucun forfait');
    });

    test('entrées sans id ignorées, tri par ordre puis nom', () {
      final c = ForfaitCatalog.fromList([
        {'nom': 'Sans identifiant', 'prix': 10},
        ...catalogueJson,
      ]);
      expect(c.all.length, 3);
      expect(c.all.map((f) => f.id), ['starter', 'asso_2026', 'legacy-pro']);
    });

    test('quota absent de la réponse : null plutôt que 0', () {
      final c = ForfaitCatalog.fromList([
        {'id': 'sur_mesure', 'nom': 'Sur mesure', 'prix': 0},
      ]);
      expect(c.maxEmployesFor('sur_mesure'), isNull);
      expect(c['sur_mesure']!.prixLabel, 'Sur devis');
      expect(c['asso_2026'], isNull);
    });
  });

  group('Présentation', () {
    test('prixLabel : 0 € vaut « sur devis »', () {
      expect(
        Forfait.fromJson({'id': 'a', 'nom': 'A', 'prix': 0}).prixLabel,
        'Sur devis',
      );
      expect(
        Forfait.fromJson({'id': 'b', 'nom': 'B', 'prix': 180}).prixLabel,
        '180 €/mois',
      );
    });

    test('nom manquant : repli sur le slug humanisé, pas sur un autre forfait',
        () {
      expect(Forfait.fromJson({'id': 'asso_2026'}).nom, 'Asso 2026');
    });

    test('forfaitColor est stable, déterministe et défini pour tout slug', () {
      expect(forfaitColor('asso_2026'), forfaitColor('asso_2026'));
      expect(forfaitColor('asso_2026'), isNot(forfaitColor('starter')));
      // Un slug inconnu ou vide ne plante pas.
      expect(forfaitColor(''), isNotNull);
      expect(forfaitColor('forfait_supprime'), isNotNull);
    });
  });
}
