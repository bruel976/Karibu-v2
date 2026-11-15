enum BeneficiaryStatus { actif, inactif }

extension BeneficiaryStatusX on BeneficiaryStatus {
  String get label => switch (this) {
        BeneficiaryStatus.actif => 'Actif',
        BeneficiaryStatus.inactif => 'Inactif',
      };
}

class Beneficiary {
  final String id;
  final String tenantId;
  final String nom;
  final String prenom;
  final String telephone;
  final String adresse;
  final String notes;
  final String? signatureReference;
  final BeneficiaryStatus status;

  const Beneficiary({
    required this.id,
    required this.tenantId,
    required this.nom,
    required this.prenom,
    required this.telephone,
    required this.adresse,
    this.notes = '',
    this.signatureReference,
    this.status = BeneficiaryStatus.actif,
  });

  bool get hasSignatureReference =>
      signatureReference != null && signatureReference!.isNotEmpty;

  String get fullName => '$prenom $nom';
}
