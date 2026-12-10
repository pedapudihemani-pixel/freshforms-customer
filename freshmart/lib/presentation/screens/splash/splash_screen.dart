import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/services/firebase_notification_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/page_transitions.dart';
import '../main_navigation_screen.dart';

/// Freshies Farms splash:
/// veggies, fruits, bread, milk etc. drop from the top, bounce,
/// gather into the centre and the (unchanged) logo is revealed.
class SplashScreen extends StatefulWidget {
  final VoidCallback? onFinished;
  const SplashScreen({super.key, this.onFinished});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  // ---------------------------------------------------------------------------
  // Timeline (seconds). Change _speed to make everything faster / slower.
  //   _speed = 1.0  -> about 5.2 s splash
  //   _speed = 1.4  -> about 3.7 s splash
  // ---------------------------------------------------------------------------
  static const double _speed = 1.0;
  static const double _timeline = 5.2;

  static const double _dropDur = 1.5;
  static const double _gatherStart = 2.7;
  static const double _gatherDur = 0.7;
  static const double _logoStart = 3.2;
  static const double _logoDur = 0.9;
  static const double _sparkleStart = 3.9;
  static const double _sparkleDur = 0.8;
  static const double _shineStart = 3.9;
  static const double _shineDur = 1.0;
  static const double _barStart = 3.4;

  static const double _itemSize = 34;
  static const double _logoCyFrac = 0.46;
  static const Curve _gatherCurve = Cubic(0.55, -0.25, 0.7, 1.0);

  static const List<_Item> _items = [
    _Item(_Kind.carrot, 0.080, 0.72, 0.7, -18),
    _Item(_Kind.bread, 0.173, 0.80, 0.1, 14),
    _Item(_Kind.tomato, 0.266, 0.72, 1.1, -10),
    _Item(_Kind.milk, 0.359, 0.80, 0.4, 20),
    _Item(_Kind.pumpkin, 0.452, 0.72, 0.0, -14),
    _Item(_Kind.egg, 0.545, 0.80, 0.9, 12),
    _Item(_Kind.brinjal, 0.638, 0.72, 0.3, -16),
    _Item(_Kind.cheese, 0.731, 0.80, 1.0, 10),
    _Item(_Kind.cabbage, 0.824, 0.72, 0.6, -12),
    _Item(_Kind.grapes, 0.917, 0.80, 0.2, 18),
  ];

