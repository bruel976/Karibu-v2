import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../app/theme.dart';
import '../../../core/models/pointage.dart';
import '../../../core/providers/admin_pointages_provider.dart';
import '../../../core/providers/tenant_options_provider.dart';
import '../../../core/utils/civil_time.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/pointage_calendar.dart';
import '../../../shared/widgets/status_badge.dart';
import '../../../shared/widgets/states.dart';
import 'pointage_detail_screen.dart';

/// Section « Pointages » du shell admin — barre d'outils en pills glass
/// (liste/calendrier, filtre semaine), cartes glass, export PDF si l'option
/// forfait l'autorise. Sans Scaffold : rendue dans l'IndexedStack du shell.
class AdminPointagesSection extends ConsumerStatefulWidget {
  const AdminPointagesSection({super.key});

  @override
  ConsumerState<AdminPointagesSection> createState() =>
      _AdminPointagesSectionState();
}

class _AdminPointagesSectionState extends ConsumerState<AdminPointagesSection> {
  bool _showCalendar = false;
  bool _filterThisWeek = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final async = ref.watch(adminPointagesProvider);
    return async.when(
      loading: () => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const KaribuSkeleton(height: 44, radius: 999),
          const SizedBox(height: 12),
          for (final _ in List.generate(4, (i) => i)) ...[
            const KaribuSkeleton(height: 96, radius: KaribuRadius.xl2),
            const SizedBox(height: 10),
          ],
        ],
      ),
      error: (err, _) => KaribuErrorState(
        message: 'Impossible de charger les pointages. $err',
        onRetry: () => ref.invalidate(adminPointagesProvider),
      ),
      data: (pointages) {
        final sorted = [...pointages]..sort((a, b) => b.date.compareTo(a.date));
        final List<Pointage> list;
        if (_filterThisWeek) {
          // Semaine civile de Mayotte : les `p.date` comparées ici sont des jours
          // civils mahorais. Un lundi calculé dans le fuseau de l'appareil
          // décalerait la plage d'un jour et sortirait des pointages du filtre.
          final today = civilDate();
          final monday = today.subtract(Duration(days: today.weekday - 1));
          final mondayStr = formatCalendarDay(monday);
          final sunday = monday.add(const Duration(days: 6));
          final sundayStr = formatCalendarDay(sunday);
          list = sorted
              .where((p) =>
                  p.date.compareTo(mondayStr) >= 0 &&
                  p.date.compareTo(sundayStr) <= 0)
              .toList();
        } else {
          list = sorted;
        }
        return RefreshIndicator(
          color: scheme.primary,
          onRefresh: () async {
            ref.invalidate(adminPointagesProvider);
            await ref.read(adminPointagesProvider.future);
          },
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Historique complet des entrées et sorties',
                style: TextStyle(
                  fontSize: 13,
                  height: 18 / 13,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _ToolbarPill(
                      icon: LucideIcons.calendarDays,
                      label: _filterThisWeek ? 'Tout afficher' : 'Cette semaine',
                      active: _filterThisWeek,
                      tooltip: 'Filtrer sur la semaine en cours',
                      onTap: () => setState(() => _filterThisWeek = !_filterThisWeek),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _ToolbarPill(
                    icon: _showCalendar ? LucideIcons.list : LucideIcons.calendarDays,
                    label: _showCalendar ? 'Liste' : 'Calendrier',
                    active: _showCalendar,
                    tooltip: _showCalendar ? 'Vue liste' : 'Vue calendrier',
                    onTap: () => setState(() => _showCalendar = !_showCalendar),
                  ),
                  if (hasOption(
                      ref.watch(tenantOptionsProvider).value, 'pdf_export')) ...[
                    const SizedBox(width: 8),
                    _ToolbarPill(
                      icon: LucideIcons.download,
                      label: 'Exporter',
                      active: false,
                      tooltip: 'Exporter en PDF',
                      onTap: list.isEmpty ? null : () => _exportPdf(context, list),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              if (_showCalendar)
                GlassCard(
                  padding: const EdgeInsets.all(12),
                  child: PointageCalendar(
                    pointages: list,
                    onDayTap: (date, pointage) {
                      if (pointage != null) {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => PointageDetailScreen(pointage: pointage),
                          ),
                        );
                      }
                    },
                  ),
                )
              else if (list.isEmpty)
                const KaribuEmptyState(
                  icon: LucideIcons.timer,
                  title: 'Aucun pointage pour le moment',
                  message: 'Les entrées et sorties de vos employés apparaîtront ici.',
                )
              else
                for (final p in list) ...[
                  GestureDetector(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PointageDetailScreen(pointage: p),
                      ),
                    ),
                    child: _PointageCard(pointage: p),
                  ),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        );
      },
    );
  }
}

