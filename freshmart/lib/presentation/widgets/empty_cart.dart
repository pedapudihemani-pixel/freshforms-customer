import 'dart:math' as math;
import 'package:flutter/material.dart';

class EmptyCartView extends StatelessWidget {
  const EmptyCartView({
    super.key,
    required this.onStartShopping,
    this.title = 'Your cart is empty',
    this.subtitle = 'Everything fresh is one tap away.',
    this.buttonLabel = 'Start shopping',
    this.items = const [],
    this.primary = const Color(0xFF0F9D4A),
    this.primaryDark = const Color(0xFF0F7A3D),
  });

  final VoidCallback onStartShopping;
  final String title;
  final String subtitle;
  final String buttonLabel;
  final List<String> items;
  final Color primary;
  final Color primaryDark;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final txt = dark ? const Color(0xFFE8F5E9) : const Color(0xFF1B3A24);
    final sub = dark ? const Color(0xFF9DB8A5) : const Color(0xFF5F7A68);

    final size = math.min(MediaQuery.of(context).size.width * 0.62, 250.0);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildArt(size, dark),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: txt,
              ),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 13.5,
                  height: 1.4,
                  color: sub,
                ),
              ),
            ),
            const SizedBox(height: 20),
            _buildButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildArt(double size, bool dark) {
    final s = size / 290;

    return Container(
      width: 104 * s,
      height: 104 * s,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: dark
              ? const [Color(0xFF1F4A2E), Color(0xFF173322)]
              : const [Colors.white, Color(0xFFE6F5E0)],
        ),
        boxShadow: [
          BoxShadow(
            color: primaryDark.withOpacity(0.25),
            blurRadius: 26,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Text('🛒', style: TextStyle(fontSize: 52 * s, height: 1)),
          Positioned(
            right: -4 * s,
            top: -4 * s,
            child: Container(
              width: 32 * s,
              height: 32 * s,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: primary,
              ),
              child: Text(
                '+',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24 * s,
                  fontWeight: FontWeight.w700,
                  height: 1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildButton() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          colors: [primary, primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: primaryDark.withOpacity(0.22),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onStartShopping,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
            child: Text(
              buttonLabel,
              style: const TextStyle(
                fontFamily: 'Manrope',
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
