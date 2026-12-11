import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/models/team_user.dart';
import '../../../core/models/tenant.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/tenant_provider.dart';
import '../../../core/providers/users_provider.dart';
import '../../../shared/widgets/app_header.dart' show KaribuAvatar;
import '../../../shared/widgets/app_snackbars.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/karibu_button.dart';
import '../../../shared/widgets/karibu_fields.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/status_badge.dart';

/// Liste des comptes utilisateurs (super-admin) — compteur tonal, recherche
/// glass, filtres pills rôle/statut, cartes utilisateurs et feuilles
/// détail/formulaire en langage Karibu Dagoni. Section sans Scaffold rendue dans
/// le shell superadmin.
class SaUsers extends ConsumerStatefulWidget {
  const SaUsers({super.key});

  @override
  ConsumerState<SaUsers> createState() => _SaUsersState();
}

class _SaUsersState extends ConsumerState<SaUsers> {
  String _search = '';
  String _roleFilter = 'all';
  String _statusFilter = 'all';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final usersAsync = ref.watch(usersProvider);

    return usersAsync.when(
      loading: () => const KaribuLoading(label: 'Chargement des utilisateurs…'),
      error: (e, _) => KaribuErrorState(
        message: 'Impossible de charger les utilisateurs. $e',
        onRetry: () => ref.read(usersProvider.notifier).refresh(),
      ),
      data: (users) {
        final filtered = users.where((u) {
          final q = _search.toLowerCase();
          final matchesSearch =
              q.isEmpty ||
              u.fullName.toLowerCase().contains(q) ||
              (u.email?.toLowerCase().contains(q) ?? false) ||
              (u.phone?.toLowerCase().contains(q) ?? false);
          final matchesRole = _roleFilter == 'all' || u.role == _roleFilter;
          final matchesStatus =
              _statusFilter == 'all' || u.status == _statusFilter;
          return matchesSearch && matchesRole && matchesStatus;
        }).toList();

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.10),
                borderRadius: KaribuRadius.full,
              ),
              child: Text(
                '${filtered.length} utilisateurs',
                style: TextStyle(
                  fontSize: 12,
                  height: 16 / 12,
                  fontWeight: FontWeight.w500,
                  color: scheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: KaribuTextField(
                    label: 'Recherche',
                    hint: 'Rechercher nom, email, téléphone',
                    icon: LucideIcons.search,
                    onChanged: (v) => setState(() => _search = v),
                  ),
                ),
                const SizedBox(width: 8),
                KaribuButton(
                  label: 'Nouvel utilisateur',
                  icon: LucideIcons.userPlus,
                  expanded: false,
                  onPressed: () => _openUserForm(context),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterPill(
                    icon: LucideIcons.userCog,
                    label: _roleFilter == 'all'
                        ? 'Rôle'
                        : _roleFilterLabel(_roleFilter),
                    options: const [
                      ('all', 'Tous les rôles'),
                      ('super_admin', 'Super administrateur'),
                      ('tenant_admin', 'Administrateur'),
                      ('employee', 'Employé'),
                    ],
                    value: _roleFilter,
                    onSelected: (v) => setState(() => _roleFilter = v),
                  ),
                  const SizedBox(width: 8),
                  _FilterPill(
                    icon: LucideIcons.toggleLeft,
                    label: _statusFilter == 'all'
                        ? 'Statut'
                        : _statusFilterLabel(_statusFilter),
                    options: const [
                      ('all', 'Tous les statuts'),
                      ('active', 'Actif'),
                      ('inactive', 'Inactif'),
                      ('invited', 'Invité'),
                    ],
                    value: _statusFilter,
                    onSelected: (v) => setState(() => _statusFilter = v),
                  ),
                  if (_roleFilter != 'all' || _statusFilter != 'all') ...[
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => setState(() {
                        _roleFilter = 'all';
                        _statusFilter = 'all';
                      }),
                      child: const Text('Réinitialiser'),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (filtered.isEmpty)
              const KaribuEmptyState(
                icon: LucideIcons.users,
                title: 'Aucun utilisateur',
                message: 'Ajustez vos filtres ou créez un nouvel utilisateur.',
              )
            else
              for (final u in filtered) ...[
                _UserCard(user: u, onOpen: () => _showDetail(context, u)),
                const SizedBox(height: 10),
              ],
          ],
        );
      },
    );
  }

  String _roleLabel(String role) => switch (role) {
    'super_admin' => 'Super admin',
    'tenant_admin' => 'Admin',
    'employee' => 'Employé',
    _ => role,
  };

  String _roleFilterLabel(String role) => switch (role) {
    'super_admin' => 'Super administrateur',
    'tenant_admin' => 'Administrateur',
    'employee' => 'Employé',
    _ => role,
  };

  String _statusFilterLabel(String status) => switch (status) {
    'active' => 'Actif',
    'inactive' => 'Inactif',
    'invited' => 'Invité',
    _ => status,
  };

  /// Feuille de détail d'un compte : identité, badges, bloc d'informations
  /// puis actions « Modifier » / « Désactiver ».
  void _showDetail(BuildContext context, TeamUser user) {
    final scheme = Theme.of(context).colorScheme;
    // Le serveur refuse (409) la désactivation de son propre compte : le
    // bouton est masqué pour le compte de la session courante.
    final sessionUserId = ref
        .read(authProvider)
        .whenOrNull(data: (s) => s.userId);
    final isSelf = sessionUserId != null && sessionUserId == user.id;
    final lastLogin = user.lastLoginAt;
    final createdAt = user.createdAt;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: scheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KaribuRadius.xl3),
        ),
      ),
      builder: (sheetCtx) => SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SheetHandle(),
            Row(
              children: [
                KaribuAvatar(displayName: user.fullName, size: 60),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.fullName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          height: 26 / 18,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        user.email ?? '—',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 16 / 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                _statusBadge(user.status),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(KaribuRadius.xl),
              ),
              child: Column(
                children: [
                  _infoRow(scheme, 'Email', user.email ?? '—'),
                  const SizedBox(height: 10),
                  _infoRow(
                    scheme,
                    'Téléphone',
                    (user.phone == null || user.phone!.isEmpty)
                        ? '—'
                        : user.phone!,
                  ),
                  const SizedBox(height: 10),
                  _infoRow(scheme, 'Rôle', _roleLabel(user.role)),
                  const SizedBox(height: 10),
                  _infoRow(
                    scheme,
                    'Entreprise',
                    (user.tenantName == null || user.tenantName!.isEmpty)
                        ? '—'
                        : user.tenantName!,
                  ),
                  const SizedBox(height: 10),
                  _infoRow(scheme, 'Statut', _statusFilterLabel(user.status)),
                  const SizedBox(height: 10),
                  _infoRow(
                    scheme,
                    'Dernière connexion',
                    lastLogin == null
                        ? 'Jamais'
                        : DateFormat('dd/MM/yyyy HH:mm').format(lastLogin),
                  ),
                  const SizedBox(height: 10),
                  _infoRow(
                    scheme,
                    'Créé le',
                    createdAt == null
                        ? '—'
                        : DateFormat('dd/MM/yyyy HH:mm').format(createdAt),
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
                    variant: KaribuButtonVariant.glass,
                    onPressed: () => _openUserForm(
                      sheetCtx,
                      existing: user,
                      closeDetail: context,
                    ),
                  ),
                ),
                if (!isSelf) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: KaribuButton(
                      label: 'Désactiver',
                      icon: LucideIcons.userX,
                      variant: KaribuButtonVariant.destructive,
                      onPressed: () => _confirmDeactivate(sheetCtx, user),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(ColorScheme scheme, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 128,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 14,
              height: 20 / 14,
              color: scheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmDeactivate(BuildContext sheetCtx, TeamUser user) async {
    final scheme = Theme.of(sheetCtx).colorScheme;
    final confirmed = await showDialog<bool>(
      context: sheetCtx,
      builder: (ctx) => AlertDialog(
        title: const Text('Désactiver le compte ?'),
        content: Text(
          'Le compte de ${user.fullName} sera désactivé et son accès révoqué.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: scheme.error),
            child: const Text('Désactiver'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final api = await ref.read(superAdminApiProvider.future);
      await api.deactivateUser(user.id);
      ref.read(usersProvider.notifier).refresh();
      if (sheetCtx.mounted) Navigator.pop(sheetCtx);
      if (mounted) {
        showKaribuSnackBar(
          context,
          message: 'Compte désactivé',
          tone: KaribuSnackBarTone.success,
        );
      }
    } catch (e) {
      if (sheetCtx.mounted) {
        final msg = e is ApiError ? e.message : '$e';
        showKaribuSnackBar(
          sheetCtx,
          message: msg.isNotEmpty ? msg : 'Erreur lors de la désactivation',
          tone: KaribuSnackBarTone.error,
        );
      }
    }
  }

  /// Feuille de création / édition partagée. [closeDetail] désigne le contexte
  /// de la feuille de détail à refermer après un enregistrement réussi.
  Future<void> _openUserForm(
    BuildContext context, {
    TeamUser? existing,
    BuildContext? closeDetail,
  }) async {
    // Les entreprises sont chargées avant l'ouverture (même motif que le
    // catalogue des forfaits de sa_tenants) : le corps de la feuille ne peut
    // pas surveiller les providers lui-même.
    List<Tenant> tenants = const [];
    var tenantsLoaded = false;
    try {
      tenants = await ref.read(tenantsProvider.future);
      tenantsLoaded = true;
    } catch (_) {}

    if (!context.mounted) return;

    final isEdit = existing != null;
    final firstNameCtrl = TextEditingController(
      text: existing?.firstName ?? '',
    );
    final lastNameCtrl = TextEditingController(text: existing?.lastName ?? '');
    final emailCtrl = TextEditingController(text: existing?.email ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final passwordCtrl = TextEditingController();
    String role = existing?.role ?? 'employee';
    String? tenantId = existing?.tenantId;
    String status = existing?.status ?? 'active';
    bool resetRequired = existing?.passwordResetRequired ?? false;
    bool submitting = false;

    int minPasswordLength() => role == 'employee' ? 10 : 12;

    String? passwordError() {
      final password = passwordCtrl.text;
      if (password.isEmpty) return null;
      if (password.length > 72) return '72 caractères maximum.';
      if (password.length < minPasswordLength()) {
        return 'Minimum ${minPasswordLength()} caractères pour ce rôle.';
      }
      return null;
    }

    String tenantLabel() {
      if (tenantId == null) return 'Sélectionner une entreprise';
      for (final t in tenants) {
        if (t.id == tenantId) return t.nom;
      }
      // Tenant absent de la page courante : l'identifiant reste la seule
      // donnée réelle affichable, rien n'est inventé.
      return tenantId!;
    }

    bool formValid() {
      if (firstNameCtrl.text.trim().isEmpty ||
          lastNameCtrl.text.trim().isEmpty ||
          emailCtrl.text.trim().isEmpty ||
          phoneCtrl.text.trim().isEmpty) {
        return false;
      }
      if (role != 'super_admin' && tenantId == null) return false;
      return passwordError() == null;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final scheme = Theme.of(ctx).colorScheme;
          final extras = ctx.karibu;
          final valid = formValid();
          return SingleChildScrollView(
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
                const _SheetHandle(),
                Text(
                  isEdit ? "Modifier l'utilisateur" : 'Nouvel utilisateur',
                  style: Theme.of(ctx).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                KaribuTextField(
                  label: 'Prénom *',
                  controller: firstNameCtrl,
                  hint: 'Jean',
                  onChanged: (_) => setSheetState(() {}),
                ),
                const SizedBox(height: 12),
                KaribuTextField(
                  label: 'Nom *',
                  controller: lastNameCtrl,
                  hint: 'Dupont',
                  onChanged: (_) => setSheetState(() {}),
                ),
                const SizedBox(height: 12),
                KaribuTextField(
                  label: 'Email *',
                  controller: emailCtrl,
                  hint: 'jean.dupont@example.com',
                  keyboardType: TextInputType.emailAddress,
                  onChanged: (_) => setSheetState(() {}),
                ),
                const SizedBox(height: 12),
                KaribuTextField(
                  label: 'Téléphone *',
                  controller: phoneCtrl,
                  hint: '0639 XX XX XX',
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9 +]')),
                    LengthLimitingTextInputFormatter(30),
                  ],
                  onChanged: (_) => setSheetState(() {}),
                ),
                const SizedBox(height: 12),
                KaribuPickerField(
                  label: 'Rôle *',
                  icon: LucideIcons.userCog,
                  value: _roleFilterLabel(role),
                  onTap: () => _pickOption(
                    ctx,
                    title: 'Choisir un rôle',
                    options: const [
                      ('super_admin', 'Super administrateur'),
                      ('tenant_admin', 'Administrateur'),
                      ('employee', 'Employé'),
                    ],
                    current: role,
                    onPicked: (v) => setSheetState(() => role = v),
                  ),
                ),
                const SizedBox(height: 12),
                // L'entreprise n'a de sens que pour les rôles rattachés à un
                // tenant ; un super_admin n'en porte pas (clé `tenant_id` omise
                // du corps de requête).
                if (role != 'super_admin') ...[
                  if (tenantsLoaded && tenants.isNotEmpty)
                    KaribuPickerField(
                      label: 'Entreprise *',
                      icon: LucideIcons.building2,
                      value: tenantLabel(),
                      onTap: () => _pickOption(
                        ctx,
                        title: "Choisir l'entreprise",
                        options: [for (final t in tenants) (t.id, t.nom)],
                        current: tenantId ?? '',
                        onPicked: (v) => setSheetState(() => tenantId = v),
                      ),
                    )
                  else ...[
                    // Pas de repli inventé : sans liste d'entreprises, le champ
                    // devient non modifiable et la validation bloque la soumission.
                    const KaribuPickerField(
                      label: 'Entreprise *',
                      icon: LucideIcons.building2,
                      enabled: false,
                      value: 'Aucune entreprise disponible',
                      onTap: _noop,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      tenantsLoaded
                          ? 'Aucune entreprise enregistrée : créez d\'abord une entreprise.'
                          : 'Liste des entreprises indisponible : réessayez plus tard.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 16 / 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                ],
                KaribuTextField(
                  label: 'Mot de passe',
                  controller: passwordCtrl,
                  obscureText: true,
                  hint: '••••••••',
                  helper: isEdit
                      ? 'Laisser vide pour ne pas modifier'
                      : 'Laisser vide pour envoyer une invitation sans mot de passe',
                  errorText: passwordError(),
                  onChanged: (_) => setSheetState(() {}),
                ),
                if (isEdit) ...[
                  const SizedBox(height: 12),
                  KaribuPickerField(
                    label: 'Statut',
                    icon: LucideIcons.toggleLeft,
                    value: status == 'inactive' ? 'Inactif' : 'Actif',
                    onTap: () => _pickOption(
                      ctx,
                      title: 'Choisir le statut',
                      options: const [
                        ('active', 'Actif'),
                        ('inactive', 'Inactif'),
                      ],
                      current: status,
                      onPicked: (v) => setSheetState(() => status = v),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                // Exigence de rotation du mot de passe : même langage que la
                // case de consentement RGPD de l'onboarding (conteneur qui
                // passe au vert lagon une fois coché).
                GestureDetector(
                  onTap: () =>
                      setSheetState(() => resetRequired = !resetRequired),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: resetRequired
                          ? scheme.secondary.withValues(alpha: 0.10)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(KaribuRadius.xl),
                      border: Border.all(
                        color: resetRequired
                            ? scheme.secondary
                            : extras.glassBorderStrong,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 24,
                          height: 44,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: Checkbox(
                                value: resetRequired,
                                onChanged: (v) => setSheetState(
                                  () => resetRequired = v ?? false,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              'Exiger un changement de mot de passe à la '
                              'prochaine connexion',
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 13,
                                height: 18 / 13,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                KaribuButton(
                  label: isEdit ? 'Enregistrer' : 'Créer',
                  icon: isEdit ? LucideIcons.circleCheck : LucideIcons.userPlus,
                  loading: submitting,
                  onPressed: submitting || !valid
                      ? null
                      : () async {
                          setSheetState(() => submitting = true);
                          final body = <String, dynamic>{
                            'first_name': firstNameCtrl.text.trim(),
                            'last_name': lastNameCtrl.text.trim(),
                            'email': emailCtrl.text.trim(),
                            'phone': phoneCtrl.text.trim(),
                            'role': role,
                            if (role != 'super_admin' && tenantId != null)
                              'tenant_id': tenantId,
                            if (passwordCtrl.text.isNotEmpty)
                              'password': passwordCtrl.text,
                            'password_reset_required': resetRequired,
                            if (isEdit) 'status': status,
                          };
                          try {
                            final api = await ref.read(
                              superAdminApiProvider.future,
                            );
                            if (isEdit) {
                              await api.updateUser(existing.id, body);
                            } else {
                              await api.createUser(body);
                            }
                            ref.read(usersProvider.notifier).refresh();
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (closeDetail != null && closeDetail.mounted) {
                              // Referme la feuille de détail à l'origine de l'édition.
                              Navigator.pop(closeDetail);
                            }
                            if (context.mounted) {
                              showKaribuSnackBar(
                                context,
                                message: isEdit
                                    ? 'Utilisateur modifié'
                                    : 'Utilisateur créé',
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
                                    : 'Erreur lors de l\'enregistrement',
                                tone: KaribuSnackBarTone.error,
                              );
                            }
                          }
                        },
                  foreground: valid
                      ? null
                      : scheme.onSurfaceVariant.withValues(alpha: 0.4),
                  background: valid
                      ? null
                      : scheme.primary.withValues(alpha: 0.12),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

void _noop() {}

/// Feuille de sélection générique (rôle, entreprise, statut) : poignée, titre
/// et liste d'options avec coche sur la valeur courante.
Future<void> _pickOption(
  BuildContext ctx, {
  required String title,
  required List<(String, String)> options,
  required String current,
  required ValueChanged<String> onPicked,
}) async {
  final scheme = Theme.of(ctx).colorScheme;
  final picked = await showModalBottomSheet<String>(
    context: ctx,
    useSafeArea: true,
    backgroundColor: scheme.surfaceContainerLow,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(KaribuRadius.xl3),
      ),
    ),
    builder: (sheetCtx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SheetHandle(),
          Padding(
            padding: const EdgeInsets.only(left: 20, right: 20, bottom: 8),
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
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 8),
              children: [
                for (final (v, l) in options)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                    title: Text(
                      l,
                      style: TextStyle(
                        fontSize: 14,
                        height: 20 / 14,
                        color: scheme.onSurface,
                      ),
                    ),
                    trailing: v == current
                        ? Icon(
                            LucideIcons.circleCheck,
                            size: 20,
                            color: scheme.primary,
                          )
                        : null,
                    onTap: () => Navigator.pop(sheetCtx, v),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
  if (picked != null) onPicked(picked);
}

StatusBadge _statusBadge(String status) => switch (status) {
  'active' => const StatusBadge(label: 'Actif', tone: StatusTone.success),
  'invited' => const StatusBadge(label: 'Invité', tone: StatusTone.warning),
  'inactive' => const StatusBadge(label: 'Inactif', tone: StatusTone.error),
  _ => StatusBadge(label: status, tone: StatusTone.neutral),
};

/// Carte compte utilisateur : avatar à initiales, identité, badges rôle et
/// statut, entreprise rattachée.
class _UserCard extends StatelessWidget {
  final TeamUser user;
  final VoidCallback onOpen;

  const _UserCard({required this.user, required this.onOpen});

  String _roleLabel(String role) => switch (role) {
    'super_admin' => 'Super admin',
    'tenant_admin' => 'Admin',
    'employee' => 'Employé',
    _ => role,
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final phone = user.phone;
    final tenantName = user.tenantName;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(KaribuRadius.xl2),
        child: GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  KaribuAvatar(displayName: user.fullName, size: 40),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.fullName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                            fontSize: 15,
                            height: 22 / 15,
                          ),
                        ),
                        Text(
                          (user.email == null || user.email!.isEmpty)
                              ? '—'
                              : user.email!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 12,
                            height: 16 / 12,
                          ),
                        ),
                        if (phone != null && phone.isNotEmpty)
                          Text(
                            phone,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: 12,
                              height: 16 / 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  _statusBadge(user.status),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  StatusBadge(
                    label: _roleLabel(user.role),
                    tone: StatusTone.outline,
                  ),
                  if (tenantName != null && tenantName.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Icon(
                      LucideIcons.building2,
                      size: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        tenantName,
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
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Poignée de drag des bottom sheets (surfaceContainerLow, radius xl3).
class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        width: 40,
        height: 4,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
          borderRadius: KaribuRadius.full,
        ),
      ),
    );
  }
}

/// Pill de filtre glass (primary/20 % quand actif) ouvrant un PopupMenu stylé
/// par le thème Karibu.
class _FilterPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final List<(String, String)> options;
  final ValueChanged<String> onSelected;

  const _FilterPill({
    required this.icon,
    required this.label,
    required this.value,
    required this.options,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final active = value != 'all';

    return PopupMenuButton<String>(
      initialValue: value,
      onSelected: onSelected,
      position: PopupMenuPosition.under,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 44),
      itemBuilder: (_) => [
        for (final (v, l) in options)
          PopupMenuItem(
            value: v,
            height: 48,
            child: Row(
              children: [
                if (v == value) ...[
                  Icon(
                    LucideIcons.circleCheck,
                    size: 18,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 10),
                ],
                Text(l),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: active ? scheme.primary.withValues(alpha: 0.20) : extras.glass,
          border: Border.all(
            color: active
                ? scheme.primary.withValues(alpha: 0.5)
                : extras.glassBorder,
          ),
          borderRadius: KaribuRadius.full,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: active ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: active ? scheme.primary : scheme.onSurface,
                fontSize: 13,
                height: 18 / 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              LucideIcons.chevronDown,
              size: 14,
              color: active
                  ? scheme.primary
                  : scheme.onSurfaceVariant.withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
  }
}
