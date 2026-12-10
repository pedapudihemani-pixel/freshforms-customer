import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/app_animations.dart';

// ═══════════════════════════════════════════════════════════════════════════
// QuantityButton — Blinkit/Swiggy style vertical-flip ADD → counter
// Matches the AnimatedAddToCartButton animation used in ProductCard
// so every screen in the app feels identical.
// ═══════════════════════════════════════════════════════════════════════════

class QuantityButton extends StatefulWidget {
  final int quantity;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final double height;
  final double width;
  final bool isLarge;
  final Color accentColor;
  final double borderRadius;

  const QuantityButton({
    super.key,
    required this.quantity,
    required this.onIncrement,
    required this.onDecrement,
    this.height = 36,
    this.width = 84,
    this.isLarge = false,
    this.accentColor = AppColors.primary,
    this.borderRadius = 6.0,
  });

  @override
  State<QuantityButton> createState() => _QuantityButtonState();
}

class _QuantityButtonState extends State<QuantityButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flipCtrl;
  late final Animation<double> _flipAnim;
  late int _displayQty;

  @override
  void initState() {
    super.initState();
    _displayQty = widget.quantity;
    _flipCtrl = AnimationController(
      vsync: this,
      value: widget.quantity > 0 ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 320),
      reverseDuration: const Duration(milliseconds: 240),
    );
    _flipAnim = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _flipCtrl,
        curve: Curves.easeInOutCubic,
        reverseCurve: Curves.easeInOut,
      ),
    );
  }

  @override
  void didUpdateWidget(QuantityButton old) {
    super.didUpdateWidget(old);
    // 0 → 1+ : flip forward to counter
    if (old.quantity == 0 && widget.quantity > 0) {
      _flipCtrl.forward().then((_) {
        if (mounted) setState(() => _displayQty = widget.quantity);
      });
    }
    // 1+ → 0 : flip back to ADD
    else if (old.quantity > 0 && widget.quantity == 0) {
      setState(() => _displayQty = 0);
      _flipCtrl.reverse();
    }
    // Otherwise just update the number inside counter
    else if (old.quantity != widget.quantity) {
      _displayQty = widget.quantity;
    }
  }

  @override
  void dispose() {
    _flipCtrl.dispose();
    super.dispose();
  }

  Matrix4 _rotateX(double v) {
    final angle = v * math.pi;
    return Matrix4.identity()
      ..setEntry(3, 2, 0.001)
      ..rotateX(angle);
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.isLarge ? 44.0 : widget.height;
    final w = widget.isLarge ? 120.0 : widget.width;
    final radius = widget.borderRadius;

    return AnimatedBuilder(
      animation: _flipAnim,
      builder: (_, __) {
        final showCounter = _flipAnim.value > 0.5;
        return Transform(
          transform: _rotateX(_flipAnim.value),
          alignment: Alignment.center,
          child: showCounter
              ? Transform(
                  transform: Matrix4.identity()..rotateX(math.pi),
                  alignment: Alignment.center,
                  child: _buildCounter(h, w, radius),
                )
              : _buildAddButton(h, w, radius),
        );
      },
    );
  }

  // ── Outlined "ADD" button (shown when quantity == 0) ─────────────────
  Widget _buildAddButton(double h, double w, double radius) {
    return PressableScale(
      pressScale: 0.95,
      onTap: widget.onIncrement,
      child: SizedBox(
        height: h,
        width: w,
        child: Container(
          decoration: BoxDecoration(
            color: widget.accentColor,
            borderRadius: BorderRadius.circular(radius),
            boxShadow: [
              BoxShadow(
                color: widget.accentColor.withOpacity(0.35),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(radius),
            child: InkWell(
              onTap: widget.onIncrement,
              borderRadius: BorderRadius.circular(radius),
              splashColor: Colors.white.withOpacity(0.15),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.add_rounded,
                      size: 16,
                      color: Colors.white,
                      weight: 900,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      'ADD',
                      style: AppTextStyles.button.copyWith(
                        color: Colors.white,
                        fontSize: widget.isLarge ? 14 : 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Filled +/- counter (shown when quantity >= 1) ────────────────────
  Widget _buildCounter(double h, double w, double radius) {
    return SizedBox(
      height: h,
      width: w,
      child: Container(
        decoration: BoxDecoration(
          color: widget.accentColor.withOpacity(0.08),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: widget.accentColor, width: 1.3),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(radius),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _tapButton(
                icon: Icons.remove_rounded,
                onTap: widget.onDecrement,
                isLarge: widget.isLarge,
                radius: radius,
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                reverseDuration: const Duration(milliseconds: 180),
                transitionBuilder: (child, anim) {
                  // FADE: strictly bounded [0,1] curve — NEVER overshoots
                  final fade = CurvedAnimation(
                    parent: anim,
                    curve: Curves.easeOutCubic,
                    reverseCurve: Curves.easeInCubic,
                  );
                  // SCALE: independent manually-tweened spring with safe clamp.
                  // Overshoot (~1.06) lives ONLY in output double, never goes
                  // back through Curve.transform to cause range assertions.
                  final springScale = anim.drive(Tween<double>(begin: 0.78, end: 1.0).chain(
                    CurveTween(curve: _BouncyScaleCurve()),
                  ));
                  return FadeTransition(
                    opacity: fade,
                    child: ScaleTransition(scale: springScale, child: child),
                  );
                },
                child: Text(
                  '$_displayQty',
                  key: ValueKey<int>(_displayQty),
                  style: AppTextStyles.button.copyWith(
                    color: widget.accentColor,
                    fontSize: widget.isLarge ? 16 : 14,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              _tapButton(
                icon: Icons.add_rounded,
                onTap: widget.onIncrement,
                isLarge: widget.isLarge,
                radius: radius,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tapButton({
    required IconData icon,
    required VoidCallback onTap,
    required bool isLarge,
    required double radius,
  }) {
    return PressableScale(
      pressScale: 0.85,
      duration: const Duration(milliseconds: 100),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: isLarge ? 11 : 7,
          vertical: isLarge ? 10 : 6,
        ),
        child: Icon(
          icon,
          size: isLarge ? 20 : 17,
          color: widget.accentColor,
          weight: 900,
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────────────────
// Safe bouncy scale curve — overshoots ~1.06, but internally clamps t input
// before evaluating, so it NEVER causes the "t outside [0,1]" assertion
// regardless of how Flutter's anim system drives it.
// ──────────────────────────────────────────────────────────────────────────
class _BouncyScaleCurve extends Curve {
  @override
  double transform(double t) {
    final clamped = t.clamp(0.0, 1.0);
    // Based on easeOutBack but fully self-contained & input-safe
    const c1 = 1.70158;
    const c3 = c1 + 1;
    final x = clamped;
    // output: 0 → 1.06 (~) → 1.0
    return 1 + c3 * math.pow(x - 1, 3) + c1 * math.pow(x - 1, 2);
  }
}
