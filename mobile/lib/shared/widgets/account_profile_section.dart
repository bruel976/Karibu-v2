import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/theme.dart';
import '../../core/api/api_client.dart';
import '../../core/api/api_providers.dart';
import '../../core/providers/auth_provider.dart';
import 'app_header.dart';
import 'app_snackbars.dart';
import 'confirm_logout.dart';
import 'glass_card.dart';
import 'karibu_button.dart';
import 'karibu_fields.dart';

/// Profil de compte réutilisé par les espaces admin, super-admin et employé.
/// Rendu dans le langage glass du Web (cartes wash, avatar primary/15,
/// champs field-bg, boutons pill).
class AccountProfileSection extends ConsumerStatefulWidget {
  const AccountProfileSection({super.key, this.showLogoutButton = true});

  final bool showLogoutButton;

  @override
  ConsumerState<AccountProfileSection> createState() =>
      _AccountProfileSectionState();
}

class _AccountProfileSectionState extends ConsumerState<AccountProfileSection> {
  final _nomCtrl = TextEditingController();
  final _prenomCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  bool _editingProfile = false;
  bool _savingProfile = false;

  final _currentPwCtrl = TextEditingController();
  final _newPwCtrl = TextEditingController();
  final _confirmPwCtrl = TextEditingController();
  bool _changingPassword = false;
  bool _savingPassword = false;

  final _apiUrlCtrl = TextEditingController();
  bool _savingApiUrl = false;

  @override
  void initState() {
    super.initState();
    _hydrateFromAuth();
    _loadApiUrlOverride();
  }

