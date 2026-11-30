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
  });

  final String? imageUrl;
  final String? name;
  final double radius;
  final IconData fallbackIcon;
  final Color? backgroundColor;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final resolvedUrl = ApiConstants.resolveUrl(imageUrl);
    final bgColor = backgroundColor ?? const Color(0xFFEFF6FF);
    final fgColor = iconColor ?? const Color(0xFF2563EB);

    final trimmedName = name?.trim() ?? '';
    final initial = trimmedName.isNotEmpty
        ? trimmedName.characters.first.toUpperCase()
        : null;

    return CircleAvatar(
      radius: radius,
      backgroundColor: bgColor,
      backgroundImage: resolvedUrl != null ? NetworkImage(resolvedUrl) : null,
      onBackgroundImageError: resolvedUrl != null ? (_, _) {} : null,
      child: resolvedUrl == null
          ? (initial != null
          ? Text(
        initial,
        style: TextStyle(
          color: fgColor,
          fontWeight: FontWeight.w700,
          fontSize: radius * 0.78,
        ),
      )
          : Icon(fallbackIcon, color: fgColor, size: radius * 1.05))
          : null,
    );
  }
}