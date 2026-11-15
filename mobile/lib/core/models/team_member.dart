enum TeamMemberStatus { actif, inactif, invitation }

class TeamMember {
  final String id;
  final String nom;
  final String prenom;
  final String telephone;
  final String? email;
  final String role;
  final TeamMemberStatus status;
  final String? dateCreation;

  const TeamMember({
    required this.id,
    required this.nom,
    required this.prenom,
    required this.telephone,
    this.email,
    required this.role,
    required this.status,
    this.dateCreation,
  });

  String get fullName => '$prenom $nom'.trim();
}
