import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:printing/printing.dart';

import '../../../app/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/api/api_providers.dart';
import '../../../core/api/report_api.dart';
import '../../../core/models/employee.dart';
import '../../../core/models/pointage.dart';
import '../../../core/providers/admin_pointages_provider.dart';
import '../../../core/providers/employee_provider.dart';
import '../../../core/providers/report_provider.dart';
import '../../../core/providers/tenant_options_provider.dart';
import '../../../core/utils/civil_time.dart';
import '../../../shared/widgets/app_snackbars.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/info_banner.dart';
import '../../../shared/widgets/karibu_button.dart';
import '../../../shared/widgets/karibu_fields.dart';
import '../../../shared/widgets/kpi_card.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/status_badge.dart';

class AdminRapportsSection extends ConsumerStatefulWidget {
  const AdminRapportsSection({super.key});

  @override
  ConsumerState<AdminRapportsSection> createState() =>
      _AdminRapportsSectionState();
}

class _AdminRapportsSectionState extends ConsumerState<AdminRapportsSection> {
  bool _monthlyLoading = false;
  bool _generateLoading = false;
  bool _downloadLoading = false;
  // Bornes de rapport en jours civils de Mayotte. C'est le point le plus
  // sensible du fichier : une borne décalée d'un jour retire (ou ajoute) une
  // journée entière de pointages à une feuille de paie.
  DateTime _dateDebut = civilMonthStart();
  DateTime _dateFin = civilDate();
  final Set<String> _selectedEmployeeIds = <String>{};
  String _format = 'pdf';
  bool _inclureStatistiques = true;
  ReportJob? _reportJob;
  String? _reportError;
  Timer? _pollingTimer;

  @override
  void dispose() {
    _stopPolling();
    super.dispose();
  }

