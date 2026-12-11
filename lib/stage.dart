import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:hand_landmarker/hand_landmarker.dart';

import 'calib.dart';
import 'gesture_controller.dart';
import 'hand_camera.dart';
import 'orientation_tracker.dart';
import 'window_frame.dart';
import 'window_manager.dart';

class Stage extends StatefulWidget {
  const Stage({super.key});
  @override
  State<Stage> createState() => _StageState();
}

class _StageState extends State<Stage> with WidgetsBindingObserver {
  final cam = HandCamera();
  final calib = Calib();
  final tracker = OrientationTracker();
  late final WindowManager wm;
  late final GestureController gc;
  StreamSubscription<List<Hand>>? _sub;

  bool dockVisible = true;
  bool showSkeleton = true;
  bool showHint = true;
  bool _panelOpen = false;
  bool _needReanchor = false;
  Size _screen = Size.zero;
  double _top = 0;

  static const double _panelH = 360;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    wm = WindowManager(tracker);
    gc = GestureController(
      wm: wm,
      toggleDock: () => setState(() => dockVisible = !dockVisible),
      isUiAt: _isUiAt,
    );
    gc.mapPoint = _map;
    cam.addListener(() {
      if (mounted) setState(() {});
    });

    tracker.onUpdate = _onSensor;
    tracker.start();

    _startCam();
    Timer(const Duration(seconds: 9), () {
      if (mounted) setState(() => showHint = false);
    });