  Future<void> _loadApiUrlOverride() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _apiUrlCtrl.text = prefs.getString(ApiClient.apiUrlPreferenceKey) ?? '';
    });
  }

  /// L'URL est lue au démarrage de l'app (voir ApiClient.create) : le champ
  /// enregistre le réglage, la prise en compte demande un relancement.
  Future<void> _saveApiUrl() async {
    setState(() => _savingApiUrl = true);
    final prefs = await SharedPreferences.getInstance();
    final value = _apiUrlCtrl.text.trim();
    if (value.isEmpty) {
      await prefs.remove(ApiClient.apiUrlPreferenceKey);
    } else {
      await prefs.setString(ApiClient.apiUrlPreferenceKey, value);
    }
    if (!mounted) return;
    setState(() => _savingApiUrl = false);
    showKaribuSnackBar(
      context,
      message: 'Serveur enregistré — relancez l\'app pour l\'appliquer',
      tone: KaribuSnackBarTone.success,
    );
  }

  @override
  void didUpdateWidget(covariant AccountProfileSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    _hydrateFromAuth();
  }

  void _hydrateFromAuth() {
    final auth = ref.read(authProvider).whenOrNull(data: (s) => s);
    final parts = (auth?.displayName ?? '').trim().split(RegExp(r'\s+'));
    _prenomCtrl.text = parts.isNotEmpty ? parts.first : '';
    _nomCtrl.text = parts.length > 1 ? parts.skip(1).join(' ') : '';
    _emailCtrl.text = auth?.email ?? '';
    _phoneCtrl.text = auth?.phone ?? '';
  }

  @override
  void dispose() {
    _nomCtrl.dispose();
    _prenomCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _currentPwCtrl.dispose();
    _newPwCtrl.dispose();
    _confirmPwCtrl.dispose();
    _apiUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    setState(() => _savingProfile = true);
    try {
      final api = await ref.read(authApiProvider.future);
      await api.updateProfile(
        nom: _nomCtrl.text.trim(),
        prenom: _prenomCtrl.text.trim(),
        email: _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
        phone: _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
      );
      await ref.read(authProvider.notifier).refreshSession();
      if (!mounted) return;
      setState(() {
        _editingProfile = false;
        _savingProfile = false;
      });
      showKaribuSnackBar(context, message: 'Profil mis à jour', tone: KaribuSnackBarTone.success);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _savingProfile = false);
      showKaribuSnackBar(context,
          message: e.message.isNotEmpty ? e.message : 'Erreur',
          tone: KaribuSnackBarTone.error);
    }
  }

  Future<void> _savePassword() async {
    if (_newPwCtrl.text != _confirmPwCtrl.text) {
      showKaribuSnackBar(context,
          message: 'Les mots de passe ne correspondent pas',
          tone: KaribuSnackBarTone.error);
      return;
    }
    if (_newPwCtrl.text.length < 8) {
      showKaribuSnackBar(context,
          message: 'Le nouveau mot de passe doit avoir au moins 8 caractères',
          tone: KaribuSnackBarTone.error);
      return;
    }
    setState(() => _savingPassword = true);
    try {
      final api = await ref.read(authApiProvider.future);
      await api.changePassword(
        currentPassword: _currentPwCtrl.text,
        newPassword: _newPwCtrl.text,
      );
      if (!mounted) return;
      setState(() {
        _changingPassword = false;
        _savingPassword = false;
      });
      _currentPwCtrl.clear();
      _newPwCtrl.clear();
      _confirmPwCtrl.clear();
      showKaribuSnackBar(context,
          message: 'Mot de passe changé', tone: KaribuSnackBarTone.success);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _savingPassword = false);
      showKaribuSnackBar(context,
          message: e.message.isNotEmpty ? e.message : 'Erreur',
          tone: KaribuSnackBarTone.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final auth = ref.watch(authProvider).whenOrNull(data: (s) => s);
    final displayName = auth?.displayName ?? '';
    final phone = auth?.phone ?? '';
    final role = _roleLabel(auth?.remoteRole);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Column(
            children: [
              KaribuAvatar(displayName: displayName, size: 80, fallback: '?'),
              const SizedBox(height: 12),
              Text(
                displayName.isNotEmpty ? displayName : 'Compte utilisateur',
                style: TextStyle(
                  fontSize: 20,
                  height: 26 / 20,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                phone,
                style: TextStyle(fontSize: 14, height: 20 / 14, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.15),
                  borderRadius: KaribuRadius.full,
                ),
                child: Text(
                  role,
                  style: TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    color: scheme.primary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        KaribuSectionCard(
          title: const Text('Informations personnelles'),
          trailing: !_editingProfile
              ? KaribuIconButton(
                  tooltip: 'Modifier',
                  icon: LucideIcons.pencil,
                  size: 18,
                  color: scheme.primary,
                  onPressed: () => setState(() => _editingProfile = true),
                )
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _editingProfile
                ? [
                    KaribuTextField(label: 'Prénom *', controller: _prenomCtrl),
                    const SizedBox(height: 12),
                    KaribuTextField(label: 'Nom *', controller: _nomCtrl),
                    const SizedBox(height: 12),
                    KaribuTextField(label: 'Email', controller: _emailCtrl),
                    const SizedBox(height: 12),
                    KaribuTextField(label: 'Téléphone', controller: _phoneCtrl),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: KaribuButton(
                            label: 'Annuler',
                            variant: KaribuButtonVariant.glass,
                            onPressed:
                                _savingProfile ? null : () => setState(() => _editingProfile = false),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: KaribuButton(
                            label: 'Enregistrer',
                            loading: _savingProfile,
                            onPressed: _saveProfile,
                          ),
                        ),
                      ],
                    ),
                  ]
                : [
                    _InfoRow(label: 'Prénom', value: _prenomCtrl.text.isNotEmpty ? _prenomCtrl.text : '-'),
                    _InfoRow(label: 'Nom', value: _nomCtrl.text.isNotEmpty ? _nomCtrl.text : '-'),
                    _InfoRow(label: 'Email', value: _emailCtrl.text.isNotEmpty ? _emailCtrl.text : '-'),
                    _InfoRow(label: 'Téléphone', value: _phoneCtrl.text.isNotEmpty ? _phoneCtrl.text : '-'),
                  ],
          ),
        ),
        const SizedBox(height: 16),
        KaribuSectionCard(
          title: const Text('Mot de passe'),
          trailing: !_changingPassword
              ? TextButton(
                  onPressed: () => setState(() => _changingPassword = true),
                  child: const Text('Changer'),
                )
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _changingPassword
                ? [
                    KaribuTextField(
                      label: 'Mot de passe actuel *',
                      controller: _currentPwCtrl,
                      obscureText: true,
                    ),
                    const SizedBox(height: 12),
                    KaribuTextField(
                      label: 'Nouveau mot de passe *',
                      controller: _newPwCtrl,
                      obscureText: true,
                    ),
                    const SizedBox(height: 12),
                    KaribuTextField(
                      label: 'Confirmer *',
                      controller: _confirmPwCtrl,
                      obscureText: true,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: KaribuButton(
                            label: 'Annuler',
                            variant: KaribuButtonVariant.glass,
                            onPressed: _savingPassword
                                ? null
                                : () => setState(() => _changingPassword = false),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: KaribuButton(
                            label: 'Confirmer',
                            loading: _savingPassword,
                            onPressed: _savePassword,
                          ),
                        ),
                      ],
                    ),
                  ]
                : const [_InfoRow(label: 'Mot de passe', value: '••••••••')],
          ),
        ),
        const SizedBox(height: 16),
        KaribuSectionCard(
          title: const Text('Serveur'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KaribuTextField(
                label: 'URL de l\'API (optionnel)',
                controller: _apiUrlCtrl,
                hint: 'Ex. http://192.168.1.10:8000/api',
                helper:
                    'Force le serveur joint par l\'app, sans recompiler. Vide = valeur par défaut (build ou émulateur). Pris en compte au prochain lancement.',
                keyboardType: TextInputType.url,
              ),
              const SizedBox(height: 12),
              KaribuButton(
                label: 'Enregistrer le serveur',
                loading: _savingApiUrl,
                onPressed: _savingApiUrl ? null : _saveApiUrl,
              ),
            ],
          ),
        ),
        if (widget.showLogoutButton) ...[
          const SizedBox(height: 24),
          KaribuButton(
            label: 'Se déconnecter',
            variant: KaribuButtonVariant.glass,
            icon: LucideIcons.logOut,
            foreground: scheme.error,
            onPressed: () async {
              if (await confirmLogout(context)) {
                ref.read(authProvider.notifier).logout();
              }
            },
          ),
        ],
      ],
    );
  }

  String _roleLabel(String? remoteRole) {
    switch (remoteRole) {
      case 'super_admin':
        return 'Super Admin';
      case 'tenant_admin':
        return 'Admin tenant';
      case 'tenant_manager':
        return 'Manager tenant';
      case 'employee':
        return 'Employé';
      default:
        return 'Utilisateur';
    }
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13, height: 18 / 13),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: scheme.onSurface,
                fontSize: 14,
                height: 20 / 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
