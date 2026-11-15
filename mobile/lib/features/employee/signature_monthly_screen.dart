import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_providers.dart';
import '../../core/api/report_api.dart';
import '../../core/models/employee.dart';
import '../../core/providers/employee_provider.dart';
import '../../core/providers/pointage_provider.dart';
import '../../core/utils/civil_time.dart';
import '../../shared/widgets/app_header.dart';
import '../../shared/widgets/app_snackbars.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/karibu_button.dart';
import '../../shared/widgets/karibu_scaffold.dart';

/// Envoi mensuel de la feuille de suivi (hors shell : flux plein écran).
///
/// L'API actuelle n'accepte pas de signatures dans une demande de rapport :
/// les pads ont donc disparu, et l'écran se résume au récapitulatif du mois
/// suivi d'une demande de rapport mensuel (`type: monthly`).
class SignatureMonthlyScreen extends ConsumerStatefulWidget {
  const SignatureMonthlyScreen({super.key});

  @override
  ConsumerState<SignatureMonthlyScreen> createState() =>
      _SignatureMonthlyScreenState();
}

class _SignatureMonthlyScreenState
    extends ConsumerState<SignatureMonthlyScreen> {
  bool _sending = false;

  Future<void> _confirm() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      final meId = ref.read(currentEmployeeIdProvider);
      // Mois civil de Mayotte : les bornes envoyées à l'API sont des jours
      // civils. Dérivées du fuseau de l'appareil, elles décaleraient le mois
      // du rapport demandé le 1er ou le dernier jour du mois.
      final monthStart = civilMonthStart();
      final mois = formatCalendarMonth(monthStart);
      final lastDay = DateTime(monthStart.year, monthStart.month + 1, 0).day;
      final api = await ref.read(reportApiProvider.future);
      await api.generateReport(
        GenerateReportInput(
          type: 'monthly',
          dateDebut: '$mois-01',
          dateFin: '$mois-$lastDay',
          employes: [meId],
          format: 'pdf',
          options: const GenerateReportOptions(
            inclureSignatures: true,
            inclureStatistiques: true,
          ),
        ),
      );

      if (!mounted) return;
      context.go('/employee/feuille/envoye');
    } catch (e) {
      if (!mounted) return;
      showKaribuSnackBar(
        context,
        message: 'Erreur : $e',
        tone: KaribuSnackBarTone.error,
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _fmtDuration(int mins) {
    if (mins == 0) return '0h00';
    final h = mins ~/ 60;
    final m = mins % 60;
    return '${h}h${m.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final meId = ref.watch(currentEmployeeIdProvider);
    final employees = ref.watch(employeesProvider).value ?? const [];
    final me = employees.firstWhere(
      (e) => e.id == meId,
      orElse: () => employees.isNotEmpty
          ? employees.first
          : const Employee(
              id: '',
              nom: '',
              prenom: '',
              phone: '',
              status: EmployeeStatus.actif,
            ),
    );
    final all = ref.watch(employeePointagesProvider(meId));
    // Mois civil de Mayotte, cohérent avec les `p.date` renvoyés par l'API.
    final month = civilMonth();
    final monthItems = all.where((p) => p.date.startsWith(month)).toList();
    final totalMinutes =
        monthItems.fold<int>(0, (a, p) => a + p.dureeMinutes);

    return KaribuScaffold(
      body: Column(
        children: [
          AppHeader(
            title: 'Signatures',
            leading: const AppHeaderBackButton(),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SummaryCard(
                      total: _fmtDuration(totalMinutes),
                      client: me.beneficiaireToday,
                    ),
                    const SizedBox(height: 22),
                    KaribuButton(
                      label: 'Confirmer et envoyer',
                      icon: LucideIcons.send,
                      loading: _sending,
                      onPressed: _sending ? null : _confirm,
                    ),
                    const SizedBox(height: 10),
                    KaribuButton(
                      label: 'Retour',
                      variant: KaribuButtonVariant.glass,
                      onPressed: _sending ? null : () => context.pop(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String total;
  final String client;
  const _SummaryCard({required this.total, required this.client});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GlassCard(
      child: Column(
        children: [
          _SummaryRow(label: 'Total du mois', value: total, emphasized: true),
          const SizedBox(height: 8),
          Divider(
            height: 1,
            color: scheme.outlineVariant.withValues(alpha: 0.2),
          ),
          const SizedBox(height: 8),
          _SummaryRow(label: 'Client', value: client),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final bool emphasized;
  const _SummaryRow({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              height: 18 / 13,
              fontWeight: FontWeight.w500,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        Text(
          value,
          style: emphasized
              ? TextStyle(
                  fontSize: 16,
                  height: 20 / 16,
                  fontWeight: FontWeight.w600,
                  color: scheme.primary,
                )
              : TextStyle(
                  fontSize: 14,
                  height: 20 / 14,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurface,
                ),
        ),
      ],
    );
  }
}
