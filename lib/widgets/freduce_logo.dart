import 'package:flutter/material.dart';

class FReduceLogo extends StatelessWidget {
  final double size;

  const FReduceLogo({super.key, this.size = 40});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/freduce_logo.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'FReduce logo',
    );
  }
}
