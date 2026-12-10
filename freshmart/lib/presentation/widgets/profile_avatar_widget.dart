import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import '../../core/network/api_config.dart';
import '../../core/theme/app_colors.dart';

/// Renders a circular profile avatar that gracefully supports:
/// - Direct local file [localFile] picked by user (via [Image.file])
/// - Base64 data URIs (`data:image/jpeg;base64,...`) via [Image.memory]
/// - Relative backend upload paths (`/uploads/...`) resolved to full backend URLs
/// - Absolute HTTPS URLs via [Image.network]
/// - Clean fallback icon
class ProfileAvatarWidget extends StatelessWidget {
  final String? imageUrl;
  final File? localFile;
  final double size;
  final double iconSize;
  final IconData fallbackIcon;
  final Color? borderColor;
  final double borderWidth;
  final List<BoxShadow>? boxShadow;

  const ProfileAvatarWidget({
    super.key,
    this.imageUrl,
    this.localFile,
    this.size = 52,
    this.iconSize = 28,
    this.fallbackIcon = Icons.person_rounded,
    this.borderColor,
    this.borderWidth = 0,
    this.boxShadow,
  });

  @override
  Widget build(BuildContext context) {
    Widget imageWidget;
    if (localFile != null) {
      imageWidget = Image.file(
        localFile!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _fallback(),
      );
    } else {
      final raw = (imageUrl ?? '').trim();
      final resolved = ApiConfig.resolveImageUrl(raw);

      if (resolved.isEmpty) {
        imageWidget = _fallback();
      } else if (resolved.startsWith('data:')) {
        try {
          final commaIdx = resolved.indexOf(',');
          final base64Part =
              commaIdx != -1 ? resolved.substring(commaIdx + 1) : resolved;
          final bytes = base64Decode(base64Part.trim());
          imageWidget = Image.memory(
            bytes,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _fallback(),
          );
        } catch (_) {
          imageWidget = _fallback();
        }
      } else {
        imageWidget = Image.network(
          resolved,
          width: size,
          height: size,
          fit: BoxFit.cover,
          key: ValueKey(resolved),
          errorBuilder: (_, __, ___) => _fallback(),
        );
      }
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.primaryLight,
        boxShadow: boxShadow,
        border: borderColor != null && borderWidth > 0
            ? Border.all(color: borderColor!, width: borderWidth)
            : null,
      ),
      child: ClipOval(child: imageWidget),
    );
  }

  Widget _fallback() {
    return Container(
      width: size,
      height: size,
      color: AppColors.primaryLight,
      alignment: Alignment.center,
      child: Icon(
        fallbackIcon,
        color: AppColors.primary,
        size: iconSize,
      ),
    );
  }
}
