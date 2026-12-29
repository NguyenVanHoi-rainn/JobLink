import 'package:flutter/material.dart';
import '../core/constants/api_constants.dart';

class AppAvatar extends StatelessWidget {
  const AppAvatar({
    super.key,
    this.imageUrl,
    this.name,
    this.radius = 24,
    this.fallbackIcon = Icons.person_rounded,
    this.backgroundColor,
    this.iconColor,
    this.preferIcon,
  });

  final String? imageUrl;
  final String? name;
  final double radius;
  final IconData fallbackIcon;
  final Color? backgroundColor;
  final Color? iconColor;

  final bool? preferIcon;

  @override
  Widget build(BuildContext context) {
    final rawResolved = ApiConstants.resolveUrl(imageUrl)?.trim();
    final resolvedUrl = (rawResolved != null && rawResolved.isNotEmpty)
        ? rawResolved
        : null;
    final bgColor = backgroundColor ?? const Color(0xFFEFF6FF);
    final fgColor = iconColor ?? const Color(0xFF2563EB);

    final trimmedName = name?.trim() ?? '';
    final initial = trimmedName.isNotEmpty
        ? trimmedName.characters.first.toUpperCase()
        : null;

    final bool useIcon = preferIcon ?? (fallbackIcon != Icons.person_rounded);
    final Widget fallback = Center(
      child: (!useIcon && initial != null)
          ? Text(
        initial,
        style: TextStyle(
          color: fgColor,
          fontWeight: FontWeight.w700,
          fontSize: radius * 0.78,
        ),
      )
          : Icon(fallbackIcon, color: fgColor, size: radius * 1.05),
    );

    final diameter = radius * 2;

    return SizedBox.square(
      dimension: diameter,
      child: ClipOval(
        child: ColoredBox(
          color: bgColor,
          child: resolvedUrl == null
              ? fallback
              : Image.network(
            resolvedUrl,
            width: diameter,
            height: diameter,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            loadingBuilder: (context, child, loadingProgress) =>
            loadingProgress == null ? child : fallback,
            errorBuilder: (context, error, stackTrace) => fallback,
          ),
        ),
      ),
    );
  }
}