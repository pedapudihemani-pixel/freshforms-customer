import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AppSnackBar — unified snackbar for customer (green) and admin (violet)
// ─────────────────────────────────────────────────────────────────────────────

enum SnackType { success, error, info, warning }

class AppSnackBar {
  AppSnackBar._();

  static void show(
    BuildContext context, {
    required String message,
    SnackType type = SnackType.info,
    bool isAdmin = false,
    Duration duration = const Duration(seconds: 3),
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final colors = _colorsFor(type, isAdmin);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: duration,
          backgroundColor: Colors.transparent,
          elevation: 0,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          padding: EdgeInsets.zero,
          content: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: BoxDecoration(
              color: colors.bg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.border, width: 1),
              boxShadow: [
                BoxShadow(
                  color: colors.shadow,
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: colors.iconBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(colors.icon, color: colors.iconColor, size: 16),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'Manrope',
                    ),
                  ),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: onAction,
                    child: Text(
                      actionLabel,
                      style: TextStyle(
                        color: colors.iconColor,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        fontFamily: 'Manrope',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
  }

  static void success(BuildContext context, String message,
          {bool isAdmin = false}) =>
      show(context, message: message, type: SnackType.success, isAdmin: isAdmin);

  static void error(BuildContext context, String message,
          {bool isAdmin = false}) =>
      show(context, message: message, type: SnackType.error, isAdmin: isAdmin);

  static void info(BuildContext context, String message,
          {bool isAdmin = false}) =>
      show(context, message: message, type: SnackType.info, isAdmin: isAdmin);

  static void warning(BuildContext context, String message,
          {bool isAdmin = false}) =>
      show(context, message: message, type: SnackType.warning, isAdmin: isAdmin);

  static _SnackColors _colorsFor(SnackType type, bool isAdmin) {
    final accent = isAdmin ? const Color(0xFF7C3AED) : AppColors.primary;
    switch (type) {
      case SnackType.success:
        return _SnackColors(
          bg: isAdmin ? const Color(0xFFF5F3FF) : const Color(0xFFECFDF5),
          border: isAdmin ? const Color(0xFFDDD6FE) : const Color(0xFFBBF7D0),
          text: isAdmin ? const Color(0xFF1E1B4B) : const Color(0xFF065F46),
          icon: Icons.check_circle_rounded,
          iconColor: accent,
          iconBg: accent.withOpacity(0.12),
          shadow: accent.withOpacity(0.12),
        );
      case SnackType.error:
        return _SnackColors(
          bg: const Color(0xFFFEF2F2),
          border: const Color(0xFFFECACA),
          text: const Color(0xFF7F1D1D),
          icon: Icons.error_rounded,
          iconColor: const Color(0xFFDC2626),
          iconBg: const Color(0xFFDC2626).withOpacity(0.12),
          shadow: const Color(0xFFDC2626).withOpacity(0.10),
        );
      case SnackType.warning:
        return _SnackColors(
          bg: const Color(0xFFFFFBEB),
          border: const Color(0xFFFDE68A),
          text: const Color(0xFF78350F),
          icon: Icons.warning_rounded,
          iconColor: const Color(0xFFD97706),
          iconBg: const Color(0xFFD97706).withOpacity(0.12),
          shadow: const Color(0xFFD97706).withOpacity(0.10),
        );
      case SnackType.info:
        return _SnackColors(
          bg: isAdmin ? const Color(0xFFF5F3FF) : const Color(0xFFEFF6FF),
          border: isAdmin ? const Color(0xFFDDD6FE) : const Color(0xFFBFDBFE),
          text: isAdmin ? const Color(0xFF1E1B4B) : const Color(0xFF1E3A5F),
          icon: Icons.info_rounded,
          iconColor: isAdmin ? const Color(0xFF7C3AED) : const Color(0xFF2563EB),
          iconBg: (isAdmin ? const Color(0xFF7C3AED) : const Color(0xFF2563EB))
              .withOpacity(0.12),
          shadow: (isAdmin ? const Color(0xFF7C3AED) : const Color(0xFF2563EB))
              .withOpacity(0.10),
        );
    }
  }
}

class _SnackColors {
  final Color bg, border, text, iconColor, iconBg, shadow;
  final IconData icon;
  const _SnackColors({
    required this.bg,
    required this.border,
    required this.text,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.shadow,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// AppDialog — unified dialog for customer (green) and admin (violet)
// ─────────────────────────────────────────────────────────────────────────────

class AppDialog {
  AppDialog._();

  /// Generic confirm dialog — two buttons
  static Future<bool?> confirm(
    BuildContext context, {
    required String title,
    required String message,
    String confirmLabel = 'Confirm',
    String cancelLabel = 'Cancel',
    bool isDestructive = false,
    bool isAdmin = false,
    IconData? icon,
  }) {
    HapticFeedback.mediumImpact();
    final accent = isAdmin ? const Color(0xFF7C3AED) : AppColors.primary;
    final btnColor = isDestructive ? const Color(0xFFDC2626) : accent;

    return showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withOpacity(0.4),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: btnColor.withOpacity(0.12),
                blurRadius: 30,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(22, 24, 22, 16),
                decoration: BoxDecoration(
                  color: btnColor.withOpacity(0.06),
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(22)),
                ),
                child: Row(
                  children: [
                    if (icon != null) ...[
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: btnColor.withOpacity(0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, color: btnColor, size: 20),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF111827),
                          fontFamily: 'Manrope',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Body
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.55,
                        color: Color(0xFF6B7280),
                        fontFamily: 'Manrope',
                      ),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        // Cancel
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF6B7280),
                              side: const BorderSide(
                                  color: Color(0xFFE5E7EB)),
                              padding:
                                  const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(
                              cancelLabel,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                                fontFamily: 'Manrope',
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Confirm
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: btnColor,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding:
                                  const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(
                              confirmLabel,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                fontFamily: 'Manrope',
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Info / alert dialog — single OK button
  static Future<void> alert(
    BuildContext context, {
    required String title,
    required String message,
    String okLabel = 'Got It',
    bool isAdmin = false,
    IconData? icon,
  }) {
    HapticFeedback.lightImpact();
    final accent = isAdmin ? const Color(0xFF7C3AED) : AppColors.primary;

    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withOpacity(0.4),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: accent.withOpacity(0.12),
                blurRadius: 30,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(22, 24, 22, 16),
                decoration: BoxDecoration(
                  color: accent.withOpacity(0.06),
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(22)),
                ),
                child: Row(
                  children: [
                    if (icon != null) ...[
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: accent.withOpacity(0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, color: accent, size: 20),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF111827),
                          fontFamily: 'Manrope',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.55,
                        color: Color(0xFF6B7280),
                        fontFamily: 'Manrope',
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding:
                              const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          okLabel,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            fontFamily: 'Manrope',
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Logout confirmation — pre-built shortcut
  static Future<bool?> logout(BuildContext context, {bool isAdmin = false}) {
    return confirm(
      context,
      title: 'Log Out',
      message: isAdmin
          ? 'Are you sure you want to log out of the Admin panel?'
          : 'Are you sure you want to log out from Freshies Farms?',
      confirmLabel: 'Log Out',
      cancelLabel: 'Stay',
      isDestructive: true,
      isAdmin: isAdmin,
      icon: Icons.logout_rounded,
    );
  }

  /// Order cancellation dialog with selectable & custom reason options.
  /// Returns the selected/entered reason string if confirmed, or `null` if dismissed.
  static Future<String?> cancelOrder(
    BuildContext context, {
    String initialReason =
        'Customer requested order cancellation before dispatch',
  }) {
    HapticFeedback.mediumImpact();
    const btnColor = Color(0xFFDC2626);
    const reasons = <String>[
      'Customer requested order cancellation before dispatch',
      'Ordered by mistake',
      'Need to change delivery address or slot',
      'Delivery time is taking too long',
      'Other reason',
    ];

    String selectedReason = reasons.contains(initialReason)
        ? initialReason
        : reasons.first;
    final customController = TextEditingController(
      text: reasons.contains(initialReason) ? '' : initialReason,
    );

    return showDialog<String>(
      context: context,
      barrierColor: Colors.black.withOpacity(0.4),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final isOther = selectedReason == 'Other reason';
          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: btnColor.withOpacity(0.12),
                    blurRadius: 30,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Header
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
                      decoration: BoxDecoration(
                        color: btnColor.withOpacity(0.06),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(22),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: btnColor.withOpacity(0.12),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.cancel_outlined,
                              color: btnColor,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'Cancel Order?',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF111827),
                                fontFamily: 'Manrope',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Body
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Please select a reason for cancelling this order:',
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.45,
                              color: Color(0xFF6B7280),
                              fontFamily: 'Manrope',
                            ),
                          ),
                          const SizedBox(height: 12),
                          ...reasons.map((reason) {
                            final isSelected = selectedReason == reason;
                            return GestureDetector(
                              onTap: () =>
                                  setState(() => selectedReason = reason),
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? btnColor.withOpacity(0.06)
                                      : const Color(0xFFF9FAFB),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isSelected
                                        ? btnColor
                                        : const Color(0xFFE5E7EB),
                                    width: isSelected ? 1.4 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      isSelected
                                          ? Icons.radio_button_checked_rounded
                                          : Icons.radio_button_off_rounded,
                                      size: 18,
                                      color: isSelected
                                          ? btnColor
                                          : const Color(0xFF9CA3AF),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        reason,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: isSelected
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: const Color(0xFF111827),
                                          fontFamily: 'Manrope',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                          if (isOther) ...[
                            const SizedBox(height: 4),
                            TextField(
                              controller: customController,
                              maxLines: 2,
                              style: const TextStyle(
                                fontSize: 13,
                                fontFamily: 'Manrope',
                              ),
                              decoration: InputDecoration(
                                hintText: 'Enter cancellation reason...',
                                hintStyle: const TextStyle(
                                  fontSize: 12.5,
                                  color: Color(0xFF9CA3AF),
                                  fontFamily: 'Manrope',
                                ),
                                filled: true,
                                fillColor: const Color(0xFFF9FAFB),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: const BorderSide(
                                    color: Color(0xFFE5E7EB),
                                  ),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: const BorderSide(
                                    color: Color(0xFFE5E7EB),
                                  ),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: const BorderSide(
                                    color: btnColor,
                                    width: 1.4,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFF6B7280),
                                    side: const BorderSide(
                                      color: Color(0xFFE5E7EB),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 13,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  child: const Text(
                                    'No, Keep',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      fontFamily: 'Manrope',
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: () {
                                    final customText =
                                        customController.text.trim();
                                    final finalReason = isOther
                                        ? (customText.isNotEmpty
                                            ? customText
                                            : 'Customer requested order cancellation before dispatch')
                                        : selectedReason;
                                    Navigator.pop(ctx, finalReason);
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: btnColor,
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 13,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  child: const Text(
                                    'Yes, Cancel',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                      fontFamily: 'Manrope',
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
