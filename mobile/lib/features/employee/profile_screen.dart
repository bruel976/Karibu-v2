import 'package:flutter/material.dart';

import '../../shared/widgets/account_profile_section.dart';

/// Profil employé — rendu DANS [EmployeeShell] (header + navigation fournis
/// par la coquille). Le corps est le composant partagé [AccountProfileSection]
/// (infos personnelles, mot de passe, déconnexion), également utilisé par les
/// espaces admin et super-admin : une seule implémentation du profil de compte.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: const AccountProfileSection(showLogoutButton: true),
        ),
      ),
    );
  }
}
