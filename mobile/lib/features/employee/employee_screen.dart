import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart';
import '../../core/models/pointage.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/providers/pointage_provider.dart';
import '../../shared/widgets/app_snackbars.dart';
import '../../shared/widgets/departure_reminder.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/karibu_button.dart';
import '../../shared/widgets/press_scale.dart';
import '../../shared/widgets/status_badge.dart';
import 'sync_failure_banner.dart';

/// « Accueil » de l'espace employé — rendu DANS [EmployeeShell] (header pill +
/// barre de navigation fournis par la coquille).
///
/// Pensé pour des utilisateurs à faible littératie / peu à l'aise avec le
/// smartphone : une salutation, une carte de statut du jour, un gros bouton
/// « Pointer » et un accès à la feuille de suivi mensuelle.
class EmployeeScreen extends ConsumerWidget {
  const EmployeeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final auth = ref.watch(authProvider).whenOrNull(data: (s) => s);
    final meId = ref.watch(currentEmployeeIdProvider);
    final status = ref.watch(todayStatusProvider(meId));
    final todayPointage = ref.watch(todayPointageProvider(meId));
    final hasDepart = todayPointage?.depart != null;

    final rawName = auth?.displayName?.trim();
    final displayName =
        rawName != null && rawName.isNotEmpty ? rawName : 'Mon compte';
    // Extrait un « prénom » de « Prénom Nom » pour la salutation.
    final firstName = displayName.split(RegExp(r'\s+')).first;