/// Pill d'outils : verre au repos, primary/20 % (bord primary) lorsqu'actif —
/// la « pill » du Web. Zone tactile 44 minimum.
class _ToolbarPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final String tooltip;
  final VoidCallback? onTap;

  const _ToolbarPill({
    required this.icon,
    required this.label,
    required this.active,
    required this.tooltip,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;

    final fg = active ? scheme.primary : scheme.onSurfaceVariant;
    final bg = active
        ? scheme.primary.withValues(alpha: 0.20)
        : extras.glass;
    final border = active
        ? scheme.primary.withValues(alpha: 0.45)
        : extras.glassBorderStrong;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        borderRadius: KaribuRadius.full,
        child: InkWell(
          onTap: onTap,
          borderRadius: KaribuRadius.full,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              borderRadius: KaribuRadius.full,
              border: Border.fromBorderSide(BorderSide(color: border)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 18 / 13,
                      fontWeight: FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Badge de statut d'un pointage — mapping Karibu : complet → secondary,
/// en cours → primary, anomalie → error, non commencé → neutre.
StatusBadge _pointageBadge(PointageStatus status) => switch (status) {
      PointageStatus.termine => KaribuStatus.termine('Complet'),
      PointageStatus.enCours => KaribuStatus.enCours(),
      PointageStatus.anomalie => KaribuStatus.anomalie(),
      PointageStatus.nonCommence =>
        const StatusBadge(label: 'Non commencé', tone: StatusTone.neutral),
    };

class _PointageCard extends StatelessWidget {
  final Pointage pointage;
  const _PointageCard({required this.pointage});

  String _formatDate() {
    try {
      return DateFormat('dd/MM/yyyy').format(DateTime.parse(pointage.date));
    } catch (_) {
      return pointage.date;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              KaribuAvatar(displayName: pointage.employeeName, size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  pointage.employeeName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 20 / 14,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              _pointageBadge(pointage.status),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _captionRow(
                    context, LucideIcons.calendarDays, _formatDate()),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _captionRow(
                    context, LucideIcons.mapPin, pointage.localisation),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _TimeTile(
                    context: context,
                    label: 'Arrivée',
                    value: pointage.arrivee?.time ?? '-'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TimeTile(
                    context: context,
                    label: 'Départ',
                    value: pointage.depart?.time ?? '-'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TimeTile(
                    context: context,
                    label: 'Durée',
                    value: pointage.duree),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _captionRow(BuildContext context, IconData icon, String text) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: scheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

/// Tuile heure — fond surface-container-highest (comme les tuiles du Web),
/// icône horloge, valeur on-surface.
class _TimeTile extends StatelessWidget {
  final BuildContext context;
  final String label;
  final String value;

  const _TimeTile({
    required this.context,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext _) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(KaribuRadius.xl),
      ),
      child: Column(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.clock, size: 11, color: scheme.onSurfaceVariant),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    height: 14 / 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              height: 20 / 15,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Export PDF (inchangé : option forfait pdf_export) ────────────────────

void _exportPdf(BuildContext context, List<Pointage> pointages) {
  final statusLabel = {
    PointageStatus.termine: 'Complet',
    PointageStatus.enCours: 'En cours',
    PointageStatus.anomalie: 'Anomalie',
    PointageStatus.nonCommence: 'Non commencé',
  };

  final pdf = pw.Document();
  final today = DateFormat('dd/MM/yyyy').format(civilDate());

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      header: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('Export Pointages — $today',
              style:
                  pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text('${pointages.length} pointage(s)',
              style: const pw.TextStyle(fontSize: 10)),
          pw.SizedBox(height: 12),
        ],
      ),
      build: (ctx) => [
        pw.TableHelper.fromTextArray(
          border: pw.TableBorder.all(color: PdfColors.grey400),
          headerStyle: pw.TextStyle(
            fontWeight: pw.FontWeight.bold,
            fontSize: 9,
          ),
          cellStyle: const pw.TextStyle(fontSize: 9),
          headerDecoration:
              const pw.BoxDecoration(color: PdfColors.grey200),
          cellAlignments: {
            0: pw.Alignment.centerLeft,
            1: pw.Alignment.centerLeft,
            2: pw.Alignment.center,
            3: pw.Alignment.center,
            4: pw.Alignment.center,
            5: pw.Alignment.centerLeft,
            6: pw.Alignment.center,
          },
          headers: [
            'Date',
            'Employé',
            'Arrivée',
            'Départ',
            'Durée',
            'Localisation',
            'Statut',
          ],
          data: pointages.map((p) {
            String date;
            try {
              date = DateFormat('dd/MM/yyyy').format(DateTime.parse(p.date));
            } catch (_) {
              date = p.date;
            }
            return [
              date,
              p.employeeName,
              p.arrivee?.time ?? '-',
              p.depart?.time ?? '-',
              p.duree,
              p.localisation,
              statusLabel[p.status] ?? p.status.name,
            ];
          }).toList(),
        ),
      ],
    ),
  );

  Printing.layoutPdf(
    name: 'pointages-$today',
    onLayout: (_) => pdf.save(),
  );
}
