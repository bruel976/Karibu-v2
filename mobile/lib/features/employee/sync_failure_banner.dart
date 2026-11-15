import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart';
import '../../core/providers/pointage_provider.dart';

/// Bandeau signalant des pointages **définitivement refusés** par le serveur.
///
/// Contrepartie indispensable de l'archivage des opérations invalides : sortir
/// une opération de la file de synchronisation évite de bloquer tous les
/// pointages suivants, mais le pointage concerné n'a jamais atteint le serveur
/// et n'entrera donc pas en paie. Le supprimer sans rien dire reviendrait à
/// faire disparaître silencieusement du temps de travail : l'employé doit être
/// averti pour pouvoir ressaisir sa mission.
///
/// Rendu dans le conteneur d'erreur du design system (comme les bannières
/// d'erreur inline du Web).
class SyncFailureBanner extends ConsumerWidget {
  const SyncFailureBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(failedSyncCountProvider).whenOrNull(data: (c) => c) ?? 0;
    if (count == 0) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final label = count == 1
        ? "1 pointage n'a pas pu être enregistré sur le serveur."
        : "$count pointages n'ont pas pu être enregistrés sur le serveur.";

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(KaribuRadius.xl),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.circleAlert, color: scheme.error, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    color: scheme.onErrorContainer,
                    fontSize: 13,
                    height: 18 / 13,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Ils ne seront pas comptés. Prévenez votre responsable et '
                  'ressaisissez la mission concernée.',
                  style: TextStyle(
                      color: scheme.onErrorContainer.withValues(alpha: 0.8),
                      fontSize: 12,
                      height: 16 / 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
