import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:hand_landmarker/hand_landmarker.dart';

import 'window_manager.dart';

class HandPose {
  HandPose(this.points, this.cursor, this.pinching);
  final List<Offset> points; // 21 نقطة بإحداثيات الشاشة
  final Offset cursor;
  final bool pinching;
}

enum _Mode { none, drag, resize, tap, scale }

class _Obs {
  _Obs(this.points, this.cursor, this.ratio, this.open);
  final List<Offset> points;
  final Offset cursor;
  final double ratio; // المسافة بين الإبهام والسبابة / حجم الكف
  final bool open;
}

class _Slot {
  bool active = false;
  int missing = 0;
  Offset raw = Offset.zero;
  Offset cursor = Offset.zero;
  Offset lastPos = Offset.zero;
  Offset startPos = Offset.zero;
  DateTime startTime = DateTime.now();
  double moved = 0;
  bool pinching = false;
  int? grabId;
  _Mode mode = _Mode.none;
}

/// يحوّل نقاط اليد إلى أفعال على النوافذ:
/// - قرصة على شريط العنوان = سحب النافذة
/// - قرصة على زاوية النافذة = تغيير الحجم
/// - قرصة سريعة (نقرة) = لمسة حقيقية على أي زر داخل التطبيقات
/// - قرصة بيدين على نافذة = تكبير/تصغير
/// - كف مفتوحة ثانية وربع = إظهار/إخفاء القائمة
class GestureController {
  GestureController({
    required this.wm,
    required this.toggleDock,
    required this.isUiAt,
  });

  final WindowManager wm;
  final VoidCallback toggleDock;
  final bool Function(Offset) isUiAt;

  Offset Function(double nx, double ny) mapPoint = (x, y) => Offset(x, y);
  double aspect = 0.75; // عرض/ارتفاع صورة الكاميرا (عمودي)

  final poses = ValueNotifier<List<HandPose>>(const []);
  final _slots = [_Slot(), _Slot()];
  int _pointerId = 900000;
  DateTime? _palmSince;
  DateTime _cooldown = DateTime.fromMillisecondsSinceEpoch(0);
  double _scaleStartDist = 1;
  Size _scaleStartSize = Size.zero;

  double _d(Landmark a, Landmark b) {
    final dx = (a.x - b.x) * aspect;
    final dy = a.y - b.y;
    return sqrt(dx * dx + dy * dy);
  }

  void update(List<Hand> hands) {
    final infos = <_Obs>[];
    for (final h in hands.take(2)) {
      final l = h.landmarks;
      if (l.length < 21) continue;
      final size = max(_d(l[0], l[9]), 0.001);
      final ratio = _d(l[4], l[8]) / size;
      final c = mapPoint((l[4].x + l[8].x) / 2, (l[4].y + l[8].y) / 2);
      final pts = [for (final p in l) mapPoint(p.x, p.y)];
      var open = ratio > 0.55;
      for (final f in const [
        [8, 6],
        [12, 10],
        [16, 14],
        [20, 18]
      ]) {
        if (_d(l[0], l[f[0]]) < _d(l[0], l[f[1]]) * 1.15) open = false;
      }
      infos.add(_Obs(pts, c, ratio, open));
    }

    // ربط كل يد مكتشفة بأقرب "خانة" نشطة، وإلا بخانة فارغة
    final slotObs = <int, int>{};
    final used = <int>{};
    for (var s = 0; s < 2; s++) {
      if (!_slots[s].active) continue;
      var best = double.infinity;
      var bi = -1;
      for (var i = 0; i < infos.length; i++) {
        if (used.contains(i)) continue;
        final dd = (infos[i].cursor - _slots[s].raw).distance;
        if (dd < best) {
          best = dd;
          bi = i;
        }
      }
      if (bi >= 0) {
        slotObs[s] = bi;
        used.add(bi);
      }
    }
    for (var i = 0; i < infos.length; i++) {
      if (used.contains(i)) continue;
      for (var s = 0; s < 2; s++) {
        if (!_slots[s].active && !slotObs.containsKey(s)) {
          slotObs[s] = i;
          used.add(i);
          break;
        }
      }
    }

    final out = <HandPose>[];
    var anyPalm = false;
    for (var s = 0; s < 2; s++) {
      final slot = _slots[s];
      final oi = slotObs[s];
      if (oi == null) {
        if (slot.active && ++slot.missing > 6) _release(s);
        continue;
      }
      final o = infos[oi];
      slot.missing = 0;
      if (!slot.active) {
        slot.active = true;
        slot.cursor = o.cursor;
        slot.lastPos = o.cursor;
      }
      slot.raw = o.cursor;
      slot.cursor = Offset.lerp(slot.cursor, o.cursor, 0.5)!;

      if (!slot.pinching && o.ratio < 0.30) {
        slot.pinching = true;
        _pinchStart(s);
      } else if (slot.pinching && o.ratio > 0.42) {
        _pinchEnd(s, true);
      } else if (slot.pinching) {
        _pinchMove(s);
      }
      slot.lastPos = slot.cursor;

      if (!slot.pinching && o.open) anyPalm = true;
      out.add(HandPose(o.points, slot.cursor, slot.pinching));
    }
    poses.value = out;

    final now = DateTime.now();
    if (anyPalm) {
      _palmSince ??= now;
      if (now.difference(_palmSince!).inMilliseconds > 1200 &&
          now.isAfter(_cooldown)) {
        toggleDock();
        _cooldown = now.add(const Duration(seconds: 2));
        _palmSince = null;
      }
    } else {
      _palmSince = null;
    }
  }