  late final AnimationController _ctrl;
  bool _finished = false;
  bool _precached = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (_timeline * 1000 / _speed).round()),
    );
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) _proceedToNext();
    });
    _ctrl.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      precacheImage(
        AssetImage(AppAssets.logo),
        context,
        onError: (_, __) {},
      );
    }
  }

  void _proceedToNext() {
    if (_finished || !mounted) return;
    _finished = true;

    // Signal that app shell is ready for pending notification taps
    try {
      FirebaseNotificationService.instance.markAppShellReady();
    } catch (_) {}

    if (widget.onFinished != null) {
      widget.onFinished!();
      return;
    }

    Navigator.pushReplacement(
      context,
      FadeScalePageRoute(
        page: const MainNavigationScreen(initialIndex: 0),
      ),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          final h = c.maxHeight;
          return AnimatedBuilder(
            animation: _ctrl,
            builder: (context, _) {
              final t = _ctrl.value * _timeline;
              return Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.hardEdge,
                children: [
                  ..._buildItems(t, w, h),
                  _buildLogo(t, w, h),
                  ..._buildSparkles(t, w, h),
                  _buildBar(t, w, h),
                ],
              );
            },
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Falling items: drop -> squash -> bounce -> gather into logo
  // ---------------------------------------------------------------------------
  List<Widget> _buildItems(double t, double w, double h) {
    final out = <Widget>[];
    final logoCy = h * _logoCyFrac;
    final g = ((t - _gatherStart) / _gatherDur).clamp(0.0, 1.0);
    if (g >= 1.0) return out;
    final ge = g == 0.0 ? 0.0 : _gatherCurve.transform(g);

    for (final it in _items) {
      if (t < it.delay) continue;
      final cx = w * it.x;
      final top = h * it.row;
      final cy = top + _itemSize / 2;

      final p = ((t - it.delay) / _dropDur).clamp(0.0, 1.0);
      final pose = _evalPose(_dropKeys(it.tilt, top, h), p);
      final appear = (p / 0.06).clamp(0.0, 1.0);
      final opacity = (appear * (1.0 - ge)).clamp(0.0, 1.0);

      out.add(
        Positioned(
          left: cx - _itemSize / 2,
          top: top,
          width: _itemSize,
          height: _itemSize,
          child: Opacity(
            opacity: opacity,
            child: Transform.translate(
              offset: Offset((w / 2 - cx) * ge, (logoCy - cy) * ge),
              child: Transform.scale(
                scale: 1.0 - 0.75 * ge,
                child: Transform.translate(
                  offset: Offset(0, pose.y),
                  child: Transform(
                    alignment: Alignment.bottomCenter,
                    transform: Matrix4.rotationZ(pose.rot * math.pi / 180)
                      ..scale(pose.sx, pose.sy, 1.0),
                    child: RepaintBoundary(
                      child: CustomPaint(painter: _IconPainter(it.kind)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return out;
  }

  List<_Key> _dropKeys(double tilt, double top, double h) {
    return [
      _Key(0.00, y: -(top + 60), rot: tilt, curve: const Cubic(.55, 0, .9, .55)),
      const _Key(0.46),
      const _Key(0.50, sx: 1.22, sy: 0.78, curve: Cubic(.2, .7, .4, 1)),
      _Key(0.66,
          y: -h * 0.09,
          sx: 0.95,
          sy: 1.06,
          rot: tilt * -0.3,
          curve: const Cubic(.6, 0, .9, .4)),
      const _Key(0.80, sx: 1.1, sy: 0.9, curve: Cubic(.2, .7, .4, 1)),
      _Key(0.90,
          y: -h * 0.025,
          sx: 0.99,
          sy: 1.02,
          curve: const Cubic(.6, 0, .9, .4)),
      const _Key(1.00),
    ];
  }

  _Pose _evalPose(List<_Key> ks, double p) {
    for (int i = 0; i < ks.length - 1; i++) {
      final a = ks[i];
      final b = ks[i + 1];
      if (p <= b.p) {
        final l = ((p - a.p) / (b.p - a.p)).clamp(0.0, 1.0);
        final e = a.curve.transform(l);
        return _Pose(
          _lerp(a.y, b.y, e),
          _lerp(a.sx, b.sx, e),
          _lerp(a.sy, b.sy, e),
          _lerp(a.rot, b.rot, e),
        );
      }
    }
    final z = ks.last;
    return _Pose(z.y, z.sx, z.sy, z.rot);
  }

  // ---------------------------------------------------------------------------
  // Logo (image is untouched) with pop + shine sweep
  // ---------------------------------------------------------------------------
  Widget _buildLogo(double t, double w, double h) {
    if (t < _logoStart) return const SizedBox.shrink();

    final size = math.min(w * 0.64, 300.0);
    final p = ((t - _logoStart) / _logoDur).clamp(0.0, 1.0);

    const curve = Cubic(.2, .9, .3, 1);
    const ps = [0.0, 0.55, 0.8, 1.0];
    const ss = [0.55, 1.09, 0.98, 1.0];
    const os = [0.0, 1.0, 1.0, 1.0];
    double scale = 1.0;
    double opacity = 1.0;
    for (int i = 0; i < ps.length - 1; i++) {
      if (p <= ps[i + 1]) {
        final l = ((p - ps[i]) / (ps[i + 1] - ps[i])).clamp(0.0, 1.0);
        final e = curve.transform(l);
        scale = _lerp(ss[i], ss[i + 1], e);
        opacity = _lerp(os[i], os[i + 1], e).clamp(0.0, 1.0);
        break;
      }
    }

    // shine sweep
    final sp = ((t - _shineStart) / _shineDur).clamp(0.0, 1.0);
    Widget shine = const SizedBox.shrink();
    if (t >= _shineStart && sp < 1.0) {
      final e = Curves.easeInOut.transform(sp);
      shine = Positioned(
        left: size * (-0.5 + 1.8 * e),
        top: -size * 0.1,
        width: size * 0.28,
        height: size * 1.2,
        child: Transform(
          transform: Matrix4.skewX(-0.325),
          child: const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0x00FFFFFF),
                  Color(0xE6FFFFFF),
                  Color(0x00FFFFFF),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Positioned(
      left: (w - size) / 2,
      top: h * _logoCyFrac - size / 2,
      width: size,
      height: size,
      child: Opacity(
        opacity: opacity,
        child: Transform.scale(
          scale: scale,
          child: ClipOval(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  AppAssets.logo,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.shopping_basket_rounded,
                    size: 54,
                    color: AppColors.primary,
                  ),
                ),
                shine,
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Sparkles around the logo
  // ---------------------------------------------------------------------------
  List<Widget> _buildSparkles(double t, double w, double h) {
    const sparks = [
      _Spark(0.10, 0.14, 16, Color(0xFFF2A24A), 0.00),
      _Spark(0.88, 0.20, 14, Color(0xFF4C9A3C), 0.12),
      _Spark(0.06, 0.72, 12, Color(0xFF4C9A3C), 0.20),
      _Spark(0.92, 0.70, 18, Color(0xFFF2A24A), 0.06),
    ];
    final out = <Widget>[];
    for (final s in sparks) {
      final start = _sparkleStart + s.delay;
      if (t < start) continue;
      final p = ((t - start) / _sparkleDur).clamp(0.0, 1.0);
      if (p >= 1.0) continue;
      double scale;
      double op;
      if (p < 0.4) {
        final a = p / 0.4;
        scale = a;
        op = a;
      } else {
        final b = (p - 0.4) / 0.6;
        scale = 1.0 - 0.8 * b;
        op = 1.0 - b;
      }
      out.add(
        Positioned(
          left: w * s.x - s.size / 2,
          top: h * s.y - s.size / 2,
          width: s.size,
          height: s.size,
          child: Opacity(
            opacity: op.clamp(0.0, 1.0),
            child: Transform.rotate(
              angle: p * math.pi / 2,
              child: Transform.scale(
                scale: scale,
                child: CustomPaint(painter: _StarPainter(s.color)),
              ),
            ),
          ),
        ),
      );
    }
    return out;
  }

  // ---------------------------------------------------------------------------
  // Thin loading bar
  // ---------------------------------------------------------------------------
  Widget _buildBar(double t, double w, double h) {
    if (t < _barStart) return const SizedBox.shrink();
    final fade = ((t - _barStart) / 0.4).clamp(0.0, 1.0);
    final v = Curves.easeInOut
        .transform(((t - _barStart) / (_timeline - _barStart)).clamp(0.0, 1.0));
    return Positioned(
      left: w * 0.32,
      right: w * 0.32,
      bottom: h * 0.07,
      height: 4,
      child: Opacity(
        opacity: fade,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: v,
            minHeight: 4,
            backgroundColor: const Color(0xFFE6EFE3),
            valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
          ),
        ),
      ),
    );
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;
}

// =============================================================================
// Data helpers
// =============================================================================
enum _Kind {
  carrot,
  tomato,
  pumpkin,
  brinjal,
  cabbage,
  grapes,
  bread,
  milk,
  egg,
  cheese,
}

class _Item {
  final _Kind kind;
  final double x; // centre, fraction of width
  final double row; // top, fraction of height
  final double delay; // seconds
  final double tilt; // degrees while falling
  const _Item(this.kind, this.x, this.row, this.delay, this.tilt);
}

class _Key {
  final double p;
  final double y;
  final double sx;
  final double sy;
  final double rot;
  final Curve curve;
  const _Key(
      this.p, {
        this.y = 0,
        this.sx = 1,
        this.sy = 1,
        this.rot = 0,
        this.curve = Curves.linear,
      });
}

class _Pose {
  final double y;
  final double sx;
  final double sy;
  final double rot;
  const _Pose(this.y, this.sx, this.sy, this.rot);
}

class _Spark {
  final double x;
  final double y;
  final double size;
  final Color color;
  final double delay;
  const _Spark(this.x, this.y, this.size, this.color, this.delay);
}

// =============================================================================
// Sparkle star (4-point)
// =============================================================================
class _StarPainter extends CustomPainter {
  final Color color;
  const _StarPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final path = Path()
      ..moveTo(12, 0)
      ..cubicTo(13, 7, 17, 11, 24, 12)
      ..cubicTo(17, 13, 13, 17, 12, 24)
      ..cubicTo(11, 17, 7, 13, 0, 12)
      ..cubicTo(7, 11, 11, 7, 12, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _StarPainter old) => old.color != color;
}

// =============================================================================
// Item icons (drawn in code, no extra image assets needed). Canvas is 64 x 64.
// =============================================================================
class _IconPainter extends CustomPainter {
  final _Kind kind;
  const _IconPainter(this.kind);

  static Paint _f(int c) => Paint()
    ..style = PaintingStyle.fill
    ..isAntiAlias = true
    ..color = Color(c);

  static Paint _s(int c, double w) => Paint()
    ..style = PaintingStyle.stroke
    ..isAntiAlias = true
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = Color(c);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 64, size.height / 64);
    switch (kind) {
      case _Kind.carrot:
        _carrot(canvas);
        break;
      case _Kind.tomato:
        _tomato(canvas);
        break;
      case _Kind.pumpkin:
        _pumpkin(canvas);
        break;
      case _Kind.brinjal:
        _brinjal(canvas);
        break;
      case _Kind.cabbage:
        _cabbage(canvas);
        break;
      case _Kind.grapes:
        _grapes(canvas);
        break;
      case _Kind.bread:
        _bread(canvas);
        break;
      case _Kind.milk:
        _milk(canvas);
        break;
      case _Kind.egg:
        _egg(canvas);
        break;
      case _Kind.cheese:
        _cheese(canvas);
        break;
    }
    canvas.restore();
  }

  void _carrot(Canvas c) {
    final body = Path()
      ..moveTo(32, 62)
      ..cubicTo(23, 46, 17, 30, 23, 21)
      ..cubicTo(27, 15, 37, 15, 41, 21)
      ..cubicTo(47, 30, 41, 46, 32, 62)
      ..close();
    c.drawPath(body, _f(0xFFF08A24));
    final ln = _s(0xFFC96A12, 2.4);
    c.drawLine(const Offset(25, 30), const Offset(32, 30), ln);
    c.drawLine(const Offset(34, 40), const Offset(40, 40), ln);
    c.drawLine(const Offset(27, 46), const Offset(33, 46), ln);
    final leaf = Path()
      ..moveTo(32, 20)
      ..cubicTo(29, 10, 23, 6, 19, 4)
      ..cubicTo(25, 3, 30, 7, 32, 13)
      ..cubicTo(34, 7, 39, 3, 45, 4)
      ..cubicTo(41, 6, 35, 10, 32, 20)
      ..close();
    c.drawPath(leaf, _f(0xFF4C9A3C));
  }

  void _tomato(Canvas c) {
    c.drawOval(
      Rect.fromCenter(center: const Offset(32, 38), width: 50, height: 44),
      _f(0xFFE23D2C),
    );
    final hl = Path()
      ..moveTo(14, 34)
      ..cubicTo(16, 25, 23, 20, 31, 20);
    c.drawPath(hl, _s(0x73FFFFFF, 3.5));
    final calyx = Path()
      ..moveTo(32, 17)
      ..lineTo(37, 23)
      ..lineTo(45, 20)
      ..lineTo(42, 27)
      ..lineTo(49, 30)
      ..lineTo(41, 32)
      ..lineTo(42, 39)
      ..lineTo(35, 35)
      ..lineTo(28, 39)
      ..lineTo(29, 32)
      ..lineTo(21, 30)
      ..lineTo(28, 27)
      ..lineTo(25, 20)
      ..lineTo(33, 23)
      ..close();
    c.drawPath(calyx, _f(0xFF3F8A33));
  }

  void _pumpkin(Canvas c) {
    c.drawOval(
      Rect.fromCenter(center: const Offset(19, 38), width: 28, height: 40),
      _f(0xFFE8861F),
    );
    c.drawOval(
      Rect.fromCenter(center: const Offset(45, 38), width: 28, height: 40),
      _f(0xFFE8861F),
    );
    c.drawOval(
      Rect.fromCenter(center: const Offset(32, 38), width: 28, height: 44),
      _f(0xFFF5A03A),
    );
    c.drawLine(const Offset(32, 17), const Offset(32, 59), _s(0xFFD27414, 2));
    final stem = Path()
      ..moveTo(29, 17)
      ..cubicTo(29, 12, 30, 9, 33, 7)
      ..cubicTo(34, 10, 34, 13, 33, 17)
      ..close();
    c.drawPath(stem, _f(0xFF3F8A33));
  }

  void _brinjal(Canvas c) {
    final body = Path()
      ..moveTo(20, 14)
      ..cubicTo(11, 28, 12, 46, 25, 57)
      ..cubicTo(34, 64, 46, 58, 46, 46)
      ..cubicTo(46, 34, 41, 23, 35, 14)
      ..close();
    c.drawPath(body, _f(0xFF6B2F7A));
    final hl = Path()
      ..moveTo(21, 28)
      ..cubicTo(19, 36, 21, 44, 26, 50);
    c.drawPath(hl, _s(0x59FFFFFF, 3.5));
    final cap = Path()
      ..moveTo(17, 17)
      ..cubicTo(21, 8, 34, 7, 39, 16)
      ..cubicTo(34, 21, 22, 22, 17, 17)
      ..close();
    c.drawPath(cap, _f(0xFF3F8A33));
    final stem = Path()
      ..moveTo(28, 9)
      ..cubicTo(28, 5, 30, 3, 33, 2);
    c.drawPath(stem, _s(0xFF3F8A33, 3.5));
  }

  void _cabbage(Canvas c) {
    c.drawOval(
      Rect.fromCenter(center: const Offset(32, 38), width: 50, height: 44),
      _f(0xFF6FB552),
    );
    final dark = _s(0xFF4C9A3C, 3);
    c.drawPath(
      Path()
        ..moveTo(12, 36)
        ..cubicTo(20, 22, 44, 22, 52, 36),
      dark,
    );
    c.drawPath(
      Path()
        ..moveTo(13, 44)
        ..cubicTo(23, 52, 41, 52, 51, 44),
      dark,
    );
    final vein = _s(0xFFD9EFC4, 2.6);
    c.drawLine(const Offset(32, 18), const Offset(32, 56), vein);
    c.drawPath(
      Path()
        ..moveTo(20, 28)
        ..cubicTo(24, 36, 24, 46, 22, 54),
      vein,
    );
    c.drawPath(
      Path()
        ..moveTo(44, 28)
        ..cubicTo(40, 36, 40, 46, 42, 54),
      vein,
    );
  }

  void _grapes(Canvas c) {
    final purple = _f(0xFF7A3F9A);
    const berries = [
      [20.0, 24.0, 9.0],
      [38.0, 24.0, 9.0],
      [29.0, 37.0, 9.0],
      [47.0, 37.0, 8.0],
      [12.0, 37.0, 8.0],
      [38.0, 50.0, 8.0],
      [21.0, 50.0, 8.0],
    ];
    for (final b in berries) {
      c.drawCircle(Offset(b[0], b[1]), b[2], purple);
    }
    final shine = _f(0x59FFFFFF);
    c.drawCircle(const Offset(17, 21), 2.6, shine);
    c.drawCircle(const Offset(35, 21), 2.6, shine);
    c.drawCircle(const Offset(26, 34), 2.6, shine);
    c.drawPath(
      Path()
        ..moveTo(29, 15)
        ..cubicTo(29, 10, 32, 6, 37, 5),
      _s(0xFF3F8A33, 3.5),
    );
    final leaf = Path()
      ..moveTo(33, 11)
      ..cubicTo(37, 6, 45, 6, 48, 11)
      ..cubicTo(43, 15, 37, 15, 33, 11)
      ..close();
    c.drawPath(leaf, _f(0xFF4C9A3C));
  }

  void _bread(Canvas c) {
    final loaf = Path()
      ..moveTo(7, 30)
      ..cubicTo(7, 19, 18, 12, 32, 12)
      ..cubicTo(46, 12, 57, 19, 57, 30)
      ..cubicTo(57, 34, 55, 36, 52, 37)
      ..lineTo(52, 53)
      ..cubicTo(52, 56, 50, 58, 47, 58)
      ..lineTo(17, 58)
      ..cubicTo(14, 58, 12, 56, 12, 53)
      ..lineTo(12, 37)
      ..cubicTo(9, 36, 7, 34, 7, 30)
      ..close();
    c.drawPath(loaf, _f(0xFFE0A458));
    final cut = _s(0xFFF8DFA6, 3.5);
    c.drawLine(const Offset(21, 24), const Offset(26, 33), cut);
    c.drawLine(const Offset(32, 21), const Offset(37, 30), cut);
    c.drawLine(const Offset(43, 24), const Offset(48, 33), cut);
    c.drawLine(const Offset(12, 48), const Offset(52, 48), _s(0xFFC47F2D, 2.5));
  }

  void _milk(Canvas c) {
    final body = Path()
      ..moveTo(17, 24)
      ..lineTo(47, 24)
      ..lineTo(47, 58)
      ..arcToPoint(const Offset(44, 61),
          radius: const Radius.circular(3), clockwise: true)
      ..lineTo(20, 61)
      ..arcToPoint(const Offset(17, 58),
          radius: const Radius.circular(3), clockwise: true)
      ..close();
    c.drawPath(body, _f(0xFFFFFFFF));
    c.drawPath(body, _s(0xFF5F93D1, 3));
    final top = Path()
      ..moveTo(17, 24)
      ..lineTo(23, 10)
      ..lineTo(41, 10)
      ..lineTo(47, 24)
      ..close();
    c.drawPath(top, _f(0xFF5F93D1));
    c.drawRect(const Rect.fromLTWH(17, 33, 30, 14), _f(0xFF8CB8EA));
    final drop = Path()
      ..moveTo(32, 35)
      ..cubicTo(29, 39, 28, 41, 28, 43)
      ..arcToPoint(const Offset(36, 43),
          radius: const Radius.circular(4), clockwise: false)
      ..cubicTo(36, 41, 35, 39, 32, 35)
      ..close();
    c.drawPath(drop, _f(0xFFFFFFFF));
  }

  void _egg(Canvas c) {
    final egg = Path()
      ..moveTo(32, 5)
      ..cubicTo(20, 5, 12, 28, 12, 40)
      ..cubicTo(12, 52, 21, 59, 32, 59)
      ..cubicTo(43, 59, 52, 52, 52, 40)
      ..cubicTo(52, 28, 44, 5, 32, 5)
      ..close();
    c.drawPath(egg, _f(0xFFFDF1D8));
    c.drawPath(egg, _s(0xFFDCB77A, 2.6));
    c.drawPath(
      Path()
        ..moveTo(20, 38)
        ..cubicTo(21, 29, 25, 20, 30, 16),
      _s(0xFFFFFFFF, 4),
    );
  }

  void _cheese(Canvas c) {
    final wedge = Path()
      ..moveTo(5, 46)
      ..lineTo(58, 20)
      ..lineTo(58, 48)
      ..arcToPoint(const Offset(54, 52),
          radius: const Radius.circular(4), clockwise: true)
      ..lineTo(9, 52)
      ..arcToPoint(const Offset(5, 48),
          radius: const Radius.circular(4), clockwise: true)
      ..close();
    c.drawPath(wedge, _f(0xFFF6C744));
    final topFace = Path()
      ..moveTo(5, 46)
      ..lineTo(58, 20)
      ..lineTo(58, 28)
      ..lineTo(5, 52)
      ..close();
    c.drawPath(topFace, _f(0xFFFBDC79));
    final hole = _f(0xFFE0A722);
    c.drawCircle(const Offset(20, 46), 3.5, hole);
    c.drawCircle(const Offset(36, 40), 4.5, hole);
    c.drawCircle(const Offset(47, 44), 3, hole);
    c.drawCircle(const Offset(30, 48), 2.5, hole);
  }

  @override
  bool shouldRepaint(covariant _IconPainter old) => old.kind != kind;
}