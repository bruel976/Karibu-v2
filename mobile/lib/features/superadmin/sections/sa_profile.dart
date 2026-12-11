import 'package:flutter/material.dart';

import '../../../shared/widgets/account_profile_section.dart';

/// Profil super-admin : délègue tout à [AccountProfileSection] (déjà migré au
/// design system Karibu Dagoni). Section sans Scaffold rendue dans le shell
/// superadmin (IndexedStack) : widget scrollable, padding horizontal 16.
class SaProfile extends StatelessWidget {
  const SaProfile({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Gérez votre profil super-admin et votre mot de passe.',
          style: TextStyle(
            fontSize: 14,
            height: 20 / 14,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        const AccountProfileSection(),
      ],
    );
  }
}