  void _release(int s) {
    final slot = _slots[s];
    if (slot.pinching) _pinchEnd(s, false);
    slot.active = false;
    slot.missing = 0;
  }

  void _pinchStart(int s) {
    final slot = _slots[s];
    final p = slot.cursor;
    slot.startPos = p;
    slot.lastPos = p;
    slot.startTime = DateTime.now();
    slot.moved = 0;
    slot.mode = _Mode.tap;
    slot.grabId = null;

    // قرصة باليد الثانية أثناء سحب نافذة = وضع التكبير
    final other = _slots[1 - s];
    if (other.pinching &&
        other.grabId != null &&
        (other.mode == _Mode.drag || other.mode == _Mode.resize)) {
      final w = wm.byId(other.grabId!);
      if (w != null) {
        slot.mode = _Mode.scale;
        slot.grabId = w.id;
        other.mode = _Mode.scale;
        _scaleStartDist = max((other.cursor - p).distance, 40);
        _scaleStartSize = w.size;
        return;
      }
    }

    if (isUiAt(p)) return;
    final hit = wm.hit(p);
    if (hit == null) return;
    final (w, part) = hit;
    wm.bringToFront(w.id);
    if (part == WinPart.title) {
      slot.mode = _Mode.drag;
      slot.grabId = w.id;
    } else if (part == WinPart.resize) {
      slot.mode = _Mode.resize;
      slot.grabId = w.id;
    }
  }

  void _pinchMove(int s) {
    final slot = _slots[s];
    final d = slot.cursor - slot.lastPos;
    slot.moved += d.distance;
    switch (slot.mode) {
      case _Mode.drag:
        wm.move(slot.grabId!, d);
      case _Mode.resize:
        wm.resize(slot.grabId!, d);
      case _Mode.scale:
        {
          final o = _slots[1 - s];
          if (o.mode == _Mode.scale && slot.grabId != null) {
            final k = (o.cursor - slot.cursor).distance / _scaleStartDist;
            wm.setSize(
              slot.grabId!,
              Size(_scaleStartSize.width * k, _scaleStartSize.height * k),
            );
          }
        }
      default:
        break;
    }
  }

  void _pinchEnd(int s, bool allowTap) {
    final slot = _slots[s];
    final quick =
        DateTime.now().difference(slot.startTime).inMilliseconds < 700;
    if (allowTap && slot.mode == _Mode.tap && slot.moved < 45 && quick) {
      _tap(slot.startPos);
    }
    if (slot.mode == _Mode.scale) {
      for (final o in _slots) {
        if (o.mode == _Mode.scale) {
          o.mode = _Mode.none;
          o.grabId = null;
        }
      }
    }
    slot.pinching = false;
    slot.mode = _Mode.none;
    slot.grabId = null;
  }

  /// لمسة حقيقية تُحقن في نظام Flutter، فتعمل مع أي ويدجت.
  void _tap(Offset p) {
    final id = _pointerId++;
    final b = GestureBinding.instance;
    b.handlePointerEvent(PointerDownEvent(
      pointer: id,
      device: id,
      position: p,
      kind: PointerDeviceKind.touch,
    ));
    Future.delayed(const Duration(milliseconds: 50), () {
      b.handlePointerEvent(PointerUpEvent(
        pointer: id,
        device: id,
        position: p,
        kind: PointerDeviceKind.touch,
      ));
    });
  }

  void dispose() => poses.dispose();
}
