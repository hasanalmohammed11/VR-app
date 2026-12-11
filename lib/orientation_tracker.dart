import 'dart:async';
import 'dart:math';

import 'package:sensors_plus/sensors_plus.dart';

class Vec3 {
  const Vec3(this.x, this.y, this.z);
  final double x, y, z;

  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 operator *(double k) => Vec3(x * k, y * k, z * k);
  double get length => sqrt(x * x + y * y + z * z);
  Vec3 cross(Vec3 o) =>
      Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;
  Vec3 normalized() {
    final l = length;
    return l < 1e-9 ? this : this * (1 / l);
  }
}

/// يتتبع دوران الهاتف (3 درجات حرية) بدمج الجيروسكوب مع مقياس التسارع.
/// q يحوّل من إحداثيات الجهاز إلى إحداثيات العالم (المحور z = للأعلى).
/// محاور الجهاز: x يمين الشاشة، y أعلى الشاشة، z خارج الشاشة نحو المستخدم.
class OrientationTracker {
  double _w = 1, _x = 0, _y = 0, _z = 0;
  Vec3? _acc;
  DateTime? _last;
  StreamSubscription<dynamic>? _gSub;
  StreamSubscription<dynamic>? _aSub;
  bool initialized = false;
  void Function()? onUpdate;

  static const double _kp = 1.2; // قوة تصحيح الجاذبية

  void start() {
    stop();
    initialized = false;
    _last = null;
    _aSub = accelerometerEventStream(
      samplingPeriod: SensorInterval.gameInterval,
    ).listen((e) {
      _acc = Vec3(e.x, e.y, e.z);
      if (!initialized) _init();
    });
    _gSub = gyroscopeEventStream(
      samplingPeriod: SensorInterval.gameInterval,
    ).listen(_onGyro);
  }

  void stop() {
    _aSub?.cancel();
    _gSub?.cancel();
    _aSub = null;
    _gSub = null;
  }

  /// إعادة ضبط الاتجاه (يصفّر الانجراف) ثم يجب إعادة تثبيت النوافذ.
  void reset() {
    initialized = false;
    _init();
  }

  void dispose() => stop();

  void _set(double w, double x, double y, double z) {
    final n = sqrt(w * w + x * x + y * y + z * z);
    if (n < 1e-9) return;
    _w = w / n;
    _x = x / n;
    _y = y / n;
    _z = z / n;
  }

  void _init() {
    final a = _acc;
    if (a == null || a.length < 1) return;
    final u = a.normalized();
    const t = Vec3(0, 0, 1);
    final c = u.cross(t);
    var qw = 1 + u.dot(t);
    var qv = c;
    if (qw < 1e-6) {
      qv = const Vec3(1, 0, 0);
      qw = 0;
    }
    _set(qw, qv.x, qv.y, qv.z);
    initialized = true;
  }

  void _onGyro(dynamic e) {
    final now = DateTime.now();
    final dt = _last == null
        ? 0.02
        : (now.difference(_last!).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _last = now;
    if (!initialized) return;

    var wx = e.x as double;
    var wy = e.y as double;
    var wz = e.z as double;

    final a = _acc;
    if (a != null) {
      final n = a.length;
      if (n > 7.8 && n < 11.8) {
        final au = a * (1 / n);
        final v = worldToDevice(const Vec3(0, 0, 1));
        final err = au.cross(v);
        wx += _kp * err.x;
        wy += _kp * err.y;
        wz += _kp * err.z;
      }
    }

    final hw = 0.5 * dt;
    final nw = _w - hw * (_x * wx + _y * wy + _z * wz);
    final nx = _x + hw * (_w * wx + _y * wz - _z * wy);
    final ny = _y + hw * (_w * wy - _x * wz + _z * wx);
    final nz = _z + hw * (_w * wz + _x * wy - _y * wx);
    _set(nw, nx, ny, nz);
    onUpdate?.call();
  }

  Vec3 _rot(Vec3 v, double qw, double qx, double qy, double qz) {
    final q = Vec3(qx, qy, qz);
    final t = q.cross(v) * 2;
    return v + t * qw + q.cross(t);
  }

  Vec3 deviceToWorld(Vec3 v) => _rot(v, _w, _x, _y, _z);
  Vec3 worldToDevice(Vec3 v) => _rot(v, _w, -_x, -_y, -_z);
}
