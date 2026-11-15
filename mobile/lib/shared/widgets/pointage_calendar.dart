import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart';
import '../../core/models/pointage.dart';
import '../../core/utils/civil_time.dart';

/// A month-view calendar that colour-codes each day by [PointageStatus].
class PointageCalendar extends StatefulWidget {
  final List<Pointage> pointages;
  final void Function(DateTime date, Pointage? pointage)? onDayTap;

  const PointageCalendar({super.key, required this.pointages, this.onDayTap});

  @override
  State<PointageCalendar> createState() => _PointageCalendarState();
}

class _PointageCalendarState extends State<PointageCalendar> {
  late DateTime _month; // always the 1st of the displayed month

  @override
  void initState() {
    super.initState();
    // Mois civil de Mayotte : le 1er du mois à Mayotte n'est pas encore le 1er
    // dans un fuseau situé à l'ouest, et le calendrier s'ouvrirait sur le mois
    // précédent.
    _month = civilMonthStart();
  }

  // Group pointages by date string (yyyy-MM-dd) for O(1) lookup.
  Map<String, Pointage> _indexByDate() {
    final map = <String, Pointage>{};
    for (final p in widget.pointages) {
      // Keep the latest status per day (overwrite duplicates).
      map[p.date] = p;
    }
    return map;
  }

  void _prev() => setState(() {
        _month = DateTime(_month.year, _month.month - 1);
      });

  void _next() => setState(() {
        _month = DateTime(_month.year, _month.month + 1);
      });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final index = _indexByDate();
    final firstDay = DateTime(_month.year, _month.month, 1);
    // Monday=1 … Sunday=7 → offset so Monday is column 0.
    final startWeekday = firstDay.weekday; // 1=Mon
    final daysInMonth =
        DateTime(_month.year, _month.month + 1, 0).day;

    // Build 6×7 grid of nullable day numbers.
    final cells = <int?>[];
    for (var i = 1; i < startWeekday; i++) {
      cells.add(null);
    }
    for (var d = 1; d <= daysInMonth; d++) {
      cells.add(d);
    }
    while (cells.length < 42) {
      cells.add(null);
    }

    const dayHeaders = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    final monthLabel = _monthName(_month.month);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Month/year header with navigation arrows
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              tooltip: 'Mois précédent',
              onPressed: _prev,
              icon: const Icon(LucideIcons.chevronLeft),
              color: scheme.onSurfaceVariant,
            ),
            Text(
              '$monthLabel ${_month.year}',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 16,
                height: 24 / 16,
                color: scheme.onSurface,
              ),
            ),
            IconButton(
              tooltip: 'Mois suivant',
              onPressed: _next,
              icon: const Icon(LucideIcons.chevronRight),
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
        const SizedBox(height: 4),

        // Day-of-week headers
        Row(
          children: [
            for (final d in dayHeaders)
              Expanded(
                child: Center(
                  child: Text(
                    d,
                    style: TextStyle(
                      fontSize: 12,
                      height: 16 / 12,
                      fontWeight: FontWeight.w500,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),

        // 6 rows of day cells
        for (var row = 0; row < 6; row++)
          Row(
            children: [
              for (var col = 0; col < 7; col++)
                _buildCell(context, cells[row * 7 + col], index),
            ],
          ),

        const SizedBox(height: 8),
        // Legend
        const _CalendarLegend(),
      ],
    );
  }

  Widget _buildCell(
      BuildContext context, int? day, Map<String, Pointage> index) {
    if (day == null) {
      return const Expanded(child: SizedBox(height: 40));
    }

    final dateKey =
        '${_month.year}-${_month.month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
    final pointage = index[dateKey];
    final colors = _statusColors(context, pointage?.status);
    final isToday = _isToday(day);

    return Expanded(
      child: GestureDetector(
        onTap: widget.onDayTap == null
            ? null
            : () => widget.onDayTap!(
                  DateTime(_month.year, _month.month, day),
                  pointage,
                ),
        child: Container(
          height: 40,
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: colors.$1,
            borderRadius: BorderRadius.circular(KaribuRadius.lg),
            border: isToday
                ? Border.all(color: Theme.of(context).colorScheme.primary, width: 2)
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            '$day',
            style: TextStyle(
              fontSize: 13,
              height: 18 / 13,
              fontWeight: isToday ? FontWeight.w600 : FontWeight.w400,
              color: colors.$2,
            ),
          ),
        ),
      ),
    );
  }

  bool _isToday(int day) {
    // « Aujourd'hui » est le jour civil de Mayotte, cohérent avec les
    // `Pointage.date` affichés dans la grille.
    final today = civilDate();
    return today.year == _month.year &&
        today.month == _month.month &&
        today.day == day;
  }

  /// Returns (backgroundColor, textColor) for a given status — mêmes tons que
  /// les badges statut du Web (secondary/primary/error à 15 %).
  static (Color, Color) _statusColors(
      BuildContext context, PointageStatus? status) {
    final scheme = Theme.of(context).colorScheme;
    return switch (status) {
      PointageStatus.termine => (
          scheme.secondary.withValues(alpha: 0.15),
          scheme.secondary
        ),
      PointageStatus.enCours => (
          scheme.primary.withValues(alpha: 0.15),
          scheme.primary
        ),
      PointageStatus.anomalie => (
          scheme.error.withValues(alpha: 0.15),
          scheme.error
        ),
      PointageStatus.nonCommence => (
          scheme.surfaceContainerHighest,
          scheme.onSurfaceVariant
        ),
      null => (Colors.transparent, scheme.onSurfaceVariant),
    };
  }

  static String _monthName(int m) => const [
        'Janvier',
        'Février',
        'Mars',
        'Avril',
        'Mai',
        'Juin',
        'Juillet',
        'Août',
        'Septembre',
        'Octobre',
        'Novembre',
        'Décembre',
      ][m - 1];
}

class _CalendarLegend extends StatelessWidget {
  const _CalendarLegend();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget dot(Color bg, Color fg, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(KaribuRadius.sm),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(fontSize: 11, height: 14 / 11, color: fg),
            ),
          ],
        );

    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        dot(
            scheme.secondary.withValues(alpha: 0.15), scheme.secondary, 'Complet'),
        dot(scheme.primary.withValues(alpha: 0.15), scheme.primary, 'En cours'),
        dot(scheme.error.withValues(alpha: 0.15), scheme.error, 'Anomalie'),
        dot(scheme.surfaceContainerHighest, scheme.onSurfaceVariant,
            'Non commencé'),
      ],
    );
  }
}