    return Column(
      children: [
        const SyncFailureBanner(),
        DepartureReminderBanner(employeeId: meId),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Bonjour $firstName',
                    style: Theme.of(context).textTheme.headlineLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Bienvenue sur votre espace de pointage',
                    style: TextStyle(
                      fontSize: 12,
                      height: 16 / 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _StatusCard(
                    status: status,
                    arriveeTime: todayPointage?.arrivee?.time,
                    departTime: todayPointage?.depart?.time,
                    onRefresh: () {
                      ref.read(pointagesProvider.notifier).refresh();
                      showKaribuSnackBar(
                        context,
                        message: 'Synchronisation…',
                        duration: const Duration(seconds: 1),
                      );
                    },
                  ),
                  const SizedBox(height: 36),
                  Center(
                    child: _PointerButton(
                      status: status,
                      hasDepart: hasDepart,
                      onTap: () => _onPointer(context, status),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: Text(
                      _hintForStatus(status),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        height: 18 / 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),
                  KaribuButton(
                    label: 'Voir ma feuille de suivi',
                    variant: KaribuButtonVariant.glass,
                    icon: LucideIcons.calendarDays,
                    onPressed: () => context.push('/employee/feuille'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _onPointer(BuildContext context, PointageStatus status) {
    switch (status) {
      case PointageStatus.nonCommence:
      case PointageStatus.termine:
        // Démarre une nouvelle mission (multi-pointage).
        context.push('/employee/arrivee');
        break;
      case PointageStatus.enCours:
      case PointageStatus.anomalie:
        context.push('/employee/depart');
        break;
    }
  }

  String _hintForStatus(PointageStatus status) {
    switch (status) {
      case PointageStatus.nonCommence:
      case PointageStatus.termine:
        return 'Appuyez pour enregistrer votre arrivée';
      case PointageStatus.enCours:
        return 'Appuyez pour enregistrer votre départ';
      case PointageStatus.anomalie:
        return 'Anomalie signalée — vous pouvez pointer votre départ';
    }
  }
}

/// Libellé court du statut (badge).
String _badgeLabelFor(PointageStatus status) {
  switch (status) {
    case PointageStatus.nonCommence:
      return 'Prêt à pointer';
    case PointageStatus.enCours:
      return 'En cours';
    case PointageStatus.termine:
      return 'Terminé';
    case PointageStatus.anomalie:
      return 'Anomalie';
  }
}

StatusTone _badgeToneFor(PointageStatus status) {
  switch (status) {
    case PointageStatus.nonCommence:
      return StatusTone.neutral;
    case PointageStatus.enCours:
      return StatusTone.info;
    case PointageStatus.termine:
      return StatusTone.success;
    case PointageStatus.anomalie:
      return StatusTone.error;
  }
}

/// Phrase descriptive du statut.
String _statusLabel(PointageStatus status) {
  switch (status) {
    case PointageStatus.nonCommence:
      return 'Vous êtes prêt à pointer';
    case PointageStatus.enCours:
      return 'Mission en cours';
    case PointageStatus.termine:
      return 'Mission terminée — nouvelle arrivée possible';
    case PointageStatus.anomalie:
      return 'Anomalie signalée';
  }
}

/// Carte « statut du jour » : badge de statut, description, heures
/// d'arrivée/départ du pointage en cours et action de rafraîchissement.
class _StatusCard extends StatelessWidget {
  final PointageStatus status;
  final String? arriveeTime;
  final String? departTime;
  final VoidCallback onRefresh;

  const _StatusCard({
    required this.status,
    required this.arriveeTime,
    required this.departTime,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Statut du jour',
                  style: TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              KaribuIconButton(
                tooltip: 'Actualiser',
                icon: LucideIcons.refreshCw,
                size: 18,
                onPressed: onRefresh,
              ),
            ],
          ),
          const SizedBox(height: 8),
          StatusBadge(
            label: _badgeLabelFor(status),
            tone: _badgeToneFor(status),
          ),
          const SizedBox(height: 10),
          Text(
            _statusLabel(status),
            style: TextStyle(
              fontSize: 14,
              height: 20 / 14,
              fontWeight: FontWeight.w500,
              color: scheme.onSurface,
            ),
          ),
          if (arriveeTime != null || departTime != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (arriveeTime != null)
                  _TimePill(icon: LucideIcons.mapPin, label: 'Arrivée $arriveeTime'),
                if (departTime != null)
                  _TimePill(icon: LucideIcons.clock, label: 'Départ $departTime'),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TimePill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _TimePill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: extras.glass,
        borderRadius: KaribuRadius.full,
        border: Border.fromBorderSide(BorderSide(color: extras.glassBorder)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: scheme.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              fontWeight: FontWeight.w500,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

/// Gros bouton d'action « Pointer » : cercle primary à dégradé radial avec
/// halo lumineux. Désactivé (journée terminée) : surface neutre, sans halo.
class _PointerButton extends StatelessWidget {
  final PointageStatus status;
  final bool hasDepart;
  final VoidCallback onTap;

  const _PointerButton({
    required this.status,
    required this.hasDepart,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final disabled = status == PointageStatus.termine ||
        (status == PointageStatus.anomalie && hasDepart);
    final fg = disabled ? scheme.onSurfaceVariant : scheme.onPrimary;

    return PressScale(
      onTap: disabled ? null : onTap,
      child: AnimatedContainer(
        duration: AppDurations.dropdown,
        curve: AppCurves.easeOut,
        width: 180,
        height: 180,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: disabled ? scheme.surfaceContainerHighest : null,
          gradient: disabled
              ? null
              : RadialGradient(
                  center: const Alignment(-0.35, -0.45),
                  radius: 1.0,
                  colors: [
                    scheme.primary,
                    scheme.primary,
                    scheme.primaryContainer,
                  ],
                  stops: const [0.0, 0.55, 1.0],
                ),
          boxShadow: disabled
              ? null
              : [
                  BoxShadow(
                    color: scheme.primary.withValues(alpha: 0.3),
                    blurRadius: 40,
                  ),
                ],
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.fingerprint, size: 44, color: fg),
              const SizedBox(height: 10),
              Text(
                disabled ? 'Terminé' : 'Pointer',
                style: TextStyle(
                  fontSize: 16,
                  height: 20 / 16,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
