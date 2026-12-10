import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

/// Auto-sliding image carousel with dot indicators.
/// Used on both the customer product details page and the admin product detail page.
class ProductImageCarousel extends StatefulWidget {
  final List<String> images;
  final double height;
  final String? heroTag;
  final Color dotActiveColor;
  final Color backgroundColor;
  final Duration autoPlayInterval;

  const ProductImageCarousel({
    super.key,
    required this.images,
    this.height = 300,
    this.heroTag,
    this.dotActiveColor = AppColors.primary,
    this.backgroundColor = const Color(0xFFF8FAFC),
    this.autoPlayInterval = const Duration(seconds: 3),
  });

  @override
  State<ProductImageCarousel> createState() => _ProductImageCarouselState();
}

class _ProductImageCarouselState extends State<ProductImageCarousel> {
  final PageController _pageController = PageController();
  int _current = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.images.length > 1) {
      _startAutoPlay();
    }
  }

  void _startAutoPlay() {
    _timer?.cancel();
    _timer = Timer.periodic(widget.autoPlayInterval, (_) {
      if (!mounted) return;
      final next = (_current + 1) % widget.images.length;
      _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final images = widget.images.isEmpty ? [''] : widget.images;

    return SizedBox(
      height: widget.height,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          // ── PageView ──────────────────────────────────────────────────
          PageView.builder(
            controller: _pageController,
            itemCount: images.length,
            onPageChanged: (i) => setState(() => _current = i),
            itemBuilder: (context, index) {
              final url = images[index];
              final isFirst = index == 0 && widget.heroTag != null;

              final imageWidget = url.trim().isNotEmpty
                  ? Image.network(
                      url,
                      fit: BoxFit.contain,
                      width: double.infinity,
                      height: widget.height,
                      errorBuilder: (_, __, ___) => Center(
                        child: Icon(
                          Icons.eco_rounded,
                          size: 80,
                          color: AppColors.primary.withOpacity(0.35),
                        ),
                      ),
                      loadingBuilder: (_, child, progress) {
                        if (progress == null) return child;
                        return Center(
                          child: CircularProgressIndicator(
                            value: progress.expectedTotalBytes != null
                                ? progress.cumulativeBytesLoaded /
                                    progress.expectedTotalBytes!
                                : null,
                            strokeWidth: 2,
                            color: AppColors.primary,
                          ),
                        );
                      },
                    )
                  : Center(
                      child: Icon(
                        Icons.eco_rounded,
                        size: 80,
                        color: AppColors.primary.withOpacity(0.35),
                      ),
                    );

              return Container(
                color: widget.backgroundColor,
                child: isFirst
                    ? Hero(
                        tag: widget.heroTag!,
                        child: imageWidget,
                      )
                    : imageWidget,
              );
            },
          ),

          // ── Dot indicators ────────────────────────────────────────────
          if (images.length > 1)
            Positioned(
              bottom: 12,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(images.length, (i) {
                  final isActive = _current == i;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    height: 7,
                    width: isActive ? 22 : 7,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: isActive
                          ? widget.dotActiveColor
                          : Colors.white.withOpacity(0.7),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.15),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ),

          // ── Left / Right tap zones for manual swipe hint ──────────────
          Positioned.fill(
            child: Row(
              children: [
                // Tap left to go back
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: images.length > 1
                        ? () {
                            _timer?.cancel();
                            _pageController.previousPage(
                              duration: const Duration(milliseconds: 400),
                              curve: Curves.easeInOutCubic,
                            );
                            _startAutoPlay();
                          }
                        : null,
                  ),
                ),
                // Tap right to go forward
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: images.length > 1
                        ? () {
                            _timer?.cancel();
                            _pageController.nextPage(
                              duration: const Duration(milliseconds: 400),
                              curve: Curves.easeInOutCubic,
                            );
                            _startAutoPlay();
                          }
                        : null,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