  void _stopPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
  }

  Future<void> _downloadMonthlyReport() async {
    setState(() => _monthlyLoading = true);
    try {
      final api = await ref.read(reportApiProvider.future);
      final month = civilMonth();
      final bytes = await api.downloadRapportMensuel(mois: month);
      await _shareBytes(
        bytes: bytes,
        filename: 'rapport-$month.pdf',
      );
      _recordHistory(
        name: 'rapport-$month.pdf',
        type: 'PDF',
        sizeBytes: bytes.length,
      );
    } catch (err) {
      if (!mounted) return;
      _showSnack(
        'Téléchargement du rapport impossible: ${_readError(err)}',
      );
    } finally {
      if (mounted) setState(() => _monthlyLoading = false);
    }
  }

  Future<void> _generateCustomReport() async {
    if (_dateFin.isBefore(_dateDebut)) {
      _showSnack(
        'La date de fin doit être postérieure à la date de début.',
      );
      return;
    }

    setState(() {
      _generateLoading = true;
      _reportError = null;
      _reportJob = null;
    });

    try {
      final api = await ref.read(reportApiProvider.future);
      final job = await api.generateReport(
        GenerateReportInput(
          type: 'custom',
          dateDebut: _fmtApiDate(_dateDebut),
          dateFin: _fmtApiDate(_dateFin),
          employes: _selectedEmployeeIds.toList(),
          format: _format,
          options: GenerateReportOptions(
            inclureSignatures: true,
            inclureStatistiques: _inclureStatistiques,
          ),
        ),
      );

      setState(() {
        _reportJob = job;
        _generateLoading = false;
      });
      _startPolling(job.jobId);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _generateLoading = false;
        _reportError = _readError(err);
      });
    }
  }

  void _startPolling(String jobId) {
    _stopPolling();
    _pollingTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      try {
        final api = await ref.read(reportApiProvider.future);
        final updated = await api.getReportJobStatus(jobId);
        if (!mounted) return;
        setState(() => _reportJob = updated);
        if (updated.status == ReportJobStatus.termine ||
            updated.status == ReportJobStatus.echec) {
          _stopPolling();
          if (updated.status == ReportJobStatus.echec) {
            setState(() {
              _reportError = updated.error ?? 'La génération du rapport a échoué.';
            });
          }
        }
      } catch (err) {
        _stopPolling();
        if (!mounted) return;
        setState(() {
          _reportError = 'Impossible de récupérer le statut du rapport: ${_readError(err)}';
        });
      }
    });
  }

  Future<void> _downloadGeneratedReport() async {
    final job = _reportJob;
    if (job == null) return;

    setState(() => _downloadLoading = true);
    try {
      final api = await ref.read(reportApiProvider.future);
      final bytes = await api.downloadReportJob(job.jobId);
      final ext = _format;
      await _shareBytes(
        bytes: bytes,
        filename: 'rapport-${job.jobId}.$ext',
      );
      _recordHistory(
        name: 'rapport-${job.jobId}.$ext',
        type: _format.toUpperCase(),
        sizeBytes: bytes.length,
      );
    } catch (err) {
      if (!mounted) return;
      _showSnack(
        'Téléchargement impossible: ${_readError(err)}',
      );
    } finally {
      if (mounted) setState(() => _downloadLoading = false);
    }
  }

  Future<void> _shareBytes({
    required Uint8List bytes,
    required String filename,
  }) async {
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }

  void _recordHistory({
    required String name,
    required String type,
    required int sizeBytes,
  }) {
    ref.read(reportHistoryProvider.notifier).add(
          GeneratedReport(
            id: 'report_${DateTime.now().microsecondsSinceEpoch}',
            name: name,
            generatedAt: DateTime.now(),
            type: type,
            sizeKb: (sizeBytes / 1024).ceil(),
          ),
        );
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _dateDebut : _dateFin;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024, 1, 1),
      lastDate: civilDate(),
      locale: const Locale('fr', 'FR'),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _dateDebut = picked;
        if (_dateFin.isBefore(_dateDebut)) _dateFin = picked;
      } else {
        _dateFin = picked;
      }
    });
  }

  void _showSnack(String message, {KaribuSnackBarTone tone = KaribuSnackBarTone.error}) {
    showKaribuSnackBar(context, message: message, tone: tone);
  }

  String _readError(Object err) {
    if (err is ApiError && err.message.isNotEmpty) return err.message;
    return err.toString();
  }

  /// Sérialise une borne calendaire (cf. `civilDate`) pour l'API, qui attend un
  /// jour civil 'YYYY-MM-DD'. Formatage purement lexical : aucune conversion de
  /// fuseau ne doit intervenir ici, la borne est déjà un jour de Mayotte.
  String _fmtApiDate(DateTime date) => formatCalendarDay(date);

  @override
  Widget build(BuildContext context) {
    final options = ref.watch(tenantOptionsProvider).value;
    final history = ref.watch(reportHistoryProvider);
    final employees = ref.watch(employeesProvider).value ?? const <Employee>[];
    final pointages = ref.watch(adminPointagesProvider).value ?? const <Pointage>[];
    final activeEmployees =
        employees.where((e) => e.status == EmployeeStatus.actif).toList();
    final stats = _ReportStats.fromPointages(pointages);
    final hasExportPdf = hasOption(options, 'pdf_export');
    final hasAdvancedReports = hasOption(options, 'advanced_reports');

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Exports, rapports personnalisés et synthèse des pointages.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 12),
        if (hasExportPdf)
          _MonthlyReportCard(
            loading: _monthlyLoading,
            onTap: _monthlyLoading ? null : _downloadMonthlyReport,
          )
        else
          const _OptionUnavailable(label: 'Export PDF'),
        const SizedBox(height: 12),
        if (hasAdvancedReports)
          _AdvancedReportCard(
            activeEmployees: activeEmployees,
            dateDebut: _dateDebut,
            dateFin: _dateFin,
            selectedEmployeeIds: _selectedEmployeeIds,
            format: _format,
            inclureStatistiques: _inclureStatistiques,
            generateLoading: _generateLoading,
            downloadLoading: _downloadLoading,
            reportJob: _reportJob,
            reportError: _reportError,
            onPickStart: () => _pickDate(isStart: true),
            onPickEnd: () => _pickDate(isStart: false),
            onToggleEmployee: (id) {
              setState(() {
                if (_selectedEmployeeIds.contains(id)) {
                  _selectedEmployeeIds.remove(id);
                } else {
                  _selectedEmployeeIds.add(id);
                }
              });
            },
            onFormatChanged: (value) => setState(() => _format = value),
            onToggleStats: (value) =>
                setState(() => _inclureStatistiques = value),
            onGenerate: _generateCustomReport,
            onDownload: _downloadGeneratedReport,
          )
        else
          const _OptionUnavailable(label: 'Rapports avancés'),
        const SizedBox(height: 12),
        KaribuSectionCard(
          title: const Text('Statistiques'),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: KpiTile(
                      label: 'Total heures',
                      value: '${stats.totalHours}h',
                      icon: LucideIcons.clock,
                      tone: KpiTone.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: KpiTile(
                      label: 'Complétés',
                      value: '${stats.completed}',
                      icon: LucideIcons.circleCheck,
                      tone: KpiTone.secondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: KpiTile(
                      label: 'Anomalies',
                      value: '${stats.anomalies}',
                      icon: LucideIcons.triangleAlert,
                      tone: KpiTone.tertiary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: KpiTile(
                      label: 'Retards',
                      value: '${stats.retards}',
                      icon: LucideIcons.timer,
                      tone: KpiTone.error,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (stats.employeeRows.isNotEmpty)
          KaribuSectionCard(
            title: const Text('Détail par employé'),
            child: Column(
              children: [
                for (final row in stats.employeeRows) ...[
                  _EmployeeStatsRow(row: row),
                  if (row != stats.employeeRows.last) const SizedBox(height: 10),
                ],
              ],
            ),
          ),
        const SizedBox(height: 12),
        KaribuSectionCard(
          title: const Text('Historique des exports'),
          child: history.isEmpty
              ? const KaribuEmptyState(
                  icon: LucideIcons.inbox,
                  title: 'Aucun export pour le moment',
                  message:
                      'Les rapports téléchargés apparaîtront ici.',
                )
              : Column(
                  children: [
                    for (final report in history) ...[
                      _HistoryRow(report: report),
                      if (report != history.last) const SizedBox(height: 10),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

/// Carte « Rapport mensuel » : téléchargement + partage du PDF du mois courant.
class _MonthlyReportCard extends StatelessWidget {
  final bool loading;
  final VoidCallback? onTap;

  const _MonthlyReportCard({required this.loading, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return KaribuSectionCard(
      title: const Text('Rapport mensuel'),
      trailing: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: scheme.primary.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(KaribuRadius.lg),
        ),
        child: Icon(LucideIcons.fileText, size: 18, color: scheme.primary),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Télécharge le rapport PDF du mois courant pour votre tenant.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: KaribuButton(
                  label: loading ? 'Téléchargement…' : 'Télécharger',
                  icon: LucideIcons.download,
                  variant: KaribuButtonVariant.glass,
                  loading: loading,
                  onPressed: onTap,
                ),
              ),
              const SizedBox(width: 8),
              KaribuIconButton(
                icon: LucideIcons.share2,
                tooltip: 'Partager le rapport mensuel',
                onPressed: onTap,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AdvancedReportCard extends StatelessWidget {
  final List<Employee> activeEmployees;
  final DateTime dateDebut;
  final DateTime dateFin;
  final Set<String> selectedEmployeeIds;
  final String format;
  final bool inclureStatistiques;
  final bool generateLoading;
  final bool downloadLoading;
  final ReportJob? reportJob;
  final String? reportError;
  final VoidCallback onPickStart;
  final VoidCallback onPickEnd;
  final ValueChanged<String> onToggleEmployee;
  final ValueChanged<String> onFormatChanged;
  final ValueChanged<bool> onToggleStats;
  final VoidCallback onGenerate;
  final VoidCallback onDownload;

  const _AdvancedReportCard({
    required this.activeEmployees,
    required this.dateDebut,
    required this.dateFin,
    required this.selectedEmployeeIds,
    required this.format,
    required this.inclureStatistiques,
    required this.generateLoading,
    required this.downloadLoading,
    required this.reportJob,
    required this.reportError,
    required this.onPickStart,
    required this.onPickEnd,
    required this.onToggleEmployee,
    required this.onFormatChanged,
    required this.onToggleStats,
    required this.onGenerate,
    required this.onDownload,
  });

  @override
  Widget build(BuildContext context) {
    final extras = context.karibu;
    final waiting = reportJob?.status == ReportJobStatus.enAttente ||
        reportJob?.status == ReportJobStatus.enCours;

    return KaribuSectionCard(
      title: const Text('Rapport personnalisé'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Choisissez une plage de dates, des employés et un format.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: KaribuPickerField(
                  label: 'Date début *',
                  value: _displayDate(dateDebut),
                  icon: LucideIcons.calendarDays,
                  onTap: onPickStart,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: KaribuPickerField(
                  label: 'Date fin *',
                  value: _displayDate(dateFin),
                  icon: LucideIcons.calendarDays,
                  onTap: onPickEnd,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const KaribuFieldLabel(text: 'Employés'),
          Container(
            constraints: const BoxConstraints(maxHeight: 220),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: extras.fieldBackground,
              border: Border.fromBorderSide(
                BorderSide(color: extras.fieldBorder),
              ),
              borderRadius: KaribuRadius.rXl,
            ),
            child: activeEmployees.isEmpty
                ? Text(
                    'Aucun employé actif',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                : SingleChildScrollView(
                    child: Column(
                      children: [
                        for (final employee in activeEmployees)
                          CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            value: selectedEmployeeIds.contains(employee.id),
                            onChanged: (_) => onToggleEmployee(employee.id),
                            title: Text(
                              employee.fullName,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 12),
          const KaribuFieldLabel(text: 'Format'),
          Row(
            children: [
              _FormatPill(
                label: 'PDF',
                selected: format == 'pdf',
                onTap: () => onFormatChanged('pdf'),
              ),
              const SizedBox(width: 8),
              _FormatPill(
                label: 'Excel',
                selected: format == 'xlsx',
                onTap: () => onFormatChanged('xlsx'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            value: inclureStatistiques,
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Inclure les statistiques',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            onChanged: onToggleStats,
          ),
          const SizedBox(height: 8),
          KaribuButton(
            label: generateLoading ? 'Génération…' : 'Générer',
            icon: LucideIcons.sparkles,
            loading: generateLoading,
            onPressed: generateLoading || waiting ? null : onGenerate,
          ),
          if (reportJob != null) ...[
            const SizedBox(height: 12),
            _ReportJobCard(
              reportJob: reportJob!,
              downloadLoading: downloadLoading,
              onDownload: onDownload,
            ),
          ],
          if (reportError != null) ...[
            const SizedBox(height: 10),
            InfoBanner(
              message: reportError!,
              tone: InfoBannerTone.error,
              autoDismiss: false,
            ),
          ],
        ],
      ),
    );
  }

  static String _displayDate(DateTime date) =>
      DateFormat('dd/MM/yyyy').format(date);
}

/// Pill sélectionnable de format (actif : primary/20 %).
class _FormatPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FormatPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final fg = selected ? scheme.primary : scheme.onSurfaceVariant;
    return Material(
      color: selected
          ? scheme.primary.withValues(alpha: 0.20)
          : extras.glass,
      shape: RoundedRectangleBorder(
        borderRadius: KaribuRadius.full,
        side: BorderSide(
          color: selected
              ? scheme.primary.withValues(alpha: 0.5)
              : extras.glassBorder,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: KaribuRadius.full,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              height: 18 / 13,
              fontWeight: FontWeight.w500,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

class _ReportJobCard extends StatelessWidget {
  final ReportJob reportJob;
  final bool downloadLoading;
  final VoidCallback onDownload;

  const _ReportJobCard({
    required this.reportJob,
    required this.downloadLoading,
    required this.onDownload,
  });

  @override
  Widget build(BuildContext context) {
    final extras = context.karibu;
    final isDone = reportJob.status == ReportJobStatus.termine;
    final isError = reportJob.status == ReportJobStatus.echec;
    final progress =
        (reportJob.progress ?? (reportJob.status == ReportJobStatus.enCours ? 50 : 10)) /
            100;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.fromBorderSide(BorderSide(color: extras.glassBorder)),
        borderRadius: KaribuRadius.rXl,
        color: extras.glass,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Statut',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const Spacer(),
              _jobBadge(reportJob.status),
            ],
          ),
          if (!isDone && !isError) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: progress.clamp(0, 1),
              minHeight: 6,
              borderRadius: KaribuRadius.full,
            ),
          ],
          if (isDone) ...[
            const SizedBox(height: 10),
            KaribuButton(
              label: downloadLoading ? 'Téléchargement…' : 'Télécharger',
              icon: LucideIcons.download,
              variant: KaribuButtonVariant.glass,
              loading: downloadLoading,
              onPressed: downloadLoading ? null : onDownload,
            ),
          ],
        ],
      ),
    );
  }
}

/// Mapping statut job → badge du design system.
StatusBadge _jobBadge(String status) => switch (status) {
      ReportJobStatus.termine =>
        const StatusBadge(label: 'Terminé', tone: StatusTone.success),
      ReportJobStatus.echec =>
        const StatusBadge(label: 'Échoué', tone: StatusTone.error),
      ReportJobStatus.enCours =>
        const StatusBadge(label: 'En cours', tone: StatusTone.info),
      _ => const StatusBadge(label: 'En attente', tone: StatusTone.info),
    };

class _OptionUnavailable extends StatelessWidget {
  final String label;
  const _OptionUnavailable({required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GlassCard(
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.outlineVariant.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(KaribuRadius.lg),
            ),
            child: Icon(
              LucideIcons.lock,
              size: 18,
              color: scheme.outline,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '$label n’est pas inclus dans le forfait actuel.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmployeeStatsRow extends StatelessWidget {
  final _EmployeeReportRow row;
  const _EmployeeStatsRow({required this.row});

  @override
  Widget build(BuildContext context) {
    final extras = context.karibu;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: extras.glass,
        borderRadius: KaribuRadius.rXl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            row.nom,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _MiniMetric(label: 'Heures', value: '${row.hours}h')),
              Expanded(child: _MiniMetric(label: 'Pointages', value: '${row.count}')),
              Expanded(child: _MiniMetric(label: 'Anomalies', value: '${row.anomalies}')),
              Expanded(child: _MiniMetric(label: 'Moy/jour', value: '${row.avgHoursPerDay}h')),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  final String label;
  final String value;

  const _MiniMetric({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(label, style: theme.textTheme.labelMedium),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            color: theme.colorScheme.onSurface,
            fontWeight: FontWeight.w600,
            fontSize: 13,
            height: 18 / 13,
          ),
        ),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  final GeneratedReport report;
  const _HistoryRow({required this.report});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isPdf = report.type == 'PDF';
    final accent = isPdf ? scheme.error : scheme.secondary;
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(KaribuRadius.lg),
          ),
          child: Icon(
            LucideIcons.fileText,
            color: accent,
            size: 18,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                report.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              Text(
                '${DateFormat('dd/MM/yyyy').format(report.generatedAt)} • ${report.sizeKb} Ko',
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
        ),
        KaribuIconButton(
          icon: LucideIcons.download,
          tooltip: 'Fichier déjà partagé via le partage système',
          color: scheme.outline,
          onPressed: null,
        ),
      ],
    );
  }
}

class _ReportStats {
  final double totalHours;
  final int completed;
  final int anomalies;
  final int retards;
  final List<_EmployeeReportRow> employeeRows;

  const _ReportStats({
    required this.totalHours,
    required this.completed,
    required this.anomalies,
    required this.retards,
    required this.employeeRows,
  });

  factory _ReportStats.fromPointages(List<Pointage> pointages) {
    final totalMinutes =
        pointages.fold<int>(0, (sum, p) => sum + p.dureeMinutes);
    final completed =
        pointages.where((p) => p.status == PointageStatus.termine).length;
    final anomalies = pointages
        .where((p) =>
            p.status == PointageStatus.anomalie || p.anomalies.isNotEmpty)
        .length;
    final retards = pointages
        .where((p) => p.anomalies.any((a) => a.type == 'retard' || a.type == 'late_arrival'))
        .length;

    final byEmployee = <String, _EmployeeAccumulator>{};
    for (final pointage in pointages) {
      final entry = byEmployee.putIfAbsent(
        pointage.employeeId,
        () => _EmployeeAccumulator(nom: pointage.employeeName),
      );
      entry.minutes += pointage.dureeMinutes;
      entry.count += 1;
      if (pointage.anomalies.isNotEmpty) entry.anomalies += 1;
      entry.days.add(pointage.date);
    }

    final employeeRows = byEmployee.values.map((entry) {
      final hours = ((entry.minutes / 60) * 10).round() / 10;
      final avgHoursPerDay = entry.days.isEmpty
          ? 0.0
          : (((entry.minutes / 60) / entry.days.length) * 10).round() / 10;
      return _EmployeeReportRow(
        nom: entry.nom,
        hours: hours,
        count: entry.count,
        anomalies: entry.anomalies,
        avgHoursPerDay: avgHoursPerDay,
      );
    }).toList()
      ..sort((a, b) => b.hours.compareTo(a.hours));

    return _ReportStats(
      totalHours: ((totalMinutes / 60) * 10).round() / 10,
      completed: completed,
      anomalies: anomalies,
      retards: retards,
      employeeRows: employeeRows,
    );
  }
}

class _EmployeeAccumulator {
  final String nom;
  int minutes = 0;
  int count = 0;
  int anomalies = 0;
  final Set<String> days = <String>{};

  _EmployeeAccumulator({required this.nom});
}

class _EmployeeReportRow {
  final String nom;
  final double hours;
  final int count;
  final int anomalies;
  final double avgHoursPerDay;

  const _EmployeeReportRow({
    required this.nom,
    required this.hours,
    required this.count,
    required this.anomalies,
    required this.avgHoursPerDay,
  });
}
