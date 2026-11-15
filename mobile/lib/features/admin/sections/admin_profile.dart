import 'package:flutter/material.dart';

import '../../../shared/widgets/account_profile_section.dart';

class AdminProfileSection extends StatelessWidget {
  const AdminProfileSection({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Gérez vos informations personnelles et votre sécurité.',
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
