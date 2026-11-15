enum UserRole { employee, admin, superadmin }

extension UserRoleX on UserRole {
  String get label => switch (this) {
        UserRole.employee => 'Espace Employé',
        UserRole.admin => 'Espace Admin',
        UserRole.superadmin => 'Super Admin',
      };

  String get description => switch (this) {
        UserRole.employee => 'Pointage et historique',
        UserRole.admin => 'Gestion entreprise',
        UserRole.superadmin => 'Administration globale',
      };
}
