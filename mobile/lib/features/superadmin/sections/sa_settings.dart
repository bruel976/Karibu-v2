import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme.dart';
import '../../../core/providers/tenant_provider.dart';
import '../../../shared/widgets/app_snackbars.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/karibu_button.dart';
import '../../../shared/widgets/karibu_fields.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/status_badge.dart';

/// Paramètres de la plateforme (super-admin) — sélecteur de mode OTP en cartes
/// glass sélectionnables, configuration SMTP/Twilio en champs Karibu. Section
/// sans Scaffold rendue dans le shell superadmin.
class SaSettings extends ConsumerStatefulWidget {
  const SaSettings({super.key});

  @override
  ConsumerState<SaSettings> createState() => _SaSettingsState();
}

class _SaSettingsState extends ConsumerState<SaSettings> {
  bool _saving = false;

  // SMTP fields
  final _smtpHostCtrl = TextEditingController();
  final _smtpPortCtrl = TextEditingController();
  final _smtpUserCtrl = TextEditingController();
  final _smtpPassCtrl = TextEditingController();
  final _smtpFromCtrl = TextEditingController();
  bool _smtpSecure = false;

  // Twilio fields
  final _twilioSidCtrl = TextEditingController();
  final _twilioTokenCtrl = TextEditingController();
  final _twilioFromCtrl = TextEditingController();

  String _otpMode = 'email';
  bool _loaded = false;

  @override
  void dispose() {
    _smtpHostCtrl.dispose();
    _smtpPortCtrl.dispose();
    _smtpUserCtrl.dispose();
    _smtpPassCtrl.dispose();
    _smtpFromCtrl.dispose();
    _twilioSidCtrl.dispose();
    _twilioTokenCtrl.dispose();
    _twilioFromCtrl.dispose();
    super.dispose();
  }

