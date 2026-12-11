import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart';

/// Label de champ du design system Web (label-md : 14/20 w500,
/// couleur on-surface-variant).
class KaribuFieldLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;

  const KaribuFieldLabel({super.key, required this.text, this.trailing});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                height: 20 / 14,
                fontWeight: FontWeight.w500,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Champ de saisie Karibu Dagoni : fond field-bg translucide, bord field-border,
/// focus primary avec halo (ring) — reprenant la surcharge globale des inputs
/// du Web. Le texte saisi et le placeholder restent lisibles en dark comme en
/// light (contrastes vérifiés sur les deux rôles).
class KaribuTextField extends StatefulWidget {
  final TextEditingController? controller;
  final String label;
  final String? hint;
  final String? errorText;
  final bool obscureText;
  final bool enabled;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final IconData? icon;
  final Widget? suffix;
  final String? helper;
  final ValueChanged<String>? onChanged;
  final int? maxLines;
  final int? maxLength;
  final FocusNode? focusNode;

  const KaribuTextField({
    super.key,
    this.controller,
    required this.label,
    this.hint,
    this.errorText,
    this.obscureText = false,
    this.enabled = true,
    this.keyboardType,
    this.inputFormatters,
    this.icon,
    this.suffix,
    this.helper,
    this.onChanged,
    this.maxLines = 1,
    this.maxLength,
    this.focusNode,
  });

  @override
  State<KaribuTextField> createState() => _KaribuTextFieldState();
}

class _KaribuTextFieldState extends State<KaribuTextField> {
  late final FocusNode _focusNode = widget.focusNode ?? FocusNode();
  bool _ownFocusNode = false;
  bool _obscured = true;

  @override
  void initState() {
    super.initState();
    _ownFocusNode = widget.focusNode == null;
    if (_ownFocusNode) {
      _focusNode.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    if (_ownFocusNode) _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final focused = _focusNode.hasFocus;
    final hasError = widget.errorText != null;

    final border = Border.fromBorderSide(
      BorderSide(
        color: hasError
            ? scheme.error
            : focused
                ? extras.fieldFocusBorder
                : extras.fieldBorder,
        width: focused || hasError ? 1.5 : 1,
      ),
    );

    Widget? suffix = widget.suffix;
    if (widget.obscureText) {
      suffix = IconButton(
        tooltip: _obscured ? 'Afficher le mot de passe' : 'Masquer le mot de passe',
        icon: Icon(
          _obscured ? LucideIcons.eye : LucideIcons.eyeOff,
          size: 20,
          color: scheme.onSurfaceVariant,
        ),
        onPressed: () => setState(() => _obscured = !_obscured),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        KaribuFieldLabel(text: widget.label),
        AnimatedContainer(
          duration: AppDurations.transition,
          decoration: BoxDecoration(
            color: widget.enabled
                ? (focused ? extras.glassStrong : extras.fieldBackground)
                : extras.fieldBackground.withValues(alpha: 0.55),
            borderRadius: KaribuRadius.rXl,
            border: border,
            boxShadow: focused && !hasError
                ? [BoxShadow(color: extras.focusRing, blurRadius: 12, spreadRadius: 2)]
                : null,
          ),
          child: Row(
            children: [
              if (widget.icon != null) ...[
                const SizedBox(width: 12),
                Icon(widget.icon, size: 18, color: focused ? scheme.primary : scheme.onSurfaceVariant),
              ],
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focusNode,
                  enabled: widget.enabled,
                  obscureText: widget.obscureText && _obscured,
                  keyboardType: widget.keyboardType,
                  inputFormatters: widget.inputFormatters,
                  maxLines: widget.maxLines,
                  maxLength: widget.maxLength,
                  onChanged: widget.onChanged,
                  style: TextStyle(
                    fontSize: 14,
                    height: 20 / 14,
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w400,
                  ),
                  cursorColor: scheme.primary,
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: widget.icon != null ? 8 : 14,
                      vertical: 14,
                    ),
                    hintText: widget.hint,
                    hintStyle: TextStyle(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                      fontSize: 14,
                      height: 20 / 14,
                    ),
                    counterText: '',
                    suffixIcon: suffix,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 2),
            child: Text(
              widget.errorText!,
              style: TextStyle(fontSize: 12, height: 16 / 12, color: scheme.error),
            ),
          )
        else if (widget.helper != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 2),
            child: Text(
              widget.helper!,
              style: TextStyle(fontSize: 12, height: 16 / 12, color: scheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

/// Champ « sélecteur » non éditable (heure, date, liste) : même langage que
/// [KaribuTextField], avec un chevron et une zone tactile pleine largeur.
class KaribuPickerField extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;
  final bool enabled;

  const KaribuPickerField({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        KaribuFieldLabel(text: label),
        Material(
          color: enabled ? extras.fieldBackground : extras.fieldBackground.withValues(alpha: 0.55),
          borderRadius: KaribuRadius.rXl,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: KaribuRadius.rXl,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: KaribuRadius.rXl,
                border: Border.fromBorderSide(BorderSide(color: extras.fieldBorder)),
              ),
              child: Row(
                children: [
                  Icon(icon, size: 18, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      value,
                      style: TextStyle(
                        fontSize: 14,
                        height: 20 / 14,
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                  Icon(LucideIcons.chevronDown, size: 16, color: scheme.onSurfaceVariant.withValues(alpha: 0.6)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