    calib.load().whenComplete(() {
      wm.fov = calib.fov;
      wm.anchored = calib.anchored;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        wm.open(AppKind.clock);
        wm.open(AppKind.calc);
        setState(() {});
      });
    });
  }

  void _onSensor() {
    if (_needReanchor) {
      if (!tracker.initialized) return;
      wm.reanchorAll();
      _needReanchor = false;
      return;
    }
    wm.refresh();
  }

  Future<void> _startCam() async {
    await cam.start();
    _sub ??= cam.stream?.listen(_onHands);
  }

  void _onHands(List<Hand> hands) {
    if (!cam.ready || _screen.isEmpty) return;
    final ps = cam.controller?.value.previewSize;
    if (ps == null) return;
    gc.update(hands);
  }

  /// يحوّل إحداثيات الحزمة (بحسب اتجاه حساس الكاميرا الخام) إلى الشاشة.
  /// نفس معادلة مثال الحزمة الرسمي: تدوير بزاوية الحساس، وقلب للأمامية.
  Offset _map(double nx, double ny) {
    final ctrl = cam.controller!;
    final ps = ctrl.value.previewSize!;
    final w = math.max(ps.width, ps.height); // الضلع الطويل للحساس
    final h = math.min(ps.width, ps.height); // الضلع القصير
    final desc = ctrl.description;
    final x = (nx - 0.5) * w;
    var y = (ny - 0.5) * h;
    if (desc.lensDirection == CameraLensDirection.front) y = -y;
    final a = desc.sensorOrientation * math.pi / 180;
    final rx = x * math.cos(a) - y * math.sin(a);
    final ry = x * math.sin(a) + y * math.cos(a);
    var u = 0.5 + rx / h; // 0..1 على عرض المعاينة العمودية
    var v = 0.5 + ry / w; // 0..1 على ارتفاعها
    if (calib.flipX) u = 1 - u;
    if (calib.flipY) v = 1 - v;

    // المعاينة تملأ الشاشة (cover)
    final sw = _screen.width;
    final sh = _screen.height;
    final scale = math.max(sw / h, sh / w);
    final dw = h * scale;
    final dh = w * scale;
    var sx = (sw - dw) / 2 + u * dw;
    var sy = (sh - dh) / 2 + v * dh;
    sx = sw / 2 + (sx - sw / 2) * calib.scaleX + calib.offX;
    sy = sh / 2 + (sy - sh / 2) * calib.scaleY + calib.offY;
    return Offset(sx, sy);
  }

  bool _isUiAt(Offset p) {
    if (p.dy < _top + 52) return true;
    if (_panelOpen && p.dy > _screen.height - _panelH) return true;
    if (dockVisible && !_panelOpen && p.dy > _screen.height - 110) return true;
    return false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      cam.stop();
      tracker.stop();
    } else if (state == AppLifecycleState.resumed) {
      _needReanchor = true;
      tracker.start();
      _startCam();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    tracker.dispose();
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
          width: ps.shortestSide,
          height: ps.longestSide,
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
          wm.camSign = cam.isFront ? 1 : -1;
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
                          left: w.visible ? w.topLeft.dx : -10000,
                          top: w.visible ? w.topLeft.dy : -10000,
                          width: w.size.width,
                          height: w.size.height,
                          child: WindowFrame(win: w, wm: wm),
                        ),
                    ],
                  ),
                ),
              ),
              // هيكل اليد والمؤشر
              Positioned.fill(
                child: IgnorePointer(
                  child: ValueListenableBuilder<List<HandPose>>(
                    valueListenable: gc.poses,
                    builder: (_, list, __) => CustomPaint(
                      painter: HandPainter(
                          list, showSkeleton, calib.handOnTop, calib.maskScale),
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
                  offset: (dockVisible && !_panelOpen)
                      ? Offset.zero
                      : const Offset(0, 2),
                  child: Center(child: _dock()),
                ),
              ),
              if (_panelOpen) _panel(),
              // الأزرار العلوية
              Positioned(
                top: _top,
                left: 12,
                right: 12,
                child: Row(
                  children: [
                    _RoundBtn(Icons.cameraswitch, cam.switchCamera),
                    _RoundBtn(
                      Icons.back_hand,
                      () => setState(() => showSkeleton = !showSkeleton),
                      active: showSkeleton,
                    ),
                    _PillBtn(
                      Icons.tune,
                      'معايرة',
                      () => setState(() => _panelOpen = !_panelOpen),
                      highlight: _panelOpen,
                    ),
                    const Spacer(),
                    _RoundBtn(
                      calib.anchored ? Icons.push_pin : Icons.push_pin_outlined,
                      () => setState(() {
                        calib.anchored = !calib.anchored;
                        wm.setAnchored(calib.anchored);
                        calib.save();
                      }),
                      active: calib.anchored,
                    ),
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
                        'كف مفتوحة ثانية = إظهار/إخفاء القائمة\n'
                        'زر «معايرة» = ضبط مطابقة اليد وتثبيت النوافذ',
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

  // ───────────── لوحة المعايرة ─────────────
  Widget _switchRow(String label, bool v, ValueChanged<bool> on) {
    return SwitchListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      title: Text(label,
          style: const TextStyle(color: Colors.white, fontSize: 13)),
      value: v,
      onChanged: (x) {
        setState(() => on(x));
        calib.save();
      },
    );
  }

  Widget _sliderRow(String label, double v, double min, double max,
      ValueChanged<double> on) {
    return Row(
      children: [
        SizedBox(
          width: 104,
          child: Text(label,
              style: const TextStyle(color: Colors.white, fontSize: 12)),
        ),
        Expanded(
          child: Slider(
            value: v.clamp(min, max).toDouble(),
            min: min,
            max: max,
            onChanged: (x) => setState(() => on(x)),
            onChangeEnd: (_) => calib.save(),
          ),
        ),
        SizedBox(
          width: 42,
          child: Text(v.toStringAsFixed(2),
              style: const TextStyle(color: Colors.white70, fontSize: 11)),
        ),
      ],
    );
  }

  Widget _panel() {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        height: _panelH,
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: .85),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          border: Border.all(color: Colors.white24),
        ),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('المعايرة والتثبيت',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold)),
                ),
                TextButton(
                  onPressed: calib.resetCalibration,
                  child: const Text('تصفير'),
                ),
                IconButton(
                  onPressed: () => setState(() => _panelOpen = false),
                  icon: const Icon(Icons.keyboard_arrow_down,
                      color: Colors.white),
                ),
              ],
            ),
            const Text(
              'حرّك يدك أمام الكاميرا وعدّل حتى ينطبق الهيكل على يدك',
              style: TextStyle(color: Colors.white54, fontSize: 11),
            ),
            _switchRow('عكس أفقي', calib.flipX, (v) => calib.flipX = v),
            _switchRow('عكس عمودي', calib.flipY, (v) => calib.flipY = v),
            _sliderRow('إزاحة أفقية', calib.offX, -250, 250,
                (v) => calib.offX = v),
            _sliderRow('إزاحة عمودية', calib.offY, -250, 250,
                (v) => calib.offY = v),
            _sliderRow(
                'تكبير أفقي', calib.scaleX, 0.6, 1.6, (v) => calib.scaleX = v),
            _sliderRow('تكبير عمودي', calib.scaleY, 0.6, 1.6,
                (v) => calib.scaleY = v),
            const Divider(color: Colors.white24),
            _switchRow('يد زجاجية فوق النوافذ', calib.handOnTop,
                (v) => calib.handOnTop = v),
            _sliderRow('حجم اليد الزجاجية', calib.maskScale, 0.5, 2.5,
                (v) => calib.maskScale = v),
            const Divider(color: Colors.white24),
            _switchRow('تثبيت النوافذ بالغرفة', calib.anchored, (v) {
              calib.anchored = v;
              wm.setAnchored(v);
            }),
            _sliderRow('مجال الرؤية', calib.fov, 40, 100, (v) {
              calib.fov = v;
              wm.fov = v;
              wm.refresh();
            }),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () {
                  tracker.reset();
                  wm.recenter();
                },
                icon: const Icon(Icons.my_location, size: 18),
                label: const Text('ثبّت النوافذ هنا (تصفير الانجراف)'),
              ),
            ),
          ],
        ),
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

