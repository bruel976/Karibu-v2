import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart';
import '../../core/models/pointage.dart';
import '../../core/providers/pointage_provider.dart';
import '../../core/utils/civil_time.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/karibu_button.dart';
import '../../shared/widgets/kpi_card.dart';
import '../../shared/widgets/pointage_calendar.dart';
import '../../shared/widgets/states.dart';

/// Feuille de suivi mensuelle — rendue DANS [EmployeeShell] (le header et la
/// navigation sont fournis par la coquille ; pas de bouton retour global).
class FeuilleScreen extends ConsumerWidget {
  const FeuilleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final meId = ref.watch(currentEmployeeIdProvider);
    final all = ref.watch(employeePointagesProvider(meId));
    // Mois civil de Mayotte : `p.date` est un jour civil mahorais. Filtrer sur le
    // mois de l'appareil ferait sortir de la feuille les pointages du 1er (ou du
    // dernier) jour du mois — des heures manquantes pour l'employé.
    final month = civilMonth();
    final monthStart = civilMonthStart();
    final monthItems = all.where((p) => p.date.startsWith(month)).toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    final totalMinutes =
        monthItems.fold<int>(0, (a, p) => a + p.dureeMinutes);

    final stats = _computeStats(monthItems, monthStart);

    final monthLabel = toBeginningOfSentenceCase(
        DateFormat('MMMM y', 'fr_FR').format(monthStart));

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Mois de $monthLabel',
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Aperçu de vos interventions',
              style: TextStyle(
                fontSize: 12,
                height: 16 / 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.3,
              children: [
                KpiTile(
                  label: 'Jours travaillés',
                  value: '${stats.joursPresent}',
                  icon: LucideIcons.circleCheck,
                  tone: KpiTone.secondary,
                ),
                KpiTile(
                  label: 'Absences',
                  value: '${stats.joursAbsent}',
                  icon: LucideIcons.calendarX,
                  tone: KpiTone.error,
                ),
                KpiTile(
                  label: 'Total heures',
                  value: stats.totalHeures,
                  icon: LucideIcons.clock,
                  tone: KpiTone.primary,
                ),
                KpiTile(
                  label: 'Moyenne / jour',
                  value: stats.moyenneJour,
                  icon: LucideIcons.trendingUp,
                  tone: KpiTone.tertiary,
                ),
              ],
            ),
            const SizedBox(height: 16),
            GlassCard(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
              child: PointageCalendar(pointages: monthItems),
            ),
            const SizedBox(height: 16),
            if (monthItems.isEmpty)
              const KaribuEmptyState(
                icon: LucideIcons.calendarDays,
                title: 'Aucune intervention ce mois-ci',
                message:
                    'Vos pointages apparaîtront ici dès votre première mission.',
              )
            else
              _TimesheetCard(items: monthItems, totalMinutes: totalMinutes),
            const SizedBox(height: 22),
            KaribuButton(
              label: 'Signer la feuille de temps',
              icon: LucideIcons.penLine,
              onPressed: monthItems.isEmpty
                  ? null
                  : () => context.push('/employee/feuille/signer'),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Stats helpers ──────────────────────────────────────────────────────────

class _MonthStats {
  final int joursPresent;
  final int joursAbsent;
  final int anomalies;
  final String totalHeures;
  final String moyenneJour;

  const _MonthStats({
    required this.joursPresent,
    required this.joursAbsent,
    required this.anomalies,
    required this.totalHeures,
    required this.moyenneJour,
  });
}

/// Count week-days (Mon–Fri) from the 1st of [month] up to today (inclusive).
/// « Aujourd'hui » est le jour civil de Mayotte : dans un fuseau situé à
/// l'ouest, le compteur perdrait un jour ouvré et gonflerait les absences.
int _weekDaysUpToToday(DateTime month) {
  final today = civilDate();
  final lastDay = (month.year == today.year && month.month == today.month)
      ? today.day
      : DateTime(month.year, month.month + 1, 0).day;
  var count = 0;
  for (var d = 1; d <= lastDay; d++) {
    final wd = DateTime(month.year, month.month, d).weekday;
    if (wd <= 5) count++;
  }
  return count;
}

/// [monthStart] est le 1er du mois civil de Mayotte (cf. `civilMonthStart`).
_MonthStats _computeStats(List<Pointage> items, DateTime monthStart) {
  final joursPresent =
      items.where((p) => p.arrivee != null).length;
  final anomalies =
      items.where((p) => p.status == PointageStatus.anomalie).length;
  final totalMins = items.fold<int>(0, (a, p) => a + p.dureeMinutes);
  final workDays = _weekDaysUpToToday(monthStart);
  final joursAbsent = (workDays - joursPresent).clamp(0, workDays);
  final moyMins = joursPresent > 0 ? (totalMins / joursPresent).round() : 0;

  return _MonthStats(
    joursPresent: joursPresent,
    joursAbsent: joursAbsent,
    anomalies: anomalies,
    totalHeures: _fmtMinutes(totalMins),
    moyenneJour: _fmtMinutes(moyMins),
  );
}

String _fmtMinutes(int mins) {
  if (mins == 0) return '0h00';
  final h = mins ~/ 60;
  final m = mins % 60;
  return '${h}h${m.toString().padLeft(2, '0')}';
}

// ─── Table des heures ───────────────────────────────────────────────────────

/// Détail des pointages du mois en lignes adaptées au mobile, avec la ligne
/// Total mise en surbrillance primary/10 %.
class _TimesheetCard extends StatelessWidget {
  final List<Pointage> items;
  final int totalMinutes;
  const _TimesheetCard({required this.items, required this.totalMinutes});

  String _fmtDate(String iso) {
    try {
      return DateFormat('dd/MM/yyyy').format(DateTime.parse(iso));
    } catch (_) {
      return iso;
    }
  }

  String _fmtDuration(int mins) {
    if (mins == 0) return '-';
    final h = mins ~/ 60;
    final m = mins % 60;
    return '${h}h${m.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final totalLabel = _fmtDuration(totalMinutes);
    return GlassCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: const [
                Expanded(flex: 30, child: _HeaderCell('Date')),
                Expanded(flex: 23, child: _HeaderCell('Arrivée')),
                Expanded(flex: 23, child: _HeaderCell('Départ')),
                Expanded(flex: 20, child: _HeaderCell('Durée', align: TextAlign.right)),
              ],
            ),
          ),
          for (final p in items) ...[
            Divider(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.2),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    flex: 30,
                    child: Text(
                      _fmtDate(p.date),
                      style: TextStyle(
                        fontSize: 13,
                        height: 18 / 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 23,
                    child: Text(
                      p.arrivee?.time ?? '-',
                      style: TextStyle(
                        fontSize: 13,
                        height: 18 / 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 23,
                    child: Text(
                      p.depart?.time ?? '-',
                      style: TextStyle(
                        fontSize: 13,
                        height: 18 / 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 20,
                    child: Text(
                      _fmtDuration(p.dureeMinutes),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 13,
                        height: 18 / 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          // Ligne Total en surbrillance primary/10 %.
          Container(
            margin: const EdgeInsets.fromLTRB(8, 8, 8, 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(KaribuRadius.lg),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Total',
                    style: TextStyle(
                      fontSize: 14,
                      height: 20 / 14,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                Text(
                  totalLabel,
                  style: TextStyle(
                    fontSize: 16,
                    height: 20 / 16,
                    fontWeight: FontWeight.w600,
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderCell extends StatelessWidget {
  final String text;
  final TextAlign align;

  const _HeaderCell(this.text, {this.align = TextAlign.left});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Text(
      text,
      textAlign: align,
      style: TextStyle(
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w500,
        color: scheme.onSurfaceVariant,
      ),
    );
  }
}
