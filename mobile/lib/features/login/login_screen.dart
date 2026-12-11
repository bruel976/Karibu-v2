import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart';
import '../../core/api/api_error_messages.dart';
import '../../core/api/auth_api.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/providers/theme_mode_provider.dart';
import '../../shared/widgets/app_snackbars.dart';
import '../../shared/widgets/brand_logo.dart';
import '../../shared/widgets/info_banner.dart';
import '../../shared/widgets/karibu_button.dart';
import '../../shared/widgets/karibu_fields.dart';
import '../../shared/widgets/karibu_scaffold.dart';
import '../../shared/widgets/states.dart';

enum _LoginMode { phone, email }

enum _AuthFlow { password, otp }

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _otpController = TextEditingController();
  _LoginMode _mode = _LoginMode.email;
  _AuthFlow _authFlow = _AuthFlow.password;
  bool _loading = false;
  bool _otpSent = false;
  String _otpPurpose = 'login';
  String _otpMode = 'email';
  bool _otpModeLoading = false;

  /// Le challenge OTP courant est mort côté serveur (trop de codes erronés ou
  /// code expiré) : aucun code ne peut plus le débloquer, seul un nouvel envoi
  /// remet l'utilisateur en marche.
  bool _otpChallengeDead = false;

  /// Message affiché en clair au-dessus du champ de code. Il reste à l'écran
  /// (contrairement à un SnackBar) parce que l'action à faire est juste en
  /// dessous et qu'un employé en intervention ne lit pas forcément un message
  /// qui disparaît au bout de quatre secondes.
  String? _otpNotice;
  bool _otpNoticeIsError = false;

  /// Anti-martèlement du bouton de renvoi : le serveur ne tolère que 5 envois
  /// par quart d'heure, autant ne pas les brûler en trois secondes.
  static const int _resendCooldownSeconds = 30;
  Timer? _resendTimer;
  int _resendCountdown = 0;

  @override
  void initState() {
    super.initState();
    // Listen on the controllers themselves rather than relying on TextField's
    // onChanged: that callback isn't reliably fired for OS-level input
    // injections (e.g. `adb shell input text`, password managers, autofill,
    // some IME paste paths), which left the submit button stuck disabled.
    _phoneController.addListener(_onTextChanged);
    _emailController.addListener(_onTextChanged);
    _passwordController.addListener(_onTextChanged);
    _otpController.addListener(_onTextChanged);
    unawaited(_fetchOtpMode());
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _phoneController.removeListener(_onTextChanged);
    _emailController.removeListener(_onTextChanged);
    _passwordController.removeListener(_onTextChanged);
    _otpController.removeListener(_onTextChanged);
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  String get _normalizedPhone =>
      _phoneController.text.replaceAll(RegExp(r'\s'), '');

  bool get _phoneLooksValid {
    final v = _normalizedPhone;
    final core = v.startsWith('+') ? v.substring(1) : v;
    return core.length >= 8 &&
        core.length <= 15 &&
        RegExp(r'^[0-9]+$').hasMatch(core);
  }

  bool get _emailLooksValid {
    final v = _emailController.text.trim();
    if (v.isEmpty) return false;
    final at = v.indexOf('@');
    if (at <= 0) return false;
    final dot = v.indexOf('.', at);
    return dot > at + 1 && dot < v.length - 1;
  }

  bool get _identifierValid =>
      _mode == _LoginMode.phone ? _phoneLooksValid : _emailLooksValid;

  bool get _otpUsesEmail => _otpMode == 'email';

  bool get _canResend => !_loading && _resendCountdown == 0;

  String get _resendLabel {
    final base = _otpChallengeDead
        ? 'Recevoir un nouveau code'
        : 'Renvoyer le code';
    return _resendCountdown > 0 ? '$base ($_resendCountdown s)' : base;
  }

  Future<void> _fetchOtpMode() async {
    setState(() => _otpModeLoading = true);
    try {
      _otpMode = await AuthApi.fetchOtpMode();
    } catch (_) {
      _otpMode = 'email';
    } finally {
      if (mounted) setState(() => _otpModeLoading = false);
    }
  }

  bool get _canSubmit {
    if (_authFlow == _AuthFlow.otp) {
      if (!_otpSent) {
        return _otpUsesEmail ? _emailLooksValid : _phoneLooksValid;
      }
      // Challenge mort : valider ne peut plus rien produire d'autre que la même
      // erreur. Le bouton est éteint pour que le regard tombe sur le seul geste
      // qui débloque la situation, « Recevoir un nouveau code ».
      if (_otpChallengeDead) return false;
      return _otpController.text.length == 6;
    }
    return _identifierValid && _passwordController.text.length >= 4;
  }

  Future<void> _submit() async {
    if (!_canSubmit || _loading) return;
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    try {
      if (_authFlow == _AuthFlow.otp) {
        if (!_otpSent) {
          if (_otpUsesEmail) {
            await ref
                .read(authProvider.notifier)
                .sendOtp(
                  email: _emailController.text.trim(),
                  purpose: _otpPurpose,
                );
          } else {
            await ref
                .read(authProvider.notifier)
                .sendOtp(phone: _normalizedPhone, purpose: _otpPurpose);
          }
          setState(() {
            _otpSent = true;
            _otpChallengeDead = false;
            _otpNoticeIsError = false;
            _otpNotice = _otpUsesEmail
                ? 'Un code à 6 chiffres vient de vous être envoyé par email.'
                : 'Un code à 6 chiffres vient de vous être envoyé par SMS.';
          });
          _startResendCountdown();
          return;
        }
        await ref
            .read(authProvider.notifier)
            .verifyOtp(
              phone: _otpUsesEmail ? null : _normalizedPhone,
              email: _otpUsesEmail ? _emailController.text.trim() : null,
              code: _otpController.text,
              purpose: _otpPurpose,
            );
      } else {
        final notifier = ref.read(authProvider.notifier);
        if (_mode == _LoginMode.phone) {
          await notifier.loginWithPassword(
            phone: _normalizedPhone,
            password: _passwordController.text,
          );
        } else {
          await notifier.loginWithPassword(
            email: _emailController.text.trim(),
            password: _passwordController.text,
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      final message = userMessageForError(e);
      final onCodeStep = _authFlow == _AuthFlow.otp && _otpSent;

      if (onCodeStep && requiresNewOtpCode(e)) {
        // Cul-de-sac évité : on reste sur l'étape du code (le numéro saisi est
        // bon, le faire retaper serait une punition), on vide le code mort, on
        // éteint « Valider » et on rend le renvoi immédiatement disponible.
        _otpController.clear();
        _resendTimer?.cancel();
        setState(() {
          _otpChallengeDead = true;
          _otpNotice = message;
          _otpNoticeIsError = true;
          _resendCountdown = 0;
        });
        return;
      }

      if (onCodeStep && isRetryableOtpCode(e)) {
        // Code faux mais challenge encore vivant : on vide le champ pour éviter
        // six appuis sur « effacer », et on laisse réessayer.
        _otpController.clear();
        setState(() {
          _otpNotice = message;
          _otpNoticeIsError = true;
        });
        return;
      }

      if (onCodeStep) {
        setState(() {
          _otpNotice = message;
          _otpNoticeIsError = true;
        });
        return;
      }

      showKaribuSnackBar(
        context,
        message: message,
        tone: KaribuSnackBarTone.error,
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Redemande un code pour l'identifiant déjà saisi.
  Future<void> _resendOtp() async {
    if (_loading || _resendCountdown > 0) return;
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    try {
      await ref
          .read(authProvider.notifier)
          .sendOtp(
            phone: _otpUsesEmail ? null : _normalizedPhone,
            email: _otpUsesEmail ? _emailController.text.trim() : null,
            purpose: _otpPurpose,
          );
      if (!mounted) return;
      _otpController.clear();
      setState(() {
        _otpChallengeDead = false;
        _otpNoticeIsError = false;
        _otpNotice = _otpUsesEmail
            ? 'Un nouveau code vous a été envoyé par email.'
            : 'Un nouveau code vous a été envoyé par SMS.';
      });
      _startResendCountdown();
    } catch (e) {
      if (!mounted) return;
      // L'envoi a échoué (souvent RATE_LIMITED) : on garde l'état bloqué et on
      // dit quoi faire, plutôt que de laisser croire qu'un code est en route.
      setState(() {
        _otpNotice = userMessageForError(e);
        _otpNoticeIsError = true;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _startResendCountdown() {
    _resendTimer?.cancel();
    setState(() => _resendCountdown = _resendCooldownSeconds);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _resendCountdown = _resendCountdown > 0 ? _resendCountdown - 1 : 0;
        if (_resendCountdown == 0) timer.cancel();
      });
    });
  }

  /// Remise à zéro de l'état OTP quand on change d'étape ou de flux.
  void _resetOtpState() {
    _resendTimer?.cancel();
    _resendCountdown = 0;
    _otpSent = false;
    _otpChallengeDead = false;
    _otpNotice = null;
    _otpNoticeIsError = false;
    _otpController.clear();
  }

  void _toggleMode() {
    setState(() {
      _mode = _mode == _LoginMode.phone ? _LoginMode.email : _LoginMode.phone;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final isPhone = _mode == _LoginMode.phone;

    return KaribuScaffold(
      body: Stack(
        children: [
          // Deux halos décoratifs discrets, comme les blobs de /connexion :
          // dégradé radial sans blur (coût de rendu quasi nul).
          Positioned(
            top: -96,
            left: -72,
            child: _KaribuBlob(size: 280, color: scheme.primary, opacity: 0.20),
          ),
          Positioned(
            bottom: -120,
            right: -88,
            child: _KaribuBlob(size: 320, color: scheme.tertiary, opacity: 0.15),
          ),
          SafeArea(
            child: Stack(
              children: [
                // Toggle thème en haut à droite, comme la page /connexion du Web.
                Positioned(
                  top: 8,
                  right: 8,
                  child: _ThemeToggle(
                    onTap: () => ref.read(themeModeProvider.notifier).toggle(),
                  ),
                ),
                Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 24,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Grande carte glass centrale (radius 24, liseré fort,
                          // ombre « raised » du Web).
                          Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: extras.glass,
                              borderRadius: KaribuRadius.rXl3,
                              border: Border.fromBorderSide(
                                BorderSide(color: extras.glassBorderStrong),
                              ),
                              boxShadow: KaribuShadows.raised(
                                scheme.brightness,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Center(
                                  child: BrandLogo(size: 64, radius: 16),
                                ),
                                const SizedBox(height: 20),
                                Text(
                                  'Karibu Dagoni',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.headlineLarge,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Connectez-vous pour suivre vos interventions',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 14,
                                    height: 20 / 14,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 28),
                                if (_authFlow == _AuthFlow.password) ...[
                                  if (isPhone)
                                    KaribuTextField(
                                      key: const ValueKey('phone-field'),
                                      controller: _phoneController,
                                      label: 'Numéro de téléphone *',
                                      hint: 'Entrez votre numéro',
                                      icon: LucideIcons.smartphone,
                                      keyboardType: TextInputType.phone,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'[0-9 +]'),
                                        ),
                                        LengthLimitingTextInputFormatter(18),
                                      ],
                                    )
                                  else
                                    KaribuTextField(
                                      key: const ValueKey('email-field'),
                                      controller: _emailController,
                                      label: 'Email *',
                                      hint: 'Entrez votre email',
                                      icon: LucideIcons.mail,
                                      keyboardType: TextInputType.emailAddress,
                                    ),
                                  const SizedBox(height: 4),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton.icon(
                                      onPressed: _loading ? null : _toggleMode,
                                      icon: Icon(
                                        isPhone
                                            ? LucideIcons.mail
                                            : LucideIcons.smartphone,
                                        size: 16,
                                      ),
                                      label: Text(
                                        isPhone
                                            ? 'Utiliser mon email'
                                            : 'Utiliser mon numéro',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      style: TextButton.styleFrom(
                                        minimumSize: const Size(44, 44),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  KaribuTextField(
                                    controller: _passwordController,
                                    label: 'Mot de passe *',
                                    hint: 'Entrez votre mot de passe',
                                    obscureText: true,
                                    icon: LucideIcons.lock,
                                  ),
                                  const SizedBox(height: 20),
                                  KaribuButton(
                                    label: 'Se connecter',
                                    onPressed: _canSubmit ? _submit : null,
                                    loading: _loading,
                                    foreground: _canSubmit
                                        ? null
                                        : scheme.onSurfaceVariant.withValues(
                                            alpha: 0.4,
                                          ),
                                    background: _canSubmit
                                        ? null
                                        : scheme.primary.withValues(
                                            alpha: 0.12,
                                          ),
                                  ),
                                  const SizedBox(height: 8),
                                  Center(
                                    child: TextButton(
                                      onPressed: _loading
                                          ? null
                                          : () {
                                              setState(() {
                                                _authFlow = _AuthFlow.otp;
                                                _otpPurpose = 'password_reset';
                                                _resetOtpState();
                                              });
                                              _fetchOtpMode();
                                            },
                                      style: TextButton.styleFrom(
                                        minimumSize: const Size(44, 44),
                                      ),
                                      child: const Text(
                                        'Mot de passe oublié ?',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  KaribuButton(
                                    label: 'Première connexion / code d\'invitation',
                                    variant: KaribuButtonVariant.glass,
                                    icon: LucideIcons.messageSquare,
                                    onPressed: _loading
                                        ? null
                                        : () {
                                            setState(() {
                                              _authFlow = _AuthFlow.otp;
                                              _otpPurpose = 'login';
                                              _resetOtpState();
                                            });
                                            _fetchOtpMode();
                                          },
                                  ),
                                ] else ...[
                                  // OTP flow
                                  if (!_otpSent) ...[
                                    if (_otpModeLoading)
                                      const Padding(
                                        padding: EdgeInsets.all(16),
                                        child: Center(child: KaribuSpinner()),
                                      )
                                    else ...[
                                      if (_otpUsesEmail)
                                        KaribuTextField(
                                          key: const ValueKey(
                                            'otp-email-field',
                                          ),
                                          controller: _emailController,
                                          label: 'Adresse email *',
                                          hint: 'Entrez votre email',
                                          icon: LucideIcons.mail,
                                          keyboardType:
                                              TextInputType.emailAddress,
                                        )
                                      else
                                        KaribuTextField(
                                          key: const ValueKey(
                                            'otp-phone-field',
                                          ),
                                          controller: _phoneController,
                                          label: 'Numéro de téléphone *',
                                          hint: 'Entrez votre numéro',
                                          icon: LucideIcons.smartphone,
                                          keyboardType: TextInputType.phone,
                                          inputFormatters: [
                                            FilteringTextInputFormatter.allow(
                                              RegExp(r'[0-9 +]'),
                                            ),
                                            LengthLimitingTextInputFormatter(
                                              18,
                                            ),
                                          ],
                                        ),
                                      const SizedBox(height: 20),
                                      KaribuButton(
                                        label: _otpPurpose == 'password_reset'
                                            ? 'Recevoir le code de récupération'
                                            : 'Recevoir le code',
                                        onPressed: _canSubmit ? _submit : null,
                                        loading: _loading,
                                        foreground: _canSubmit
                                            ? null
                                            : scheme.onSurfaceVariant
                                                  .withValues(alpha: 0.4),
                                        background: _canSubmit
                                            ? null
                                            : scheme.primary.withValues(
                                                alpha: 0.12,
                                              ),
                                      ),
                                    ],
                                  ] else ...[
                                    // Champ de code : TextField nue (centrage +
                                    // letterSpacing 8 + neutralisation quand le
                                    // challenge est mort), habillée du même langage
                                    // glass que KaribuTextField.
                                    const KaribuFieldLabel(
                                      text: 'Code de vérification *',
                                    ),
                                    AnimatedContainer(
                                      duration: AppDurations.transition,
                                      decoration: BoxDecoration(
                                        color: extras.fieldBackground,
                                        borderRadius: KaribuRadius.rXl,
                                        border: Border.fromBorderSide(
                                          BorderSide(
                                            color: _otpChallengeDead
                                                ? scheme.error.withValues(
                                                    alpha: 0.6,
                                                  )
                                                : extras.fieldBorder,
                                          ),
                                        ),
                                      ),
                                      child: TextField(
                                        key: const ValueKey('otp-code-field'),
                                        controller: _otpController,
                                        enabled: !_otpChallengeDead,
                                        keyboardType: TextInputType.number,
                                        autocorrect: false,
                                        enableSuggestions: false,
                                        textInputAction: TextInputAction.done,
                                        textAlign: TextAlign.center,
                                        inputFormatters: [
                                          FilteringTextInputFormatter
                                              .digitsOnly,
                                          LengthLimitingTextInputFormatter(6),
                                        ],
                                        style: TextStyle(
                                          fontSize: 22,
                                          letterSpacing: 8,
                                          fontWeight: FontWeight.w600,
                                          color: scheme.onSurface,
                                        ),
                                        cursorColor: scheme.primary,
                                        decoration: InputDecoration(
                                          isDense: true,
                                          border: InputBorder.none,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 14,
                                                vertical: 14,
                                              ),
                                          hintText: '••••••',
                                          hintStyle: TextStyle(
                                            color: scheme.onSurfaceVariant
                                                .withValues(alpha: 0.8),
                                            fontSize: 22,
                                            letterSpacing: 8,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        onSubmitted: (_) => _submit(),
                                      ),
                                    ),
                                    if (_otpNotice != null) ...[
                                      const SizedBox(height: 12),
                                      // Message persistant : pas d'auto-dismiss,
                                      // l'action qui débloque est juste en dessous.
                                      InfoBanner(
                                        message: _otpNotice!,
                                        tone: _otpNoticeIsError
                                            ? InfoBannerTone.error
                                            : InfoBannerTone.info,
                                        autoDismiss: false,
                                      ),
                                    ],
                                    const SizedBox(height: 16),
                                    // Le renvoi devient l'action principale dès que le
                                    // challenge est mort : c'est le seul geste qui remet
                                    // l'utilisateur en marche, il doit être le plus visible.
                                    if (_otpChallengeDead)
                                      KaribuButton(
                                        key: const ValueKey(
                                          'otp-resend-button',
                                        ),
                                        label: _resendLabel,
                                        icon: LucideIcons.refreshCw,
                                        onPressed: _canResend
                                            ? _resendOtp
                                            : null,
                                        loading: _loading,
                                      )
                                    else
                                      KaribuButton(
                                        key: const ValueKey(
                                          'otp-resend-button',
                                        ),
                                        label: _resendLabel,
                                        variant: KaribuButtonVariant.glass,
                                        icon: LucideIcons.refreshCw,
                                        onPressed: _canResend
                                            ? _resendOtp
                                            : null,
                                        foreground: _canResend
                                            ? null
                                            : scheme.onSurfaceVariant
                                                  .withValues(alpha: 0.4),
                                      ),
                                    const SizedBox(height: 8),
                                    Center(
                                      child: TextButton(
                                        onPressed: _loading
                                            ? null
                                            : () => setState(_resetOtpState),
                                        style: TextButton.styleFrom(
                                          minimumSize: const Size(44, 44),
                                        ),
                                        child: Text(
                                          _otpUsesEmail
                                              ? 'Modifier l\'email'
                                              : 'Modifier le numéro',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    KaribuButton(
                                      label: _otpPurpose == 'password_reset'
                                          ? 'Continuer'
                                          : 'Se connecter',
                                      onPressed: _canSubmit ? _submit : null,
                                      loading: _loading,
                                      foreground: _canSubmit
                                          ? null
                                          : scheme.onSurfaceVariant.withValues(
                                              alpha: 0.4,
                                            ),
                                      background: _canSubmit
                                          ? null
                                          : scheme.primary.withValues(
                                              alpha: 0.12,
                                            ),
                                    ),
                                  ],
                                  const SizedBox(height: 12),
                                  Center(
                                    child: TextButton(
                                      onPressed: _loading
                                          ? null
                                          : () => setState(() {
                                              _authFlow = _AuthFlow.password;
                                              _otpPurpose = 'login';
                                              _resetOtpState();
                                            }),
                                      style: TextButton.styleFrom(
                                        minimumSize: const Size(44, 44),
                                      ),
                                      child: const Text(
                                        'Connexion par mot de passe',
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'Créé par Sirel976 — version 1.0.0 — 2025',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bouton de bascule de thème (Sun/Moon) — même position et rendu que le
/// ThemeToggle de la page /connexion du Web.
class _ThemeToggle extends ConsumerWidget {
  final VoidCallback onTap;

  const _ThemeToggle({required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return KaribuIconButton(
      tooltip: isDark ? 'Passer en mode clair' : 'Passer en mode sombre',
      icon: isDark ? LucideIcons.sun : LucideIcons.moon,
      size: 19,
      color: scheme.onSurfaceVariant,
      onPressed: onTap,
    );
  }
}

/// Halo décoratif radial (bord doux sans ImageFilter, donc peu coûteux).
class _KaribuBlob extends StatelessWidget {
  final double size;
  final Color color;
  final double opacity;

  const _KaribuBlob({
    required this.size,
    required this.color,
    required this.opacity,
  });

  @override
  Widget build(BuildContext context) {
    final base = color.withValues(alpha: opacity);
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [base, base.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}
