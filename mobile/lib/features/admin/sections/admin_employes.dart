import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/api/api_providers.dart';
import '../../../core/api/admin_api.dart';
import '../../../core/models/employee.dart';
import '../../../core/models/pointage.dart';
import '../../../core/providers/employee_provider.dart';
import '../../../core/providers/pointage_provider.dart';
import '../../../core/utils/civil_time.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/app_snackbars.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/karibu_button.dart';
import '../../../shared/widgets/karibu_fields.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/status_badge.dart';

final _subscriptionProvider = FutureProvider.autoDispose<MySubscription>((ref) async {
  final api = await ref.watch(adminApiProvider.future);
  return api.getMySubscription();
});

/// Role-counting helpers, mirroring the backend forfait-limit rules.
bool _isEmployeeRole(String role) => role == 'employee';
bool _isAdminRole(String role) => role == 'tenant_admin';

// --- Paie (phase 0) helpers ---------------------------------------------
// L'utilisateur saisit des HEURES ; le backend stocke des MINUTES.

/// Convertit une saisie d'heures (décimales autorisées, virgule ou point) en
/// minutes. Renvoie `null` si le champ est vide ou invalide.
int? _hoursToMinutes(String raw) {
  final t = raw.trim().replaceAll(',', '.');
  if (t.isEmpty) return null;
  final h = double.tryParse(t);
  if (h == null) return null;
  return (h * 60).round();
}

/// Formate un quota en minutes en libellé « heures » pour préremplissage.
String _minutesToHoursField(int? minutes) {
  if (minutes == null) return '';
  final h = minutes / 60;
  return h == h.roundToDouble() ? h.toStringAsFixed(0) : h.toString();
}

/// Construit le bloc `paie` à partir des saisies, en omettant les champs
/// vides. Les clés sont les champs `payroll_*` réels de l'API Laravel, à plat
/// sur le compte utilisateur (l'ancien sous-objet `paie` n'existe plus).
/// Renvoie `null` si aucun champ n'est renseigné.
Map<String, dynamic>? _buildPaiePayload({
  required String matricule,
  required String? typeContrat,
  required String quotaHeures,
  required String? quotaPeriode,
  required String etablissement,
}) {
  final p = <String, dynamic>{};
  final m = matricule.trim();
  if (m.isNotEmpty) p['payroll_number'] = m;
  if (typeContrat != null) p['payroll_contract_type'] = typeContrat;
  final q = _hoursToMinutes(quotaHeures);
  if (q != null) p['payroll_quota_minutes'] = q;
  if (quotaPeriode != null) p['payroll_quota_period'] = quotaPeriode;
  final e = etablissement.trim();
  if (e.isNotEmpty) p['payroll_establishment'] = e;
  return p.isEmpty ? null : p;
}

const _roleLabels = {
  'employee': 'Employé',
  'tenant_admin': 'Administrateur',
};

const _typeContratLabels = {
  'temps_plein': 'Temps plein',
  'temps_partiel': 'Temps partiel',
};

const _quotaPeriodeLabels = {
  'mensuel': 'Mensuel',
  'hebdomadaire': 'Hebdomadaire',
};

/// Sélecteur en bottom sheet : poignée, titre, options avec coche ; les
/// options désactivées (limite forfait) restent visibles mais grisées.
Future<void> _showOptionSheet(
  BuildContext context, {
  required String title,
  required List<({String? value, String label, bool enabled})> options,
  required String? current,
  required ValueChanged<String?> onSelect,
}) {
  final scheme = Theme.of(context).colorScheme;
  return showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: KaribuRadius.full,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
            child: Text(
              title,
              style: TextStyle(
                fontSize: 16,
                height: 24 / 16,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ),
          for (final o in options)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              title: Text(
                o.label,
                style: TextStyle(
                  fontSize: 14,
                  height: 20 / 14,
                  color: o.enabled
                      ? scheme.onSurface
                      : scheme.onSurfaceVariant.withValues(alpha: 0.5),
                ),
              ),
              trailing: o.value == current
                  ? Icon(LucideIcons.circleCheck,
                      size: 18, color: scheme.primary)
                  : null,
              onTap: o.enabled
                  ? () {
                      Navigator.pop(ctx);
                      onSelect(o.value);
                    }
                  : null,
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

/// Poignée de drag des bottom sheets.
class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: scheme.outlineVariant,
          borderRadius: KaribuRadius.full,
        ),
      ),
    );
  }
}

