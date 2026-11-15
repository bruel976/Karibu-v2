import 'package:flutter/material.dart';

/// Shows a confirmation dialog before logging the user out.
///
/// Returns `true` if the user confirmed the logout, `false` (or `null`
/// coerced to `false`) otherwise. Callers perform the actual logout.
Future<bool> confirmLogout(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Se déconnecter ?'),
      content: const Text(
        'Voulez-vous vraiment vous déconnecter de votre compte ?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(ctx).colorScheme.error,
            foregroundColor: Theme.of(ctx).colorScheme.onError,
          ),
          child: const Text('Se déconnecter'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
