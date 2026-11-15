import '../models/beneficiary.dart';
import 'api_client.dart';

/// API bénéficiaires du tenant (`/tenant/beneficiaries`). L'API parle
/// snake_case anglais (`last_name`, `phone`, `address`) : cette couche traduit
/// les clés françaises encore employées par l'UI (`nom`, `prenom`,
/// `telephone`, `adresse`, statuts `actif`/`inactif`) pour garder les
/// signatures publiques stables.
class BeneficiaryApi {
  BeneficiaryApi(this._client);
  final ApiClient _client;

  Future<List<Beneficiary>> list() async {
    final res =
        await _client.get('/tenant/beneficiaries', query: {'per_page': '200'});
    final list =
        (res['data'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    return list.map(_parse).toList();
  }

  Future<Beneficiary> create(Map<String, dynamic> body) async {
    final res = await _client.post('/tenant/beneficiaries', _translateBody(body));
    return _parse(res['data'] as Map<String, dynamic>);
  }

  Future<Beneficiary> update(String id, Map<String, dynamic> body) async {
    final res = await _client.patch(
        '/tenant/beneficiaries/$id', _translateBody(body));
    return _parse(res['data'] as Map<String, dynamic>);
  }

  Future<void> delete(String id) async {
    await _client.delete('/tenant/beneficiaries/$id');
  }

  /// Dépose la signature de référence du bénéficiaire
  /// (PUT /tenant/beneficiaries/{id}/signature, clé `reference_signature`).
  Future<Beneficiary> setSignatureReference(
      String id, String signatureBase64) async {
    final res = await _client.put('/tenant/beneficiaries/$id/signature', {
      'reference_signature': signatureBase64,
    });
    return _parse(res['data'] as Map<String, dynamic>);
  }
}

/// Traduit un corps de requête bénéficiaire issu de l'UI vers les clés
/// réelles de la validation Laravel. Les clés déjà réelles passent telles
/// quelles.
Map<String, dynamic> _translateBody(Map<String, dynamic> body) {
  const keys = {
    'nom': 'last_name',
    'prenom': 'first_name',
    'telephone': 'phone',
    'adresse': 'address',
    'signatureReference': 'reference_signature',
  };
  final out = <String, dynamic>{};
  body.forEach((key, value) {
    final target = keys[key] ?? key;
    if (target == 'status') {
      out[target] = value == 'inactif'
          ? 'inactive'
          : value == 'actif'
              ? 'active'
              : value;
      return;
    }
    out[target] = value;
  });
  return out;
}

Beneficiary _parse(Map<String, dynamic> j) {
  final s = j['status'] as String?;
  return Beneficiary(
    id: (j['id'] as String?) ?? '',
    tenantId: (j['tenant_id'] as String?) ?? '',
    nom: (j['last_name'] as String?) ?? '',
    prenom: (j['first_name'] as String?) ?? '',
    telephone: (j['phone'] as String?) ?? '',
    adresse: (j['address'] as String?) ?? '',
    notes: (j['notes'] as String?) ?? '',
    signatureReference: j['reference_signature'] as String?,
    status: s == 'inactive' ? BeneficiaryStatus.inactif : BeneficiaryStatus.actif,
  );
}
