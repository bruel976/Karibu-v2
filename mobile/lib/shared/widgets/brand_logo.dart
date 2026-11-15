import 'package:flutter/material.dart';

class BrandLogo extends StatelessWidget {
  final double size;
  final double radius;

  const BrandLogo({
    super.key,
    this.size = 80,
    this.radius = 18,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.asset(
        'assets/logo.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
      ),
    );
  }
}