/// Section « Paie » : sous-conteneur surface-container-highest/50 %, radius xl,
/// champs Karibu — réutilisée par les formulaires d'ajout et d'édition.
class _PaieSection extends StatelessWidget {
  final TextEditingController matriculeCtrl;
  final TextEditingController quotaHeuresCtrl;
  final TextEditingController etablissementCtrl;
  final String? typeContrat;
  final String? quotaPeriode;
  final ValueChanged<String?> onTypeContrat;
  final ValueChanged<String?> onQuotaPeriode;

  const _PaieSection({
    required this.matriculeCtrl,
    required this.quotaHeuresCtrl,
    required this.etablissementCtrl,
    required this.typeContrat,
    required this.quotaPeriode,
    required this.onTypeContrat,
    required this.onQuotaPeriode,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(KaribuRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Paie',
            style: TextStyle(
              fontSize: 14,
              height: 20 / 14,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            "Informations de préparation à l'export paie (optionnel).",
            style: TextStyle(
              fontSize: 11,
              height: 14 / 11,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          KaribuTextField(
            label: 'Matricule paie',
            controller: matriculeCtrl,
            hint: 'A0157',
          ),
          const SizedBox(height: 12),
          KaribuPickerField(
            label: 'Type de contrat',
            value: typeContrat == null
                ? 'Non défini'
                : _typeContratLabels[typeContrat] ?? typeContrat!,
            icon: LucideIcons.fileText,
            onTap: () => _showOptionSheet(
              context,
              title: 'Type de contrat',
              current: typeContrat,
              options: const [
                (value: null, label: 'Non défini', enabled: true),
                (value: 'temps_plein', label: 'Temps plein', enabled: true),
                (value: 'temps_partiel', label: 'Temps partiel', enabled: true),
              ],
              onSelect: onTypeContrat,
            ),
          ),
          const SizedBox(height: 12),
          KaribuTextField(
            label: 'Quota (heures)',
            controller: quotaHeuresCtrl,
            hint: '151.67',
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))
            ],
          ),
          const SizedBox(height: 12),
          KaribuPickerField(
            label: 'Période',
            value: quotaPeriode == null
                ? 'Non défini'
                : _quotaPeriodeLabels[quotaPeriode] ?? quotaPeriode!,
            icon: LucideIcons.calendarDays,
            onTap: () => _showOptionSheet(
              context,
              title: 'Période',
              current: quotaPeriode,
              options: const [
                (value: null, label: 'Non défini', enabled: true),
                (value: 'mensuel', label: 'Mensuel', enabled: true),
                (value: 'hebdomadaire', label: 'Hebdomadaire', enabled: true),
              ],
              onSelect: onQuotaPeriode,
            ),
          ),
          const SizedBox(height: 12),
          KaribuTextField(
            label: 'Établissement',
            controller: etablissementCtrl,
            hint: 'Établissement de rattachement',
          ),
        ],
      ),
    );
  }
}

/// Section « Employés » du shell admin : compteurs forfait en pills tonals +
/// barres de progression, cartes employés glass, feuilles d'ajout, d'édition
/// et de détail. Sans Scaffold (IndexedStack du shell).
class AdminEmployesSection extends ConsumerWidget {
  const AdminEmployesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final employesAsync = ref.watch(employeesProvider);
    final subscriptionAsync = ref.watch(_subscriptionProvider);

