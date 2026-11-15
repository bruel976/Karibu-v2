import 'package:flutter/material.dart';
import '../../app/theme.dart';

class PressScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final HitTestBehavior behavior;
  final bool enabled;

  const PressScale({
    super.key,
    required this.child,
    this.onTap,
    this.scale = 0.97,
    this.behavior = HitTestBehavior.opaque,
    this.enabled = true,
  });

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    value: 1,
    lowerBound: 0.9,
    upperBound: 1,
    duration: AppDurations.pressOut,
    reverseDuration: AppDurations.pressIn,
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  bool get _active => widget.enabled && widget.onTap != null;

  void _down(_) => _ctrl.animateTo(widget.scale, curve: AppCurves.easeOut);
  void _up(_) => _ctrl.animateTo(1, curve: AppCurves.easeOut);
  void _cancel() => _ctrl.animateTo(1, curve: AppCurves.easeOut);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: widget.behavior,
      onTapDown: _active ? _down : null,
      onTapUp: _active ? _up : null,
      onTapCancel: _active ? _cancel : null,
      onTap: _active ? widget.onTap : null,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, child) => Transform.scale(
          scale: _ctrl.value,
          alignment: Alignment.center,
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}
