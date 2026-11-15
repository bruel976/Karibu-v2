import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart';
import '../../core/models/pointage.dart';
import '../../core/providers/pointage_provider.dart';
import '../../core/utils/civil_time.dart';

/// Hour (24h) after which the reminder banner becomes visible.
/// Heure civile de Mayotte : sur un appareil resté sur un autre fuseau, le
/// rappel apparaîtrait une à deux heures trop tôt ou trop tard.
const int _kReminderHourThreshold = 17;

/// Bandeau d'avertissement persistant rappelant à l'employé de pointer son
/// départ — rendu dans le ton warning-container du design system Web.
///
/// Visible when:
/// - an arrivée exists for today,
/// - no départ has been recorded yet,
/// - the current hour is ≥ [_kReminderHourThreshold].
///
/// The user can dismiss the banner for the current session.
class DepartureReminderBanner extends ConsumerStatefulWidget {
  final String employeeId;

  const DepartureReminderBanner({super.key, required this.employeeId});

  @override
  ConsumerState<DepartureReminderBanner> createState() =>
      _DepartureReminderBannerState();
}

class _DepartureReminderBannerState
    extends ConsumerState<DepartureReminderBanner> {
  bool _dismissed = false;

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return const SizedBox.shrink();

    final pointage = ref.watch(todayPointageProvider(widget.employeeId));
    if (!_shouldShow(pointage)) return const SizedBox.shrink();

    final extras = context.karibu;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: extras.warningContainer,
        borderRadius: BorderRadius.circular(KaribuRadius.xl),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.triangleAlert,
              color: extras.onWarningContainer, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "N'oubliez pas de pointer votre départ !",
                  style: TextStyle(
                    color: extras.onWarningContainer,
                    fontSize: 13,
                    height: 18 / 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 36,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      textStyle: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                    onPressed: () => context.push('/employee/depart'),
                    child: const Text('Pointer maintenant'),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Masquer le rappel',
            icon: Icon(LucideIcons.x, color: extras.onWarningContainer, size: 18),
            onPressed: () => setState(() => _dismissed = true),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  bool _shouldShow(Pointage? pointage) {
    if (pointage == null) return false;
    if (pointage.arrivee == null) return false;
    if (pointage.depart != null) return false;
    return civilHour() >= _kReminderHourThreshold;
  }
}