    return employesAsync.when(
      loading: () => const KaribuLoading(),
      error: (err, _) => KaribuErrorState(
        message: 'Impossible de charger les employés. $err',
        onRetry: () => ref.read(employeesProvider.notifier).refresh(),
      ),
      data: (employes) => subscriptionAsync.when(
        loading: () => const KaribuLoading(),
        error: (err, _) => KaribuErrorState(
          message: 'Impossible de charger le forfait. $err',
          onRetry: () => ref.invalidate(_subscriptionProvider),
        ),
        data: (subscription) => _buildList(
          context,
          ref,
          employes,
          subscription.currentForfait?.maxEmployes ?? 0,
          subscription.currentForfait?.admins ?? 0,
        ),
      ),
    );
  }

  Widget _buildList(BuildContext context, WidgetRef ref,
      List<Employee> employes, int maxEmployes, int maxAdmins) {
    final scheme = Theme.of(context).colorScheme;

    // Mirror the backend counting rules: employee limit counts only the
    // `employee` role, admin limit counts `tenant_admin` (l'ancien rôle
    // `tenant_manager` a fusionné dedans). Inactive users are ignored.
    final employeeCount = employes
        .where((e) => e.status == EmployeeStatus.actif && _isEmployeeRole(e.role))
        .length;
    final adminCount = employes
        .where((e) => e.status == EmployeeStatus.actif && _isAdminRole(e.role))
        .length;

    final employeePct =
        maxEmployes == 0 ? 0.0 : (employeeCount / maxEmployes).clamp(0.0, 1.0);
    final adminPct =
        maxAdmins == 0 ? 0.0 : (adminCount / maxAdmins).clamp(0.0, 1.0);

    final employeeLimitReached = maxEmployes > 0 && employeeCount >= maxEmployes;
    final adminLimitReached = maxAdmins > 0 && adminCount >= maxAdmins;
    // The "Add" button only needs to be blocked when no role can be added.
    final canAddAny = !employeeLimitReached || !adminLimitReached;

    return RefreshIndicator(
      color: scheme.primary,
      onRefresh: () async {
        await ref.read(employeesProvider.notifier).refresh();
        ref.invalidate(_subscriptionProvider);
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            maxEmployes > 0
                ? '$employeeCount employés actifs sur $maxEmployes maximum'
                : '$employeeCount employés actifs',
            style: TextStyle(
              fontSize: 13,
              height: 18 / 13,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          KaribuButton(
            label: canAddAny ? 'Ajouter un employé' : 'Limite du forfait atteinte',
            icon: LucideIcons.userPlus,
            onPressed: canAddAny
                ? () => _showAddSheet(
                      context,
                      ref,
                      employeeCount: employeeCount,
                      maxEmployes: maxEmployes,
                      adminCount: adminCount,
                      maxAdmins: maxAdmins,
                    )
                : null,
          ),
          if (employeeLimitReached) ...[
            const SizedBox(height: 8),
            Text(
              'Le nombre maximum d’employés autorisés par le forfait actuel est atteint ($maxEmployes).',
              style: TextStyle(
                color: scheme.error,
                fontSize: 12,
                height: 16 / 12,
              ),
            ),
          ],
          if (adminLimitReached) ...[
            const SizedBox(height: 8),
            Text(
              'Le nombre maximum d’administrateurs autorisés par le forfait actuel est atteint ($maxAdmins).',
              style: TextStyle(
                color: scheme.error,
                fontSize: 12,
                height: 16 / 12,
              ),
            ),
          ],
          const SizedBox(height: 16),
          GlassCard(
            child: Column(
              children: [
                _ForfaitRow(
                  label: 'Employés',
                  value: maxEmployes > 0
                      ? '$employeeCount / $maxEmployes'
                      : '$employeeCount',
                  accent: employeeLimitReached ? scheme.error : scheme.primary,
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: KaribuRadius.full,
                  child: LinearProgressIndicator(
                    value: employeePct,
                    minHeight: 8,
                    color: employeeLimitReached ? scheme.error : scheme.primary,
                    backgroundColor: scheme.surfaceContainerHighest,
                  ),
                ),
                const SizedBox(height: 14),
                _ForfaitRow(
                  label: 'Administrateurs',
                  value: maxAdmins > 0 ? '$adminCount / $maxAdmins' : '$adminCount',
                  accent: adminLimitReached ? scheme.error : scheme.tertiary,
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: KaribuRadius.full,
                  child: LinearProgressIndicator(
                    value: adminPct,
                    minHeight: 8,
                    color: adminLimitReached ? scheme.error : scheme.tertiary,
                    backgroundColor: scheme.surfaceContainerHighest,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (employes.isEmpty)
            const KaribuEmptyState(
              icon: LucideIcons.badge,
              title: 'Aucun employé pour ce tenant',
              message: 'Ajoutez un premier employé pour suivre ses pointages.',
            )
          else
            for (final e in employes) ...[
              GestureDetector(
                onTap: () => _showDetailSheet(context, ref, e),
                child: _EmployeeCard(employee: e),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }

  void _showAddSheet(
    BuildContext context,
    WidgetRef ref, {
    required int employeeCount,
    required int maxEmployes,
    required int adminCount,
    required int maxAdmins,
  }) {
    final nomCtrl = TextEditingController();
    final prenomCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final matriculeCtrl = TextEditingController();
    final quotaHeuresCtrl = TextEditingController();
    final etablissementCtrl = TextEditingController();
    String? paieTypeContrat;
    String? paieQuotaPeriode;
    final employeeFull = maxEmployes > 0 && employeeCount >= maxEmployes;
    final adminFull = maxAdmins > 0 && adminCount >= maxAdmins;
    // Pre-select a role whose limit isn't already reached.
    String selectedRole = employeeFull ? 'tenant_admin' : 'employee';
    bool submitting = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SingleChildScrollView(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 10,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SheetHandle(),
              const SizedBox(height: 14),
              Text(
                'Ajouter un nouvel employé',
                style: TextStyle(
                  fontSize: 18,
                  height: 26 / 18,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(ctx).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 16),
              KaribuTextField(
                  label: 'Nom *', controller: nomCtrl, hint: 'Moussa'),
              const SizedBox(height: 12),
              KaribuTextField(
                  label: 'Prénom *', controller: prenomCtrl, hint: 'Fatima'),
              const SizedBox(height: 12),
              KaribuTextField(
                label: 'Téléphone *',
                controller: phoneCtrl,
                hint: '0600000000',
                keyboardType: TextInputType.phone,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                label: 'Email *',
                controller: emailCtrl,
                hint: 'employe@exemple.com',
                keyboardType: TextInputType.emailAddress,
                helper:
                    'Requis pour tous les comptes : c\'est le canal d\'invitation '
                    'et de réception des codes OTP.',
              ),
              const SizedBox(height: 12),
              KaribuPickerField(
                label: 'Rôle *',
                value: _roleLabels[selectedRole] ?? selectedRole,
                icon: LucideIcons.shieldCheck,
                onTap: () => _showOptionSheet(
                  ctx,
                  title: 'Rôle',
                  current: selectedRole,
                  options: [
                    (
                      value: 'employee',
                      label: employeeFull ? 'Employé (limite atteinte)' : 'Employé',
                      enabled: !employeeFull,
                    ),
                    (
                      value: 'tenant_admin',
                      label: adminFull
                          ? 'Administrateur (limite atteinte)'
                          : 'Administrateur',
                      enabled: !adminFull,
                    ),
                  ],
                  onSelect: (v) {
                    if (v != null) setSheetState(() => selectedRole = v);
                  },
                ),
              ),
              const SizedBox(height: 16),
              _PaieSection(
                matriculeCtrl: matriculeCtrl,
                quotaHeuresCtrl: quotaHeuresCtrl,
                etablissementCtrl: etablissementCtrl,
                typeContrat: paieTypeContrat,
                quotaPeriode: paieQuotaPeriode,
                onTypeContrat: (v) =>
                    setSheetState(() => paieTypeContrat = v),
                onQuotaPeriode: (v) =>
                    setSheetState(() => paieQuotaPeriode = v),
              ),
              const SizedBox(height: 16),
              KaribuButton(
                label: "Envoyer l'invitation",
                icon: LucideIcons.mail,
                loading: submitting,
                onPressed: submitting
                    ? null
                    : () async {
                        if (nomCtrl.text.trim().isEmpty ||
                            prenomCtrl.text.trim().isEmpty ||
                            phoneCtrl.text.trim().isEmpty ||
                            emailCtrl.text.trim().isEmpty) {
                          showKaribuSnackBar(
                            ctx,
                            message: 'Veuillez remplir les champs obligatoires (*)',
                            tone: KaribuSnackBarTone.info,
                          );
                          return;
                        }
                        if (_isEmployeeRole(selectedRole) && employeeFull) {
                          showKaribuSnackBar(
                            ctx,
                            message:
                                'Limite du forfait atteinte ($maxEmployes employés).',
                            tone: KaribuSnackBarTone.info,
                          );
                          return;
                        }
                        if (_isAdminRole(selectedRole) && adminFull) {
                          showKaribuSnackBar(
                            ctx,
                            message:
                                'Limite d’administrateurs atteinte ($maxAdmins).',
                            tone: KaribuSnackBarTone.info,
                          );
                          return;
                        }
                        // L'e-mail est exigée par l'API pour tout nouveau compte
                        // (canal d'invitation et des codes OTP).
                        setSheetState(() => submitting = true);
                        try {
                          final email = emailCtrl.text.trim();
                          await ref.read(employeesProvider.notifier).add(
                                nom: nomCtrl.text.trim(),
                                prenom: prenomCtrl.text.trim(),
                                phone: phoneCtrl.text.trim(),
                                email: email,
                                role: selectedRole,
                                paie: _buildPaiePayload(
                                  matricule: matriculeCtrl.text,
                                  typeContrat: paieTypeContrat,
                                  quotaHeures: quotaHeuresCtrl.text,
                                  quotaPeriode: paieQuotaPeriode,
                                  etablissement: etablissementCtrl.text,
                                ),
                              );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            showKaribuSnackBar(
                              context,
                              message:
                                  "Invitation envoyée à ${prenomCtrl.text} ${nomCtrl.text}",
                              tone: KaribuSnackBarTone.success,
                            );
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            setSheetState(() => submitting = false);
                            final msg = e is ApiError ? e.message : '$e';
                            showKaribuSnackBar(
                              ctx,
                              message: msg.isNotEmpty
                                  ? msg
                                  : "Erreur lors de l'ajout",
                              tone: KaribuSnackBarTone.error,
                            );
                          }
                        }
                      },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDetailSheet(
      BuildContext context, WidgetRef ref, Employee employee) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _EmployeeDetailSheet(employeeId: employee.id),
    );
  }
}

/// Ligne compteur du forfait : libellé + pill tonale (accent / error si
/// limite atteinte).
class _ForfaitRow extends StatelessWidget {
  final String label;
  final String value;
  final Color accent;

  const _ForfaitRow({
    required this.label,
    required this.value,
    required this.accent,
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
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.15),
            borderRadius: KaribuRadius.full,
          ),
          child: Text(
            value,
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
          ),
        ),
      ],
    );
  }
}

class _EmployeeDetailSheet extends ConsumerWidget {
  final String employeeId;
  const _EmployeeDetailSheet({required this.employeeId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final employees = ref.watch(employeesProvider).value ?? const [];
    final employee = employees.where((e) => e.id == employeeId).firstOrNull;
    if (employee == null) {
      return const SizedBox(
        height: 200,
        child: Center(child: KaribuLoading()),
      );
    }
    final pointages = ref.watch(employeePointagesProvider(employeeId));
    // Mois civil de Mayotte : `p.date` est un jour civil mahorais, filtrer sur
    // le mois de l'appareil ferait basculer les pointages du 1er ou du dernier
    // jour dans le mauvais mois.
    final month = civilMonth();
    final monthPointages =
        pointages.where((p) => p.date.startsWith(month)).toList();
    final totalMin =
        monthPointages.fold<int>(0, (a, p) => a + p.dureeMinutes);
    final hoursLabel = totalMin == 0
        ? '0h'
        : '${totalMin ~/ 60}h${(totalMin % 60).toString().padLeft(2, '0')}';
    final lastPointage = pointages.isEmpty ? null : pointages.first;
    final lastLabel =
        lastPointage == null ? '—' : _formatLastPointage(lastPointage);
    final actif = employee.status == EmployeeStatus.actif;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (_, controller) => SingleChildScrollView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SheetHandle(),
            const SizedBox(height: 16),
            Row(
              children: [
                KaribuAvatar(displayName: employee.fullName, size: 56),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        employee.fullName,
                        style: TextStyle(
                          fontSize: 18,
                          height: 26 / 18,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        employee.phone,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 13,
                          height: 18 / 13,
                        ),
                      ),
                    ],
                  ),
                ),
                actif ? KaribuStatus.actif() : KaribuStatus.inactif(),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _MiniStat(
                    value: hoursLabel,
                    label: 'Heures ce mois',
                    icon: LucideIcons.clock,
                    accent: scheme.primary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MiniStat(
                    value: '${monthPointages.length}',
                    label: 'Jours travaillés',
                    icon: LucideIcons.calendarDays,
                    accent: scheme.secondary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MiniStat(
                    value: '${pointages.length}',
                    label: 'Historique',
                    icon: LucideIcons.timer,
                    accent: scheme.tertiary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(KaribuRadius.xl),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.clock,
                      color: scheme.onSurfaceVariant, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dernier pointage',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 11,
                            height: 14 / 11,
                          ),
                        ),
                        Text(
                          lastLabel,
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            height: 20 / 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: KaribuButton(
                    label: 'Modifier',
                    icon: LucideIcons.pencil,
                    onPressed: () {
                      Navigator.pop(context);
                      _showEditSheet(context, employee);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: KaribuButton(
                    label: actif ? 'Désactiver' : 'Activer',
                    icon: actif
                        ? LucideIcons.circlePause
                        : LucideIcons.circleCheckBig,
                    variant: KaribuButtonVariant.glass,
                    onPressed: () {
                      ref
                          .read(employeesProvider.notifier)
                          .toggleStatus(employee.id);
                      Navigator.pop(context);
                      showKaribuSnackBar(
                        context,
                        message: actif
                            ? '${employee.fullName} désactivé'
                            : '${employee.fullName} activé',
                        tone: KaribuSnackBarTone.info,
                      );
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            KaribuButton(
              label: 'Supprimer cet employé',
              icon: LucideIcons.trash2,
              variant: KaribuButtonVariant.destructive,
              onPressed: () => _confirmDelete(context, ref, employee),
            ),
          ],
        ),
      ),
    );
  }

  String _formatLastPointage(Pointage p) {
    try {
      final d = DateTime.parse(p.date);
      final dateLabel = DateFormat('d MMM', 'fr_FR').format(d);
      final t = p.arrivee?.time ?? '-';
      return '$dateLabel • $t';
    } catch (_) {
      return p.date;
    }
  }

  void _showEditSheet(BuildContext context, Employee employee) {
    // The sheet is a ConsumerStatefulWidget that owns its own valid `ref`,
    // so it keeps working even though the detail sheet was popped first.
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _EmployeeEditSheet(employee: employee),
    );
  }

  Future<void> _confirmDelete(
      BuildContext context, WidgetRef ref, Employee employee) async {
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Supprimer ${employee.fullName} ?'),
        content: const Text(
          "L'employé sera retiré de la liste. Cette action est irréversible.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    ref.read(employeesProvider.notifier).remove(employee.id);
    if (!context.mounted) return;
    Navigator.pop(context);
    showKaribuSnackBar(
      context,
      message: '${employee.fullName} supprimé',
      tone: KaribuSnackBarTone.info,
    );
  }
}

/// Tuile statistique tonale compacte (pastille icône + valeur).
class _MiniStat extends StatelessWidget {
  final String value;
  final String label;
  final IconData icon;
  final Color accent;

  const _MiniStat({
    required this.value,
    required this.label,
    required this.icon,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(KaribuRadius.xl),
      ),
      child: Column(
        children: [
          Icon(icon, size: 16, color: accent),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: accent,
              fontSize: 16,
              height: 22 / 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 11,
              height: 14 / 11,
            ),
          ),
        ],
      ),
    );
  }
}

/// Edit form for an employee. A ConsumerStatefulWidget so it owns a valid
/// `ref` and survives the detail sheet being popped before it is shown.
class _EmployeeEditSheet extends ConsumerStatefulWidget {
  final Employee employee;
  const _EmployeeEditSheet({required this.employee});

  @override
  ConsumerState<_EmployeeEditSheet> createState() => _EmployeeEditSheetState();
}

class _EmployeeEditSheetState extends ConsumerState<_EmployeeEditSheet> {
  static const _roles = {'employee', 'tenant_admin'};

  late final TextEditingController _nomCtrl;
  late final TextEditingController _prenomCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _matriculeCtrl;
  late final TextEditingController _quotaHeuresCtrl;
  late final TextEditingController _etablissementCtrl;
  late String _selectedRole;
  String? _paieTypeContrat;
  String? _paieQuotaPeriode;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final e = widget.employee;
    _nomCtrl = TextEditingController(text: e.nom);
    _prenomCtrl = TextEditingController(text: e.prenom);
    _phoneCtrl = TextEditingController(text: e.phone);
    _emailCtrl = TextEditingController(text: e.email);
    _selectedRole = _roles.contains(e.role) ? e.role : 'employee';
    final paie = e.paie;
    _matriculeCtrl = TextEditingController(text: paie?.matricule ?? '');
    _quotaHeuresCtrl =
        TextEditingController(text: _minutesToHoursField(paie?.quotaMinutes));
    _etablissementCtrl =
        TextEditingController(text: paie?.etablissement ?? '');
    _paieTypeContrat = paie?.typeContrat;
    _paieQuotaPeriode = paie?.quotaPeriode;
  }

  @override
  void dispose() {
    _nomCtrl.dispose();
    _prenomCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _matriculeCtrl.dispose();
    _quotaHeuresCtrl.dispose();
    _etablissementCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final nom = _nomCtrl.text.trim();
    final prenom = _prenomCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    if (nom.isEmpty || prenom.isEmpty || phone.isEmpty) {
      showKaribuSnackBar(
        context,
        message: 'Veuillez remplir les champs obligatoires (*)',
        tone: KaribuSnackBarTone.info,
      );
      return;
    }
    // Promoting a non-admin to an admin role must respect the forfait limit.
    final wasAdmin = _isAdminRole(widget.employee.role);
    final willBeAdmin = _isAdminRole(_selectedRole);
    if (willBeAdmin && !wasAdmin) {
      final maxAdmins =
          ref.read(_subscriptionProvider).value?.currentForfait?.admins ?? 0;
      final adminCount = (ref.read(employeesProvider).value ?? const [])
          .where((e) => e.status == EmployeeStatus.actif && _isAdminRole(e.role))
          .length;
      if (maxAdmins > 0 && adminCount >= maxAdmins) {
        showKaribuSnackBar(
          context,
          message: 'Limite d’administrateurs atteinte ($maxAdmins).',
          tone: KaribuSnackBarTone.info,
        );
        return;
      }
    }
    setState(() => _submitting = true);
    final navigator = Navigator.of(context);
    try {
      final email = _emailCtrl.text.trim();
      await ref.read(employeesProvider.notifier).updateInfo(
            widget.employee.id,
            nom: nom,
            prenom: prenom,
            phone: phone,
            email: email.isNotEmpty ? email : null,
            role: _selectedRole,
            paie: _buildPaiePayload(
              matricule: _matriculeCtrl.text,
              typeContrat: _paieTypeContrat,
              quotaHeures: _quotaHeuresCtrl.text,
              quotaPeriode: _paieQuotaPeriode,
              etablissement: _etablissementCtrl.text,
            ),
          );
      if (!mounted) return;
      showKaribuSnackBar(
        context,
        message: 'Modifications enregistrées',
        tone: KaribuSnackBarTone.success,
      );
      navigator.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      final msg = e is ApiError ? e.message : '$e';
      showKaribuSnackBar(
        context,
        message: msg.isNotEmpty ? msg : 'Erreur lors de la modification',
        tone: KaribuSnackBarTone.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 10,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SheetHandle(),
          const SizedBox(height: 14),
          Text(
            'Modifier ${widget.employee.fullName}',
            style: TextStyle(
              fontSize: 18,
              height: 26 / 18,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 16),
          KaribuTextField(
              label: 'Nom *', controller: _nomCtrl, hint: 'Moussa'),
          const SizedBox(height: 12),
          KaribuTextField(
              label: 'Prénom *', controller: _prenomCtrl, hint: 'Fatima'),
          const SizedBox(height: 12),
          KaribuTextField(
            label: 'Téléphone *',
            controller: _phoneCtrl,
            hint: '0600000000',
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          const SizedBox(height: 12),
          KaribuTextField(
            label: 'Email',
            controller: _emailCtrl,
            hint: 'employe@exemple.com',
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 12),
          KaribuPickerField(
            label: 'Rôle *',
            value: _roleLabels[_selectedRole] ?? _selectedRole,
            icon: LucideIcons.shieldCheck,
            onTap: () => _showOptionSheet(
              context,
              title: 'Rôle',
              current: _selectedRole,
              options: const [
                (value: 'employee', label: 'Employé', enabled: true),
                (value: 'tenant_admin', label: 'Administrateur', enabled: true),
              ],
              onSelect: (v) {
                if (v != null) setState(() => _selectedRole = v);
              },
            ),
          ),
          const SizedBox(height: 16),
          _PaieSection(
            matriculeCtrl: _matriculeCtrl,
            quotaHeuresCtrl: _quotaHeuresCtrl,
            etablissementCtrl: _etablissementCtrl,
            typeContrat: _paieTypeContrat,
            quotaPeriode: _paieQuotaPeriode,
            onTypeContrat: (v) => setState(() => _paieTypeContrat = v),
            onQuotaPeriode: (v) => setState(() => _paieQuotaPeriode = v),
          ),
          const SizedBox(height: 16),
          KaribuButton(
            label: 'Enregistrer',
            loading: _submitting,
            onPressed: _submitting ? null : _save,
          ),
        ],
      ),
    );
  }
}

class _EmployeeCard extends StatelessWidget {
  final Employee employee;
  const _EmployeeCard({required this.employee});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final actif = employee.status == EmployeeStatus.actif;

    return GlassCard(
      child: Row(
        children: [
          KaribuAvatar(displayName: employee.fullName, size: 48),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  employee.fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                    fontSize: 14,
                    height: 20 / 14,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(LucideIcons.phone,
                        size: 12, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        employee.phone,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 12,
                          height: 16 / 12,
                        ),
                      ),
                    ),
                  ],
                ),
                if (employee.dernierPointage.isNotEmpty)
                  Row(
                    children: [
                      Icon(LucideIcons.clock,
                          size: 12, color: scheme.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          employee.dernierPointage,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 12,
                            height: 16 / 12,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // L'API ne fournit plus ni heures du mois ni dernier pointage :
              // ces blocs n'apparaissent que si une source les alimente.
              if (employee.heuresMois != null) ...[
                Text(
                  '${employee.heuresMois}h',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                    height: 22 / 16,
                    color: scheme.onSurface,
                  ),
                ),
                Text(
                  'ce mois',
                  style: TextStyle(
                    fontSize: 11,
                    height: 14 / 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              actif ? KaribuStatus.actif() : KaribuStatus.inactif(),
            ],
          ),
        ],
      ),
    );
  }
}
