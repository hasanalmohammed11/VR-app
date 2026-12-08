import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:hand_landmarker/hand_landmarker.dart';

import 'gesture_controller.dart';
import 'hand_camera.dart';
import 'window_frame.dart';
import 'window_manager.dart';

class Stage extends StatefulWidget {
  const Stage({super.key});
  @override
  State<Stage> createState() => _StageState();
}

class _StageState extends State<Stage> with WidgetsBindingObserver {
  final cam = HandCamera();
  final wm = WindowManager();
  late final GestureController gc;
  StreamSubscription<List<Hand>>? _sub;

  bool dockVisible = true;
  bool showSkeleton = true;
  bool flip = false;
  bool showHint = true;
  Size _screen = Size.zero;
  double _top = 0;

  bool get _mirror => cam.isFront != flip;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    gc = GestureController(
      wm: wm,
      toggleDock: () => setState(() => dockVisible = !dockVisible),
      isUiAt: _isUiAt,
    );
    gc.mapPoint = _map;
    cam.addListener(() {
      if (mounted) setState(() {});
    });
    _startCam();
    Timer(const Duration(seconds: 9), () {
      if (mounted) setState(() => showHint = false);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      wm.open(AppKind.clock);
      wm.open(AppKind.calc);
    });
  }

  Future<void> _startCam() async {
    await cam.start();
    _sub ??= cam.stream?.listen(_onHands);
  }

  void _onHands(List<Hand> hands) {
    if (!cam.ready || _screen.isEmpty) return;
    final ps = cam.controller?.value.previewSize;
    if (ps == null) return;
    gc.aspect = ps.height / ps.width;
    gc.update(hands);
  }

  /// يحوّل إحداثيات الصورة (0..1) إلى إحداثيات الشاشة (تغطية كاملة cover).
  Offset _map(double nx, double ny) {
    final ps = cam.controller!.value.previewSize!;
    final pw = ps.height; // عمودي
    final ph = ps.width;
    final sw = _screen.width;
    final sh = _screen.height;
    final scale = math.max(sw / pw, sh / ph);
    final dw = pw * scale;
    final dh = ph * scale;
    final ox = (sw - dw) / 2;
    final oy = (sh - dh) / 2;
    final x = _mirror ? 1 - nx : nx;
    return Offset(ox + x * dw, oy + ny * dh);
  }

  bool _isUiAt(Offset p) =>
      p.dy < _top + 52 || (dockVisible && p.dy > _screen.height - 110);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      cam.stop();
    } else if (state == AppLifecycleState.resumed) {
      _startCam();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    gc.dispose();
    cam.dispose();
    wm.dispose();
    super.dispose();
  }

  Widget _cameraLayer() {
    final c = cam.controller;
    if (!cam.ready || c == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            cam.error ?? 'جاري تشغيل الكاميرا...',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 16),
          ),
        ),
      );
    }
    final ps = c.value.previewSize!;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: ps.height,
          height: ps.width,
          child: CameraPreview(c),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (context, c) {
          _screen = Size(c.maxWidth, c.maxHeight);
          _top = mq.padding.top + 8;
          wm.screen = _screen;
          wm.topInset = _top + 52;
          return Stack(
            children: [
              Positioned.fill(child: _cameraLayer()),
              // النوافذ
              Positioned.fill(
                child: ListenableBuilder(
                  listenable: wm,
                  builder: (_, __) => Stack(
                    children: [
                      for (final w in wm.windows)
                        Positioned(
                          key: ValueKey(w.id),
                          left: w.pos.dx,
                          top: w.pos.dy,
                          width: w.size.width,
                          height: w.size.height,
                          child: WindowFrame(win: w, wm: wm),
                        ),
                    ],
                  ),
                ),
              ),
              // اليد والمؤشر
              Positioned.fill(
                child: IgnorePointer(
                  child: ValueListenableBuilder<List<HandPose>>(
                    valueListenable: gc.poses,
                    builder: (_, list, __) => CustomPaint(
                      painter: HandPainter(list, showSkeleton),
                    ),
                  ),
                ),
              ),
              // القائمة السفلية (التطبيقات)
              Positioned(
                left: 0,
                right: 0,
                bottom: 20,
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 250),
                  offset: dockVisible ? Offset.zero : const Offset(0, 2),
                  child: Center(child: _dock()),
                ),
              ),
              // الأزرار العلوية
              Positioned(
                top: _top,
                left: 12,
                right: 12,
                child: Row(
                  children: [
                    _RoundBtn(Icons.cameraswitch, cam.switchCamera),
                    _RoundBtn(Icons.flip, () => setState(() => flip = !flip)),
                    _RoundBtn(
                      Icons.back_hand,
                      () => setState(() => showSkeleton = !showSkeleton),
                      active: showSkeleton,
                    ),
                    const Spacer(),
                    _RoundBtn(Icons.layers_clear, wm.closeAll),
                    _RoundBtn(
                      Icons.apps,
                      () => setState(() => dockVisible = !dockVisible),
                      active: dockVisible,
                    ),
                  ],
                ),
              ),
              // تلميح
              Positioned(
                top: _top + 48,
                left: 16,
                right: 16,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 400),
                    opacity: showHint ? 1 : 0,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'قرصة = نقر / سحب النافذة من عنوانها\n'
                        'قرصة بيدين على نافذة = تكبير وتصغير\n'
                        'كف مفتوحة ثانية = إظهار/إخفاء القائمة',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _dock() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final a in kApps)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => wm.open(a.kind),
              child: Container(
                width: 52,
                height: 52,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: a.color.withValues(alpha: .22),
                  border: Border.all(color: a.color.withValues(alpha: .7)),
                ),
                child: Icon(a.icon, color: a.color, size: 26),
              ),
            ),
        ],
      ),
    );
  }
}

class _RoundBtn extends StatelessWidget {
  const _RoundBtn(this.icon, this.onTap, {this.active = true});
  final IconData icon;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        margin: const EdgeInsets.only(right: 8),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black.withValues(alpha: .45),
          border: Border.all(color: Colors.white24),
        ),
        child: Icon(icon,
            size: 20, color: active ? Colors.white : Colors.white38),
      ),
    );
  }
}

class HandPainter extends CustomPainter {
  HandPainter(this.poses, this.skeleton);
  final List<HandPose> poses;
  final bool skeleton;

  static const _bones = [
    [0, 1], [1, 2], [2, 3], [3, 4],
    [0, 5], [5, 6], [6, 7], [7, 8],
    [5, 9], [9, 10], [10, 11], [11, 12],
    [9, 13], [13, 14], [14, 15], [15, 16],
    [13, 17], [17, 18], [18, 19], [19, 20],
    [0, 17],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = Colors.white.withValues(alpha: .45)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final dot = Paint()..color = Colors.cyanAccent.withValues(alpha: .8);
    for (final p in poses) {
      if (skeleton && p.points.length >= 21) {
        for (final b in _bones) {
          canvas.drawLine(p.points[b[0]], p.points[b[1]], line);
        }
        for (final q in p.points) {
          canvas.drawCircle(q, 3, dot);
        }
      }
      final ring = Paint()
        ..color = p.pinching
            ? Colors.orangeAccent.withValues(alpha: .85)
            : Colors.cyanAccent
        ..style = p.pinching ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeWidth = 3;
      canvas.drawCircle(p.cursor, p.pinching ? 14 : 20, ring);
    }
  }

  @override
  bool shouldRepaint(covariant HandPainter oldDelegate) => true;
}