  void _populateFromData(Map<String, dynamic> data) {
    if (_loaded) return;
    _loaded = true;

    _otpMode = (data['otp_mode'] as String?) ?? 'email';

    final smtp = (data['smtp'] as Map<String, dynamic>?) ?? {};
    _smtpHostCtrl.text = (smtp['host'] as String?) ?? '';
    _smtpPortCtrl.text = ((smtp['port'] as num?)?.toString()) ?? '587';
    _smtpSecure = (smtp['secure'] as bool?) ?? false;
    _smtpUserCtrl.text = (smtp['user'] as String?) ?? '';
    _smtpPassCtrl.text = '';
    _smtpFromCtrl.text = (smtp['from'] as String?) ?? '';

    final twilio = (data['twilio'] as Map<String, dynamic>?) ?? {};
    _twilioSidCtrl.text = (twilio['sid'] as String?) ?? '';
    _twilioTokenCtrl.text = '';
    _twilioFromCtrl.text = (twilio['from'] as String?) ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final settingsAsync = ref.watch(platformSettingsProvider);

    return settingsAsync.when(
      loading: () =>
          const KaribuLoading(label: 'Chargement de la configuration…'),
      error: (e, _) => KaribuErrorState(
        message: 'Impossible de charger les paramètres. $e',
        onRetry: () => ref.invalidate(platformSettingsProvider),
      ),
      data: (data) {
        _populateFromData(data);

        final smtp = (data['smtp'] as Map<String, dynamic>?) ?? {};
        final twilio = (data['twilio'] as Map<String, dynamic>?) ?? {};
        final smtpConfigured = (smtp['configured'] as bool?) ?? false;
        final twilioConfigured = (twilio['configured'] as bool?) ?? false;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Configuration de la plateforme',
              style: TextStyle(
                fontSize: 12,
                height: 16 / 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),

            // OTP Mode
            KaribuSectionCard(
              title: const Text('Mode OTP'),
              child: Column(
                children: [
                  _OtpModeOption(
                    title: 'Mode test',
                    subtitle: 'Code fixe pour tests, aucun envoi réel',
                    icon: LucideIcons.flaskConical,
                    selected: _otpMode == 'stub',
                    onTap: () => setState(() => _otpMode = 'stub'),
                  ),
                  const SizedBox(height: 8),
                  _OtpModeOption(
                    title: 'Email (SMTP)',
                    subtitle: 'OTP envoyé par email',
                    icon: LucideIcons.mail,
                    selected: _otpMode == 'email',
                    onTap: () => setState(() => _otpMode = 'email'),
                  ),
                  const SizedBox(height: 8),
                  _OtpModeOption(
                    title: 'SMS (Twilio)',
                    subtitle: 'OTP envoyé par SMS',
                    icon: LucideIcons.messageSquare,
                    selected: _otpMode == 'twilio',
                    onTap: () => setState(() => _otpMode = 'twilio'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // SMTP config
            KaribuSectionCard(
              title: Row(
                children: [
                  const Expanded(child: Text('Configuration SMTP')),
                  if (smtpConfigured)
                    const StatusBadge(
                      label: 'Configuré',
                      tone: StatusTone.success,
                    ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  KaribuTextField(
                    controller: _smtpHostCtrl,
                    label: 'Hôte SMTP',
                    hint: 'smtp.gmail.com',
                    icon: LucideIcons.server,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: KaribuTextField(
                          controller: _smtpPortCtrl,
                          keyboardType: TextInputType.number,
                          label: 'Port',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SwitchListTile(
                          title: const Text('SSL/TLS',
                              style: TextStyle(fontSize: 14)),
                          value: _smtpSecure,
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          onChanged: (v) =>
                              setState(() => _smtpSecure = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  KaribuTextField(
                    controller: _smtpUserCtrl,
                    label: 'Utilisateur',
                    icon: LucideIcons.userRound,
                  ),
                  const SizedBox(height: 12),
                  KaribuTextField(
                    controller: _smtpPassCtrl,
                    obscureText: true,
                    label: 'Mot de passe',
                    hint: smtpConfigured
                        ? '••••••••  (laisser vide pour ne pas changer)'
                        : null,
                    icon: LucideIcons.lock,
                  ),
                  const SizedBox(height: 12),
                  KaribuTextField(
                    controller: _smtpFromCtrl,
                    label: 'Adresse expéditeur',
                    hint: 'Karibu Dagoni <noreply@karibu-mayotte.fr>',
                    icon: LucideIcons.mail,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Twilio config
            KaribuSectionCard(
              title: Row(
                children: [
                  const Expanded(child: Text('Configuration Twilio')),
                  if (twilioConfigured)
                    const StatusBadge(
                      label: 'Configuré',
                      tone: StatusTone.success,
                    ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  KaribuTextField(
                    controller: _twilioSidCtrl,
                    label: 'Account SID',
                    icon: LucideIcons.key,
                  ),
                  const SizedBox(height: 12),
                  KaribuTextField(
                    controller: _twilioTokenCtrl,
                    obscureText: true,
                    label: 'Auth Token',
                    hint: twilioConfigured
                        ? '••••••••  (laisser vide pour ne pas changer)'
                        : null,
                    icon: LucideIcons.lock,
                  ),
                  const SizedBox(height: 12),
                  KaribuTextField(
                    controller: _twilioFromCtrl,
                    label: 'Numéro expéditeur',
                    hint: '+33600000000',
                    icon: LucideIcons.smartphone,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            KaribuButton(
              label: 'Enregistrer',
              icon: LucideIcons.circleCheck,
              loading: _saving,
              onPressed: _saving ? null : () => _save(context),
            ),
            const SizedBox(height: 20),
          ],
        );
      },
    );
  }

  Future<void> _save(BuildContext context) async {
    setState(() => _saving = true);
    try {
      final api = await ref.read(superAdminApiProvider.future);
      // Forme réelle attendue par PUT /admin/settings : forme masquée
      // imbriquée, en patch partiel. Un secret laissé vide n'est tout
      // simplement pas envoyé ; renvoyé tel quel (puces), l'API l'ignore.
      final patch = <String, dynamic>{
        'otp_mode': _otpMode,
        'smtp': <String, dynamic>{
          'host': _smtpHostCtrl.text.trim(),
          'port': int.tryParse(_smtpPortCtrl.text.trim()) ?? 587,
          'secure': _smtpSecure,
          'user': _smtpUserCtrl.text.trim(),
          if (_smtpPassCtrl.text.isNotEmpty) 'password': _smtpPassCtrl.text,
          'from': _smtpFromCtrl.text.trim(),
        },
        'twilio': <String, dynamic>{
          'sid': _twilioSidCtrl.text.trim(),
          if (_twilioTokenCtrl.text.isNotEmpty)
            'auth_token': _twilioTokenCtrl.text,
          'from': _twilioFromCtrl.text.trim(),
        },
      };
      await api.updateSettings(patch);
      _loaded = false;
      ref.invalidate(platformSettingsProvider);
      if (context.mounted) {
        showKaribuSnackBar(
          context,
          message: 'Paramètres enregistrés',
          tone: KaribuSnackBarTone.success,
        );
      }
    } catch (e) {
      if (context.mounted) {
        showKaribuSnackBar(
          context,
          message: 'Erreur: $e',
          tone: KaribuSnackBarTone.error,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

/// Option de mode OTP : carte glass sélectionnable (bord primary 1.5 +
/// primary/15 % une fois choisie, coche radio primary).
class _OtpModeOption extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _OtpModeOption({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;

    return Material(
      color: selected
          ? scheme.primary.withValues(alpha: 0.15)
          : extras.glass,
      borderRadius: BorderRadius.circular(KaribuRadius.xl),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KaribuRadius.xl),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(KaribuRadius.xl),
            border: Border.all(
              color: selected ? scheme.primary : extras.glassBorder,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: selected
                      ? scheme.primary.withValues(alpha: 0.15)
                      : scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(KaribuRadius.lg),
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: selected
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        height: 20 / 14,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11,
                        height: 14 / 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                Icon(LucideIcons.circleCheck,
                    color: scheme.primary, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}
