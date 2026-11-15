import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/models/team_member.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/team_provider.dart';
import '../../../shared/widgets/app_snackbars.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/karibu_button.dart';
import '../../../shared/widgets/karibu_fields.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/status_badge.dart';

class AdminTeamSection extends ConsumerWidget {
  const AdminTeamSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentUserId =
        ref.watch(authProvider).whenOrNull(data: (s) => s.userId) ?? '';
    final asyncMembers = ref.watch(teamProvider);

    return asyncMembers.when(
      loading: () => const KaribuLoading(label: 'Chargement de l’équipe…'),
      error: (error, _) => KaribuErrorState(
        message: 'Impossible de charger l’équipe de gestion. $error',
        onRetry: () => ref.read(teamProvider.notifier).refresh(),
      ),
      data: (members) => RefreshIndicator(
        onRefresh: () => ref.read(teamProvider.notifier).refresh(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Gérez les administrateurs et managers du tenant.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 12),
            KaribuButton(
              label: 'Ajouter un manager',
              icon: LucideIcons.userPlus,
              onPressed: () => _showCreateSheet(context, ref),
            ),
            const SizedBox(height: 16),
            if (members.isEmpty)
              const KaribuEmptyState(
                icon: LucideIcons.shieldCheck,
                title: 'Aucun membre dans l’équipe de gestion',
                message: 'Ajoutez un manager pour partager la gestion du tenant.',
              )
            else
              for (final member in members) ...[
                _TeamCard(
                  member: member,
                  isCurrentUser: member.id == currentUserId,
                  onTap: () => _showMemberSheet(
                    context,
                    ref,
                    member,
                    member.id == currentUserId,
                  ),
                  onEdit: () => _showMemberSheet(
                    context,
                    ref,
                    member,
                    member.id == currentUserId,
                  ),
                  onDelete: () => _confirmRemove(context, ref, member),
                ),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }

  /// Poignée de drag des bottom sheets (langage Web).
  Widget _sheetHandle(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        width: 32,
        height: 4,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
          borderRadius: KaribuRadius.full,
        ),
      ),
    );
  }

  void _showCreateSheet(BuildContext context, WidgetRef ref) {
    final nomCtrl = TextEditingController();
    final prenomCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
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
            top: 12,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sheetHandle(ctx),
              Text(
                'Ajouter un manager',
                style: Theme.of(ctx).textTheme.headlineMedium,
              ),
              const SizedBox(height: 16),
              KaribuTextField(
                controller: nomCtrl,
                label: 'Nom *',
                hint: 'Moussa',
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                controller: prenomCtrl,
                label: 'Prénom *',
                hint: 'Fatima',
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                controller: phoneCtrl,
                label: 'Téléphone *',
                hint: '+262690000000',
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9+]')),
                ],
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                controller: emailCtrl,
                label: 'Email *',
                hint: 'manager@exemple.com',
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 16),
              KaribuButton(
                label: submitting ? 'Envoi…' : 'Envoyer l’invitation',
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
                            message:
                                'Veuillez remplir les champs obligatoires (*)',
                            tone: KaribuSnackBarTone.error,
                          );
                          return;
                        }
                        setSheetState(() => submitting = true);
                        try {
                          final email = emailCtrl.text.trim();
                          await ref.read(teamProvider.notifier).add(
                                nom: nomCtrl.text.trim(),
                                prenom: prenomCtrl.text.trim(),
                                telephone: phoneCtrl.text.trim(),
                                email: email,
                              );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            showKaribuSnackBar(
                              context,
                              message:
                                  'Invitation envoyée à ${prenomCtrl.text} ${nomCtrl.text}',
                              tone: KaribuSnackBarTone.success,
                            );
                          }
                        } catch (e) {
                          if (!ctx.mounted) return;
                          setSheetState(() => submitting = false);
                          final msg = e is ApiError ? e.message : '$e';
                          showKaribuSnackBar(
                            ctx,
                            message:
                                msg.isNotEmpty ? msg : 'Erreur lors de l’ajout',
                            tone: KaribuSnackBarTone.error,
                          );
                        }
                      },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showMemberSheet(
    BuildContext context,
    WidgetRef ref,
    TeamMember member,
    bool isCurrentUser,
  ) {
    final nomCtrl = TextEditingController(text: member.nom);
    final prenomCtrl = TextEditingController(text: member.prenom);
    final phoneCtrl = TextEditingController(text: member.telephone);
    final emailCtrl = TextEditingController(text: member.email ?? '');
    bool actif = member.status != TeamMemberStatus.inactif;
    bool saving = false;
    bool deleting = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SingleChildScrollView(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 12,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sheetHandle(ctx),
              Text(
                member.fullName,
                style: Theme.of(ctx).textTheme.headlineMedium,
              ),
              const SizedBox(height: 4),
              Text(
                _memberSubtitle(member),
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              KaribuTextField(
                controller: prenomCtrl,
                label: 'Prénom *',
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                controller: nomCtrl,
                label: 'Nom *',
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                controller: emailCtrl,
                label: 'Email',
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                controller: phoneCtrl,
                label: 'Téléphone *',
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9+]')),
                ],
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                value: actif,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Compte actif',
                  style: Theme.of(ctx).textTheme.labelLarge,
                ),
                subtitle: Text(
                  'Désactivez pour retirer temporairement les accès.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                onChanged: isCurrentUser
                    ? null
                    : (value) => setSheetState(() => actif = value),
              ),
              const SizedBox(height: 16),
              KaribuButton(
                label: saving ? 'Enregistrement…' : 'Enregistrer',
                loading: saving,
                onPressed: saving
                    ? null
                    : () async {
                        setSheetState(() => saving = true);
                        try {
                          final patch = <String, dynamic>{
                            'nom': nomCtrl.text.trim(),
                            'prenom': prenomCtrl.text.trim(),
                            'telephone': phoneCtrl.text.trim(),
                            'status': actif ? 'actif' : 'inactif',
                          };
                          final email = emailCtrl.text.trim();
                          if (email.isNotEmpty) {
                            patch['email'] = email;
                          }
                          await ref.read(teamProvider.notifier).updateMember(
                            member.id,
                            {...patch},
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            showKaribuSnackBar(
                              context,
                              message: 'Membre mis à jour',
                              tone: KaribuSnackBarTone.success,
                            );
                          }
                        } catch (e) {
                          if (!ctx.mounted) return;
                          setSheetState(() => saving = false);
                          final msg = e is ApiError ? e.message : '$e';
                          showKaribuSnackBar(
                            ctx,
                            message: msg.isNotEmpty
                                ? msg
                                : 'Erreur lors de la mise à jour',
                            tone: KaribuSnackBarTone.error,
                          );
                        }
                      },
              ),
              if (!isCurrentUser) ...[
                const SizedBox(height: 12),
                KaribuButton(
                  label: deleting ? 'Suppression…' : 'Supprimer ce membre',
                  icon: LucideIcons.trash2,
                  variant: KaribuButtonVariant.destructive,
                  loading: deleting,
                  onPressed: deleting
                      ? null
                      : () async {
                          setSheetState(() => deleting = true);
                          try {
                            await ref
                                .read(teamProvider.notifier)
                                .remove(member.id);
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (context.mounted) {
                              showKaribuSnackBar(
                                context,
                                message: 'Membre supprimé',
                                tone: KaribuSnackBarTone.success,
                              );
                            }
                          } catch (e) {
                            if (!ctx.mounted) return;
                            setSheetState(() => deleting = false);
                            final msg = e is ApiError ? e.message : '$e';
                            showKaribuSnackBar(
                              ctx,
                              message: msg.isNotEmpty
                                  ? msg
                                  : 'Erreur lors de la suppression',
                              tone: KaribuSnackBarTone.error,
                            );
                          }
                        },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmRemove(
    BuildContext context,
    WidgetRef ref,
    TeamMember member,
  ) async {
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer ce membre ?'),
        content: Text(
          '${member.fullName} sera retiré de l’équipe de gestion.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(teamProvider.notifier).remove(member.id);
      if (context.mounted) {
        showKaribuSnackBar(
          context,
          message: 'Membre supprimé',
          tone: KaribuSnackBarTone.success,
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      final msg = e is ApiError ? e.message : '$e';
      showKaribuSnackBar(
        context,
        message: msg.isNotEmpty ? msg : 'Erreur lors de la suppression',
        tone: KaribuSnackBarTone.error,
      );
    }
  }

  String _memberSubtitle(TeamMember member) {
    final date = member.dateCreation;
    if (date == null || date.isEmpty) {
      return '${_roleLabel(member.role)} • ${_statusLabel(member.status)}';
    }
    try {
      final parsed = DateTime.parse(date).toLocal();
      return '${_roleLabel(member.role)} • ${_statusLabel(member.status)} • ${DateFormat('dd/MM/yyyy').format(parsed)}';
    } catch (_) {
      return '${_roleLabel(member.role)} • ${_statusLabel(member.status)}';
    }
  }
}

class _TeamCard extends StatelessWidget {
  const _TeamCard({
    required this.member,
    required this.isCurrentUser,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final TeamMember member;
  final bool isCurrentUser;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      borderRadius: KaribuRadius.rXl2,
      child: GlassCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Text(
                _initials(member),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: scheme.primary,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          member.fullName,
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (isCurrentUser)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.15),
                            borderRadius: KaribuRadius.full,
                          ),
                          child: Text(
                            'Vous',
                            style: TextStyle(
                              fontSize: 11,
                              height: 14 / 11,
                              fontWeight: FontWeight.w500,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    member.telephone,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if ((member.email ?? '').isNotEmpty)
                    Text(
                      member.email!,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      StatusBadge(
                        label: _roleLabel(member.role),
                        tone: StatusTone.info,
                        dot: false,
                      ),
                      StatusBadge(
                        label: _statusLabel(member.status),
                        tone: switch (member.status) {
                          TeamMemberStatus.actif => StatusTone.success,
                          TeamMemberStatus.inactif => StatusTone.neutral,
                          TeamMemberStatus.invitation => StatusTone.info,
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                KaribuIconButton(
                  icon: LucideIcons.pencil,
                  tooltip: 'Modifier ${member.fullName}',
                  onPressed: onEdit,
                ),
                if (!isCurrentUser)
                  KaribuIconButton(
                    icon: LucideIcons.trash2,
                    tooltip: 'Supprimer ${member.fullName}',
                    destructive: true,
                    onPressed: onDelete,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _initials(TeamMember member) {
    final p = member.prenom.isNotEmpty ? member.prenom[0] : '';
    final n = member.nom.isNotEmpty ? member.nom[0] : '';
    final value = '$p$n'.trim();
    return value.isEmpty ? '?' : value.toUpperCase();
  }
}

String _roleLabel(String role) {
  switch (role) {
    case 'tenant_admin':
      return 'Administrateur';
    case 'tenant_manager':
      return 'Manager';
    default:
      return role;
  }
}

String _statusLabel(TeamMemberStatus status) {
  switch (status) {
    case TeamMemberStatus.actif:
      return 'Actif';
    case TeamMemberStatus.inactif:
      return 'Inactif';
    case TeamMemberStatus.invitation:
      return 'Invitation';
  }
}
