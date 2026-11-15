import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart';
import '../../core/services/adresse_gouv_service.dart';

class PointageMap extends StatefulWidget {
  final double lat;
  final double lng;
  final double? accuracyMeters;
  final double height;

  const PointageMap({
    super.key,
    required this.lat,
    required this.lng,
    this.accuracyMeters,
    this.height = 180,
  });

  @override
  State<PointageMap> createState() => _PointageMapState();
}

class _PointageMapState extends State<PointageMap> {
  String? _address;
  bool _loadingAddress = true;

  @override
  void initState() {
    super.initState();
    _fetchAddress();
  }

  Future<void> _fetchAddress() async {
    try {
      final result = await AdresseGouvService.reverse(
        lat: widget.lat,
        lng: widget.lng,
      );
      if (result != null && mounted) {
        setState(() {
          _address = result.label;
          _loadingAddress = false;
        });
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => _loadingAddress = false);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final accuracy = widget.accuracyMeters;
    final accuracyBad = accuracy != null && accuracy > 50;
    final point = LatLng(widget.lat, widget.lng);

    return ClipRRect(
      borderRadius: BorderRadius.circular(KaribuRadius.xl2),
      child: Stack(
        children: [
          SizedBox(
            height: widget.height,
            child: FlutterMap(
              options: MapOptions(
                initialCenter: point,
                initialZoom: 16,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.none,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.sirel976.karibu',
                  maxNativeZoom: 19,
                ),
                if (accuracy != null)
                  CircleLayer(
                    circles: [
                      CircleMarker(
                        point: point,
                        radius: accuracy,
                        useRadiusInMeter: true,
                        color: scheme.primary.withValues(alpha: 0.15),
                        borderStrokeWidth: 1,
                        borderColor: scheme.primary.withValues(alpha: 0.4),
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: point,
                      width: 44,
                      height: 44,
                      alignment: Alignment.topCenter,
                      child: const _PinMarker(),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            left: 10,
            right: 10,
            bottom: 10,
            child: AnimatedOpacity(
              duration: AppDurations.dropdown,
              curve: AppCurves.easeOut,
              opacity: _loadingAddress ? 0.6 : 1,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(KaribuRadius.lg),
                  border: Border.fromBorderSide(BorderSide(color: extras.glassEdge)),
                  boxShadow: KaribuShadows.card(scheme.brightness),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.mapPin, size: 16, color: scheme.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _loadingAddress
                            ? 'Localisation…'
                            : (_address ?? 'Adresse indisponible'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontSize: 12,
                          height: 16 / 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (accuracy != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: accuracyBad
                              ? extras.warningContainer
                              : scheme.secondary.withValues(alpha: 0.15),
                          borderRadius: KaribuRadius.full,
                        ),
                        child: Text(
                          '± ${accuracy.toStringAsFixed(0)} m',
                          style: TextStyle(
                            color: accuracyBad
                                ? extras.onWarningContainer
                                : scheme.secondary,
                            fontWeight: FontWeight.w500,
                            fontSize: 10,
                            height: 14 / 10,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PinMarker extends StatefulWidget {
  const _PinMarker();

  @override
  State<_PinMarker> createState() => _PinMarkerState();
}

class _PinMarkerState extends State<_PinMarker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
    lowerBound: 0,
    upperBound: 1,
  );

  @override
  void initState() {
    super.initState();
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        final eased = AppCurves.easeOut.transform(_ctrl.value);
        final drop = (1 - eased) * 24;
        final scale = 0.7 + 0.3 * eased;
        return Transform.translate(
          offset: Offset(0, -drop),
          child: Transform.scale(
            alignment: Alignment.bottomCenter,
            scale: scale,
            child: child,
          ),
        );
      },
      child: Container(
        alignment: Alignment.topCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: scheme.primary,
                shape: BoxShape.circle,
                border: Border.all(color: scheme.surface, width: 3),
                boxShadow: [
                  BoxShadow(
                    color: scheme.primary.withValues(alpha: 0.5),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(LucideIcons.mapPin, color: scheme.onPrimary, size: 14),
            ),
            Transform.translate(
              offset: const Offset(0, -4),
              child: ClipPath(
                clipper: _PinTipClipper(),
                child: Container(
                  width: 12,
                  height: 12,
                  color: scheme.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PinTipClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final p = Path();
    p.moveTo(size.width / 2, size.height);
    p.lineTo(0, 0);
    p.lineTo(size.width, 0);
    p.close();
    return p;
  }

  @override
  bool shouldReclip(covariant _PinTipClipper oldClipper) => false;
}
