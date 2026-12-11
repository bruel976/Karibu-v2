import 'dart:convert';
import 'dart:math' as math;

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:signature/signature.dart';

import '../../app/theme.dart';
import '../../core/api/api_providers.dart';
import '../../core/providers/auth_provider.dart';
import '../../shared/widgets/app_snackbars.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/info_banner.dart';
import '../../shared/widgets/karibu_button.dart';
import '../../shared/widgets/karibu_fields.dart';
import '../../shared/widgets/karibu_scaffold.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pageCtrl = PageController();
  final _nomCtrl = TextEditingController();
  final _prenomCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  /// Créé à la première résolution du thème : l'encre suit le on-surface du
  /// mode actif (claire sur le pad glass sombre, sombre en mode clair).
  SignatureController? _sigCtrl;
  bool _sigInit = false;
  int _currentPage = 0;
  bool _submitting = false;
  bool _rgpdConsent = false;

  @override
  void initState() {
    super.initState();

    // Pré-remplir nom/prénom depuis le profil existant.
    final session = ref.read(authProvider).whenOrNull(data: (s) => s);
    if (session != null) {
      final parts = (session.displayName ?? '').split(' ');
      if (parts.isNotEmpty) _prenomCtrl.text = parts.first;
      if (parts.length > 1) _nomCtrl.text = parts.sublist(1).join(' ');
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_sigInit) {
      _sigInit = true;
      _sigCtrl = SignatureController(
        penStrokeWidth: 2.5,
        penColor: Theme.of(context).colorScheme.onSurface,
      );
      _sigCtrl!.addListener(_onSigChanged);
    }
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    _nomCtrl.dispose();
    _prenomCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    if (_sigInit) {
      _sigCtrl!.removeListener(_onSigChanged);
      _sigCtrl!.dispose();
    }
    super.dispose();
  }

  void _onSigChanged() => setState(() {});

  bool get _infoValid =>
      _nomCtrl.text.trim().isNotEmpty &&
      _prenomCtrl.text.trim().isNotEmpty &&
      _passwordCtrl.text.length >= 8 &&
      _passwordCtrl.text == _confirmCtrl.text;

  bool get _passwordValid =>
      _passwordCtrl.text.length >= 8 &&
      _passwordCtrl.text == _confirmCtrl.text;

  void _nextPage() {
    if (_currentPage == 0 && _infoValid) {
      _pageCtrl.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      setState(() => _currentPage = 1);
    }
  }

  void _prevPage() {
    _pageCtrl.previousPage(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
    setState(() => _currentPage = 0);
  }

  Future<String?> _exportSignature() async {
    final controller = _sigCtrl;
    if (controller == null || controller.isEmpty) return null;
    // Le PNG signe des documents posés sur fond blanc : l'export utilise
    // l'encre et la surface du thème Karibu clair, quel que soit le thème
    // affiché à l'écran (mêmes traits, couleurs lisibles partout).
    final export = SignatureController(
      penStrokeWidth: 2.5,
      exportPenColor: buildKaribuLightTheme().colorScheme.onSurface,
      exportBackgroundColor: buildKaribuLightTheme().colorScheme.surface,
      points: controller.points,
    );
    try {
      final ui.Image? image = await export.toImage();
      if (image == null) return null;
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return null;
      final bytes = byteData.buffer.asUint8List();
      return 'data:image/png;base64,${base64Encode(bytes)}';
    } finally {
      export.dispose();
    }
  }

  Future<void> _submit() async {
    final session = ref.read(authProvider).whenOrNull(data: (s) => s);
    final isInvitation = session?.status == 'invitation';

    if (_submitting) return;
    if (isInvitation && (_sigCtrl == null || _sigCtrl!.isEmpty || !_rgpdConsent)) return;
    if (!isInvitation && !_passwordValid) return;
    setState(() => _submitting = true);

    try {
      String? signatureBase64;
      if (isInvitation) {
        signatureBase64 = await _exportSignature();
        if (signatureBase64 == null) throw Exception('Export signature échoué');
      }

      final api = await ref.read(authApiProvider.future);
      await api.completeOnboarding(
        nom: _nomCtrl.text.trim(),
        prenom: _prenomCtrl.text.trim(),
        signatureNumerisee: signatureBase64,
        password: _passwordCtrl.text,
        rgpdConsent: isInvitation,
      );

      // Rafraîchir la session pour récupérer le profil mis à jour.
      await ref.read(authProvider.notifier).refreshSession();

      if (!mounted) return;
      showKaribuSnackBar(
        context,
        message: isInvitation
            ? 'Bienvenue ! Votre profil est complet.'
            : 'Mot de passe mis à jour.',
        tone: KaribuSnackBarTone.success,
      );
      context.go('/');
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showKaribuSnackBar(
        context,
        message: 'Erreur : $e',
        tone: KaribuSnackBarTone.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authProvider).whenOrNull(data: (s) => s);
    final isInvitation = session?.status == 'invitation';
    final requiresPasswordReset =
        (session?.passwordResetRequired ?? false) && !isInvitation;

    if (requiresPasswordReset) {
      return KaribuScaffold(
        body: SafeArea(
          child: Column(
            children: [
              _buildHeader(
                title: 'Nouveau mot de passe',
                subtitle:
                    'Choisissez un nouveau mot de passe pour sécuriser votre compte',
              ),
              Expanded(child: _buildPasswordResetPage()),
            ],
          ),
        ),
      );
    }

    return KaribuScaffold(
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildStepper(),
            Expanded(
              child: PageView(
                controller: _pageCtrl,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _buildInfoPage(),
                  _buildSignaturePage(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader({
    String title = 'Bienvenue !',
    String subtitle = 'Complétez votre profil pour commencer',
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 20, 8),
      child: Row(
        children: [
          // Retour interne : uniquement à l'étape « Signature », où il ramène
          // à l'étape « Informations » (pas de sortie avant la fin du flux).
          if (_currentPage == 1)
            KaribuIconButton(
              icon: LucideIcons.chevronLeft,
              tooltip: 'Retour',
              onPressed: _submitting ? null : _prevPage,
            ),
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(LucideIcons.userPlus, color: scheme.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Stepper 2 pas en pills : actif = primary/20 texte primary, inactif =
  /// surface-container-highest texte on-surface-variant.
  Widget _buildStepper() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          _buildStepPill(0, 'Informations'),
          Expanded(
            child: Container(
              height: 2,
              margin: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: _currentPage >= 1
                    ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.5)
                    : Theme.of(context).colorScheme.outlineVariant,
                borderRadius: KaribuRadius.full,
              ),
            ),
          ),
          _buildStepPill(1, 'Signature'),
        ],
      ),
    );
  }

  Widget _buildStepPill(int index, String label) {
    final scheme = Theme.of(context).colorScheme;
    final active = _currentPage >= index;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: active
            ? scheme.primary.withValues(alpha: 0.20)
            : scheme.surfaceContainerHighest,
        borderRadius: KaribuRadius.full,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          height: 16 / 12,
          fontWeight: FontWeight.w500,
          color: active ? scheme.primary : scheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _buildPasswordResetPage() {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: GlassCard(
            radius: KaribuRadius.xl3,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KaribuTextField(
                  label: 'Nouveau mot de passe *',
                  controller: _passwordCtrl,
                  obscureText: true,
                  icon: LucideIcons.lock,
                  hint: 'Minimum 8 caractères',
                  errorText:
                      _passwordCtrl.text.isNotEmpty && _passwordCtrl.text.length < 8
                          ? 'Le mot de passe doit contenir au moins 8 caractères'
                          : null,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 16),
                KaribuTextField(
                  label: 'Confirmer le mot de passe *',
                  controller: _confirmCtrl,
                  obscureText: true,
                  icon: LucideIcons.lock,
                  hint: 'Répétez le mot de passe',
                  errorText: _confirmCtrl.text.isNotEmpty &&
                          _passwordCtrl.text != _confirmCtrl.text
                      ? 'Les mots de passe ne correspondent pas'
                      : null,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 24),
                KaribuButton(
                  label: 'Mettre à jour mon mot de passe',
                  onPressed: _passwordValid && !_submitting ? _submit : null,
                  loading: _submitting,
                  foreground: _passwordValid
                      ? null
                      : scheme.onSurfaceVariant.withValues(alpha: 0.4),
                  background: _passwordValid
                      ? null
                      : scheme.primary.withValues(alpha: 0.12),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInfoPage() {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: GlassCard(
          radius: KaribuRadius.xl3,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const InfoBanner(
                message:
                    'Renseignez vos informations personnelles.\n'
                    'Ces données seront utilisées pour vos pointages.',
                tone: InfoBannerTone.info,
                autoDismiss: false,
              ),
              const SizedBox(height: 24),
              KaribuTextField(
                label: 'Prénom *',
                controller: _prenomCtrl,
                icon: LucideIcons.user,
                hint: 'Votre prénom',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              KaribuTextField(
                label: 'Nom *',
                controller: _nomCtrl,
                icon: LucideIcons.badge,
                hint: 'Votre nom de famille',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 24),
              KaribuTextField(
                label: 'Mot de passe *',
                controller: _passwordCtrl,
                obscureText: true,
                icon: LucideIcons.lock,
                hint: 'Minimum 8 caractères',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              KaribuTextField(
                label: 'Confirmer le mot de passe *',
                controller: _confirmCtrl,
                obscureText: true,
                icon: LucideIcons.lock,
                hint: 'Répétez le mot de passe',
                errorText: _confirmCtrl.text.isNotEmpty &&
                        _passwordCtrl.text != _confirmCtrl.text
                    ? 'Les mots de passe ne correspondent pas'
                    : _passwordCtrl.text.isNotEmpty &&
                            _passwordCtrl.text.length < 8
                        ? 'Minimum 8 caractères'
                        : null,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 32),
              KaribuButton(
                label: 'Suivant',
                icon: LucideIcons.arrowRight,
                onPressed: _infoValid ? _nextPage : null,
                foreground: _infoValid
                    ? null
                    : scheme.onSurfaceVariant.withValues(alpha: 0.4),
                background: _infoValid
                    ? null
                    : scheme.primary.withValues(alpha: 0.12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSignaturePage() {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final hasInk = _sigCtrl?.isNotEmpty ?? false;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: GlassCard(
          radius: KaribuRadius.xl3,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const InfoBanner(
                message:
                    'Tracez votre signature de référence.\n'
                    'Elle sera utilisée pour valider vos pointages.',
                tone: InfoBannerTone.info,
                autoDismiss: false,
              ),
              const SizedBox(height: 20),
              // Pad de signature : surface glass avec liseré pointillé.
              Container(
                height: 180,
                decoration: BoxDecoration(
                  color: extras.glass,
                  borderRadius: KaribuRadius.rXl2,
                  border: Border.fromBorderSide(
                    BorderSide(color: extras.glassBorder),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(
                      painter: _DashedBorderPainter(
                        color: scheme.outlineVariant.withValues(alpha: 0.7),
                      ),
                    ),
                    if (_sigCtrl != null)
                      Signature(
                        controller: _sigCtrl!,
                        backgroundColor: Colors.transparent,
                      ),
                    IgnorePointer(
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: hasInk ? 0 : 1,
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.penLine,
                                size: 16,
                                color: scheme.onSurfaceVariant
                                    .withValues(alpha: 0.8),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Tracez votre signature ici',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 18 / 13,
                                    color: scheme.onSurfaceVariant
                                        .withValues(alpha: 0.8),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: hasInk
                      ? () {
                          _sigCtrl?.clear();
                          setState(() {});
                        }
                      : null,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 44),
                  ),
                  child: const Text('Effacer'),
                ),
              ),
              const SizedBox(height: 16),
              // Consentement RGPD : les couleurs de la case cochée viennent du
              // thème global ; le conteneur passe au vert lagon une fois coché.
              GestureDetector(
                onTap: () => setState(() => _rgpdConsent = !_rgpdConsent),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _rgpdConsent
                        ? scheme.secondary.withValues(alpha: 0.10)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(KaribuRadius.xl),
                    border: Border.all(
                      color: _rgpdConsent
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
                              value: _rgpdConsent,
                              onChanged: (v) =>
                                  setState(() => _rgpdConsent = v ?? false),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            'J\'accepte la politique de confidentialité et le traitement de mes données personnelles '
                            '(géolocalisation, signature, horaires) conformément au RGPD. *',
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
                label: 'Terminer',
                onPressed:
                    hasInk && !_submitting && _rgpdConsent ? _submit : null,
                loading: _submitting,
                foreground: hasInk && _rgpdConsent
                    ? null
                    : scheme.onSurfaceVariant.withValues(alpha: 0.4),
                background: hasInk && _rgpdConsent
                    ? null
                    : scheme.primary.withValues(alpha: 0.12),
              ),
              const SizedBox(height: 10),
              KaribuButton(
                label: 'Retour',
                variant: KaribuButtonVariant.glass,
                icon: LucideIcons.chevronLeft,
                onPressed: _submitting ? null : _prevPage,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Liseré pointillé du pad de signature (dash 5 / espace 5).
class _DashedBorderPainter extends CustomPainter {
  final Color color;

  _DashedBorderPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
              0.6, 0.6, size.width - 1.2, size.height - 1.2),
          const Radius.circular(KaribuRadius.xl2 - 1),
        ),
      );
    const dash = 5.0;
    const gap = 5.0;
    for (final metric in path.computeMetrics()) {
      double dist = 0;
      while (dist < metric.length) {
        final next = math.min(dist + dash, metric.length);
        canvas.drawPath(metric.extractPath(dist, next), paint);
        dist = next + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color;
}
