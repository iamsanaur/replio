import 'package:flutter/material.dart';

/// Scales logo height from the smaller screen dimension so it stays proportional
/// on phones, tablets, and foldables.
abstract final class ReplioLogoSizing {
  /// Large mark: splash & auth heroes.
  static double hero(BuildContext context) {
    final s = MediaQuery.sizeOf(context).shortestSide;
    return (s * 0.185).clamp(56.0, 120.0);
  }

  /// Slightly larger for splash emphasis.
  static double splash(BuildContext context) {
    final s = MediaQuery.sizeOf(context).shortestSide;
    return (s * 0.22).clamp(72.0, 140.0);
  }

  /// App bar / inline compact.
  static double compact(BuildContext context) {
    final s = MediaQuery.sizeOf(context).shortestSide;
    return (s * 0.078).clamp(24.0, 38.0);
  }
}

/// Replio mark on white — matches [ReplioTheme] scaffold background.
class ReplioLogo extends StatelessWidget {
  const ReplioLogo({
    super.key,
    required this.height,
    this.fit = BoxFit.contain,
  });

  /// Height derived from [MediaQuery] shortest side (recommended for most screens).
  factory ReplioLogo.hero(BuildContext context, {Key? key}) {
    return ReplioLogo(
      key: key,
      height: ReplioLogoSizing.hero(context),
    );
  }

  factory ReplioLogo.splash(BuildContext context, {Key? key}) {
    return ReplioLogo(
      key: key,
      height: ReplioLogoSizing.splash(context),
    );
  }

  factory ReplioLogo.compact(BuildContext context, {Key? key}) {
    return ReplioLogo(
      key: key,
      height: ReplioLogoSizing.compact(context),
    );
  }

  final double height;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/logo.png',
      height: height,
      fit: fit,
      filterQuality: FilterQuality.high,
    );
  }
}
