import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme.dart';
import '../../../core/providers/tenant_settings_provider.dart';
import '../../../shared/widgets/app_snackbars.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/karibu_fields.dart';
import '../../../shared/widgets/states.dart';
import 'admin_forfaits.dart';

class AdminParametresSection extends ConsumerStatefulWidget {
  const AdminParametresSection({super.key});

  @override
  ConsumerState<AdminParametresSection> createState() =>
      _AdminParametresSectionState();
}

class _AdminParametresSectionState
    extends ConsumerState<AdminParametresSection> {
  /// Dernier snapshot connu des réglages : permet de garder l'écran stable
  /// pendant les patches (le provider passe en AsyncLoading à chaque mise à
  /// jour) au lieu de flasher un spinner plein écran à chaque toggle.
  Map<String, dynamic>? _lastSettings;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(tenantSettingsProvider);
    return async.when(
      loading: () {
        final cached = _lastSettings;
        if (cached != null) {
          return _SettingsBody(settings: cached);
        }
        return const KaribuLoading(label: 'Chargement des paramètres…');
      },
      error: (e, _) {
        final cached = _lastSettings;
        if (cached != null) {
          // Le retour d'API vient d'échouer : on garde les valeurs affichées,
          // le snackbar d'erreur donne le feedback.
          return _SettingsBody(settings: cached);
        }
        return KaribuErrorState(
          message: 'Impossible de charger les paramètres. $e',
          onRetry: () => ref.invalidate(tenantSettingsProvider),
        );
      },
      data: (settings) {
        _lastSettings = settings;
        return _SettingsBody(settings: settings);
      },
    );
  }
}

class _SettingsBody extends ConsumerWidget {
  const _SettingsBody({required this.settings});
  final Map<String, dynamic> settings;

  Future<void> _update(
    BuildContext context,
    WidgetRef ref,
    String key,
    dynamic value,
  ) async {
    final controller = ref.read(tenantSettingsProvider.notifier);
    await controller.patch({key: value});
    if (!context.mounted) return;
    if (ref.read(tenantSettingsProvider).hasError) {
      showKaribuSnackBar(
        context,
        message: 'Impossible de mettre à jour ce paramètre.',
        tone: KaribuSnackBarTone.error,
      );
    } else {
      showKaribuSnackBar(
        context,
        message: 'Paramètre mis à jour',
        tone: KaribuSnackBarTone.success,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signature = (settings['signature_required'] as bool?) ?? true;
    final geo = (settings['geolocation_required'] as bool?) ?? true;
    final sms = (settings['sms_notifications'] as bool?) ?? false;
    final heureDebut = (settings['standard_start_time'] as String?) ?? '08:00';
    final seuilRetard = (settings['late_threshold_minutes'] as num?)?.toInt() ?? 15;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Configurez votre application',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 12),
        KaribuSectionCard(
          title: const Text('Pointage'),
          child: Column(
            children: [
              _SettingToggle(
                title: 'Signature obligatoire',
                subtitle: 'Exiger une signature à chaque pointage',
                value: signature,
                onChanged: (v) => _update(context, ref, 'signature_required', v),
              ),
              const SizedBox(height: 8),
              _SettingToggle(
                title: 'Géolocalisation forcée',
                subtitle: 'Signaler les pointages sans GPS précis',
                value: geo,
                onChanged: (v) => _update(context, ref, 'geolocation_required', v),
              ),
              const SizedBox(height: 12),
              _timeField(
                context,
                'Heure de début normale',
                heureDebut,
                (v) => _update(context, ref, 'standard_start_time', v),
              ),
              const SizedBox(height: 12),
              _stepperField(
                context,
                'Seuil de retard (min)',
                seuilRetard,
                (v) => _update(context, ref, 'late_threshold_minutes', v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        KaribuSectionCard(
          title: const Text('Notifications'),
          child: _SettingToggle(
            title: 'Notifications SMS',
            subtitle: 'Alertes de pointage par SMS',
            value: sms,
            onChanged: (v) => _update(context, ref, 'sms_notifications', v),
          ),
        ),
        const SizedBox(height: 12),
        const KaribuSectionCard(
          title: Text('Forfait & Options'),
          child: AdminForfaitsContent(),
        ),
      ],
    );
  }

  Widget _timeField(
    BuildContext context,
    String label,
    String value,
    ValueChanged<String> onChanged,
  ) {
    final parts = value.split(':');
    final hour = int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 8;
    final minute = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0;
    return KaribuPickerField(
      label: label,
      value: value,
      icon: LucideIcons.clock,
      onTap: () async {
        final picked = await showTimePicker(
          context: context,
          initialTime: TimeOfDay(hour: hour, minute: minute),
        );
        if (picked != null) {
          final hh = picked.hour.toString().padLeft(2, '0');
          final mm = picked.minute.toString().padLeft(2, '0');
          onChanged('$hh:$mm');
        }
      },
    );
  }

  Widget _stepperField(
    BuildContext context,
    String label,
    int value,
    ValueChanged<int> onChanged,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KaribuFieldLabel(text: label),
        Row(
          children: [
            _StepperButton(
              icon: LucideIcons.minus,
              tooltip: 'Diminuer de 5 minutes',
              onPressed: value > 0 ? () => onChanged(value - 5) : null,
            ),
            Expanded(
              child: Text(
                '$value min',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
            ),
            _StepperButton(
              icon: LucideIcons.plus,
              tooltip: 'Augmenter de 5 minutes',
              onPressed: value < 120 ? () => onChanged(value + 5) : null,
            ),
          ],
        ),
      ],
    );
  }
}

/// Ligne réglage on/off : label-md + description caption, switch thème (track
/// primary) avec zone tactile large.
class _SettingToggle extends StatelessWidget {
  const _SettingToggle({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.labelLarge),
                Text(subtitle, style: theme.textTheme.labelMedium),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// Bouton −/+ du stepper : pastille glass 44×44.
class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.icon,
    required this.tooltip,
    this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final extras = context.karibu;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: onPressed == null
            ? extras.glass.withValues(alpha: 0.5)
            : extras.glass,
        shape: RoundedRectangleBorder(
          borderRadius: KaribuRadius.full,
          side: BorderSide(color: extras.glassBorder),
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: KaribuRadius.full,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, size: 18),
          ),
        ),
      ),
    );
  }
}