class _PillBtn extends StatelessWidget {
  const _PillBtn(this.icon, this.label, this.onTap, {this.highlight = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 42,
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(21),
          color: highlight
              ? Colors.cyanAccent.withValues(alpha: .3)
              : Colors.black.withValues(alpha: .45),
          border:
              Border.all(color: highlight ? Colors.cyanAccent : Colors.white54),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: Colors.white),
            const SizedBox(width: 4),
            Text(label,
                style: const TextStyle(color: Colors.white, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

/// يرسم هيكل اليد والمؤشر، ويد زجاجية شفافة فوق النوافذ (لا تخفي شيئاً منها).
class HandPainter extends CustomPainter {
  HandPainter(this.poses, this.skeleton, this.glass, this.thickness);
  final List<HandPose> poses;
  final bool skeleton;
  final bool glass;
  final double thickness;

  static const _bones = [
    [0, 1], [1, 2], [2, 3], [3, 4],
    [0, 5], [5, 6], [6, 7], [7, 8],
    [5, 9], [9, 10], [10, 11], [11, 12],
    [9, 13], [13, 14], [14, 15], [15, 16],
    [13, 17], [17, 18], [18, 19], [19, 20],
    [0, 17],
  ];
  static const _fingers = [
    [1, 2, 3, 4],
    [5, 6, 7, 8],
    [9, 10, 11, 12],
    [13, 14, 15, 16],
    [17, 18, 19, 20],
  ];
  static const _palm = [0, 1, 2, 5, 9, 13, 17];

  void _shape(Canvas c, List<Offset> pts, double w, Paint base) {
    base
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = w;
    for (final f in _fingers) {
      final path = Path()..moveTo(pts[f.first].dx, pts[f.first].dy);
      for (final i in f.skip(1)) {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
      c.drawPath(path, base);
    }
    final palm = Path()..moveTo(pts[_palm.first].dx, pts[_palm.first].dy);
    for (final i in _palm.skip(1)) {
      palm.lineTo(pts[i].dx, pts[i].dy);
    }
    palm.close();
    base.style = PaintingStyle.fill;
    c.drawPath(palm, base);
    base
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.9;
    c.drawPath(palm, base);
  }

  void _glassHand(Canvas canvas, List<Offset> pts) {
    final hs = (pts[0] - pts[9]).distance;
    final w = math.max(10.0, hs * 0.22 * thickness);
    var bounds = Rect.fromPoints(pts.first, pts.first);
    for (final p in pts) {
      bounds = bounds.expandToInclude(Rect.fromCircle(center: p, radius: 1));
    }
    bounds = bounds.inflate(w * 2 + 40);

    // ظل ناعم يعطي إحساس أن اليد فوق النافذة
    canvas.save();
    canvas.translate(6, 14);
    canvas.saveLayer(
        bounds, Paint()..color = Colors.white.withValues(alpha: .35));
    _shape(
      canvas,
      pts,
      w,
      Paint()
        ..color = Colors.black
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.restore();
    canvas.restore();

    // جسم اليد الزجاجي (شفاف: محتوى النافذة يبقى ظاهراً)
    canvas.saveLayer(
        bounds, Paint()..color = Colors.white.withValues(alpha: .30));
    _shape(canvas, pts, w, Paint()..color = const Color(0xFFBFEFFF));
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = Colors.white.withValues(alpha: .55)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final dot = Paint()..color = Colors.cyanAccent.withValues(alpha: .85);
    for (final p in poses) {
      if (p.points.length < 21) continue;
      if (glass) _glassHand(canvas, p.points);
      if (skeleton) {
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
