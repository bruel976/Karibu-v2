import 'package:flutter_test/flutter_test.dart';

import 'package:karibu_dagoni/core/models/forfait.dart';
import 'package:karibu_dagoni/core/models/tenant.dart';

/// Réponse type de `GET /admin/tenants` : le forfait n'est qu'un slug
/// (`plan_id`), le backend n'expose ni prix ni quotas ici. Les clés sont celles
/// de l'API Laravel (anglais) : le mobile ne traduit pas le contrat.
Map<String, dynamic> tenantJson({required String forfait}) => {
      'id': 't1',
      'name': 'Association Mlezi',
      'siret': '12345678900012',
      'address': '12 rue de Mamoudzou, 97600',
      'contactUser': {
        'first_name': 'Jean',
        'last_name': 'Dupont',
        'email': 'contact@example.com',
        'phone': '0639112233',
      },
      'plan_id': forfait,
      'status': 'active',
      'created_at': '2026-01-05',
      'expires_on': '2027-01-05',
      // `mrr` est sérialisé en chaîne décimale par l'API.
      'mrr': '180.00',
    };

/// Réponse type de `GET /plans` pour un super admin : catalogue libre,
/// forfaits désactivés inclus. La grille Laravel ne porte ni quota d'employés
/// ni ordre d'affichage : seuls ces champs arrivent réellement.
final catalogueJson = <Map<String, dynamic>>[
  {
    'id': 'starter',
    'name': 'Starter',
    'monthly_price': '29.00',
    'is_active': true,
  },
  {
    'id': 'asso_2026',
    'name': 'Associatif 2026',
    'monthly_price': '180.00',
    'is_active': true,
  },
  {
    'id': 'legacy-pro',
    'name': 'Pro (historique)',
    'monthly_price': '49.00',
    'is_active': false,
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
      expect(t.toJson()['plan_id'], 'asso_2026');
      // Les autres champs ne sont pas perdus au passage.
      expect(round.nom, 'Association Mlezi');
      // La liste admin ne compte plus les employés : null, jamais inventé.
      expect(round.employesCount, isNull);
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
      final missing = Tenant.fromJson({'id': 't1', 'name': 'Sans forfait'});
      expect(missing.forfait, isEmpty);

      final blank = Tenant.fromJson(tenantJson(forfait: '   '));
      expect(blank.forfait, isEmpty);
    });
  });

  group('ForfaitCatalog — croisement slug / catalogue serveur', () {
    final catalog = ForfaitCatalog.fromList(catalogueJson);

    test('libellé juste pour un forfait custom', () {
      final t = Tenant.fromJson(tenantJson(forfait: 'asso_2026'));
      expect(catalog.labelFor(t.forfait), 'Associatif 2026');
    });

    test('un forfait désactivé reste lisible dans le catalogue complet', () {
      final t = Tenant.fromJson(tenantJson(forfait: 'legacy-pro'));
      expect(catalog.labelFor(t.forfait), 'Pro (historique)');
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

    test('quota : la grille Laravel n\'en porte plus — null pour tout slug', () {
      // Le champ existe pour l'avenir, mais aucune réponse ne le renseigne :
      // on n'affiche rien plutôt qu'un quota inventé.
      expect(catalog.maxEmployesFor('asso_2026'), isNull);
      expect(catalog.maxEmployesFor('starter'), isNull);
      expect(catalog.maxEmployesFor('forfait_supprime'), isNull);
      expect(catalog.maxEmployesFor(''), isNull);
    });

    test('catalogue vide (échec réseau) : libellé = slug humanisé', () {
      const empty = ForfaitCatalog.empty;
      expect(empty.isEmpty, isTrue);
      expect(empty.assignables, isEmpty);
      expect(empty.maxEmployesFor('asso_2026'), isNull);
      expect(empty.labelFor('asso_2026'), 'Asso 2026');
      expect(empty.labelFor(''), 'Aucun forfait');
    });

    test('entrées sans id ignorées, tri par nom', () {
      final c = ForfaitCatalog.fromList([
        {'name': 'Sans identifiant', 'monthly_price': '10.00'},
        ...catalogueJson,
      ]);
      expect(c.all.length, 3);
      // Pas d'ordre serveur : le tri retombe sur le nom.
      expect(c.all.map((f) => f.id), ['asso_2026', 'legacy-pro', 'starter']);
    });

    test('prix : chaîne décimale parsée en euros entiers', () {
      expect(catalog['starter']!.prix, 29);
      expect(catalog['asso_2026']!.prix, 180);
    });
  });

  group('Présentation', () {
    test('prixLabel : 0 € vaut « sur devis »', () {
      expect(
        Forfait.fromJson({'id': 'a', 'name': 'A', 'monthly_price': '0.00'}).prixLabel,
        'Sur devis',
      );
      expect(
        Forfait.fromJson({'id': 'b', 'name': 'B', 'monthly_price': '180.00'}).prixLabel,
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
