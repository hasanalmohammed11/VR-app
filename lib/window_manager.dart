import 'dart:math';

import 'package:flutter/material.dart';

import 'orientation_tracker.dart';

enum AppKind { clock, notes, calc, browser, stopwatch }

class AppInfo {
  const AppInfo(this.kind, this.title, this.icon, this.color, this.size);
  final AppKind kind;
  final String title;
  final IconData icon;
  final Color color;
  final Size size;
}

const kApps = <AppInfo>[
  AppInfo(AppKind.clock, 'الساعة', Icons.access_time_filled, Color(0xFF00E5FF),
      Size(260, 170)),
  AppInfo(AppKind.notes, 'ملاحظات', Icons.sticky_note_2, Color(0xFFFFD54F),
      Size(280, 260)),
  AppInfo(AppKind.calc, 'الحاسبة', Icons.calculate, Color(0xFFFF8A65),
      Size(250, 350)),
  AppInfo(AppKind.browser, 'المتصفح', Icons.public, Color(0xFF69F0AE),
      Size(330, 440)),
  AppInfo(AppKind.stopwatch, 'مؤقت', Icons.timer, Color(0xFFB388FF),
      Size(260, 210)),
];

AppInfo infoOf(AppKind k) => kApps.firstWhere((a) => a.kind == k);

const double kTitleH = 40;
const double kCloseW = 48;
const double kHandle = 44;
const double kMinW = 190;
const double kMinH = 150;

enum WinPart { title, resize, body }

class AppWindow {
  AppWindow(this.id, this.kind, this.center, this.size, this.dir);
  final int id;
  final AppKind kind;
  Offset center; // مركز النافذة على الشاشة الآن
  Size size;
  Vec3 dir; // اتجاهها في العالم (الغرفة)
  bool visible = true; // false = خلف الكاميرا
  Rect get rect => Rect.fromCenter(
      center: center, width: size.width, height: size.height);
  Offset get topLeft => center - Offset(size.width / 2, size.height / 2);
}

class WindowManager extends ChangeNotifier {
  WindowManager(this.tracker);

  final OrientationTracker tracker;
  final List<AppWindow> windows = []; // الأخيرة = الأعلى
  Size screen = const Size(400, 800);
  double topInset = 60;
  double fov = 60; // درجات (الطول)
  double camSign = -1; // الخلفية -1، الأمامية +1
  bool anchored = true;
  int _next = 1;
  int _opened = 0;

  double get _f => (screen.height / 2) / tan(fov * pi / 360);

  /// اتجاه في العالم -> نقطة على الشاشة (أو null إن كان خلف الكاميرا).
  Offset? project(Vec3 dir) {
    final d = tracker.worldToDevice(dir);
    final zc = d.z * camSign;
    if (zc < 0.08) return null;
    return Offset(
      screen.width / 2 + _f * d.x / zc,
      screen.height / 2 - _f * d.y / zc,
    );
  }

  /// نقطة على الشاشة -> اتجاه في العالم.
  Vec3 unproject(Offset s) {
    final xc = (s.dx - screen.width / 2) / _f;
    final yc = -(s.dy - screen.height / 2) / _f;
    final dev = Vec3(xc, yc, camSign).normalized();
    return tracker.deviceToWorld(dev);
  }

  /// يُستدعى مع كل تحديث للحساسات.
  void refresh() {
    if (!anchored) return;
    var changed = false;
    for (final w in windows) {
      final p = project(w.dir);
      if (p == null) {
        if (w.visible) {
          w.visible = false;
          changed = true;
        }
      } else {
        if (!w.visible || (p - w.center).distance > 0.2) changed = true;
        w.visible = true;
        w.center = p;
      }
    }
    if (changed) notifyListeners();
  }

  void reanchorAll() {
    for (final w in windows) {
      w.dir = unproject(w.center);
      w.visible = true;
    }
  }

  /// يثبّت النوافذ في أماكنها الحالية على الشاشة بالاتجاه الحالي.
  void recenter() {
    reanchorAll();
    notifyListeners();
  }

  void setAnchored(bool v) {
    if (v) reanchorAll();
    anchored = v;
    for (final w in windows) {
      w.visible = true;
    }
    notifyListeners();
  }

  AppWindow? byId(int id) {
    for (final w in windows) {
      if (w.id == id) return w;
    }
    return null;
  }

  void open(AppKind kind) {
    final base = infoOf(kind).size;
    final step = _opened % 5;
    _opened++;
    final size = Size(
      min(base.width, screen.width - 16),
      min(base.height, screen.height * 0.6),
    );
    final hw = size.width / 2;
    final hh = size.height / 2;
    final cx = (screen.width / 2 + (step - 2) * 26)
        .clamp(hw, max(hw, screen.width - hw))
        .toDouble();
    final cy = (topInset + 30 + hh + step * 44)
        .clamp(hh, max(hh, screen.height - hh - 100))
        .toDouble();
    final c = Offset(cx, cy);
    windows.add(AppWindow(_next++, kind, c, size, unproject(c)));
    notifyListeners();
  }

  void close(int id) {
    windows.removeWhere((w) => w.id == id);
    notifyListeners();
  }

  void closeAll() {
    windows.clear();
    notifyListeners();
  }

  void bringToFront(int id) {
    final w = byId(id);
    if (w == null || identical(windows.last, w)) return;
    windows.remove(w);
    windows.add(w);
    notifyListeners();
  }

  void move(int id, Offset d) {
    final w = byId(id);
    if (w == null) return;
    final c = w.center + d;
    final hw = w.size.width / 2;
    final hh = w.size.height / 2;
    final nx = c.dx.clamp(-hw + 90, screen.width - 90 + hw).toDouble();
    final ny = c.dy.clamp(hh, screen.height - kTitleH - 10 + hh).toDouble();
    w.center = Offset(nx, ny);
    w.dir = unproject(w.center);
    notifyListeners();
  }

  Size _clampSize(Size s) => Size(
        s.width.clamp(kMinW, screen.width * 1.2).toDouble(),
        s.height.clamp(kMinH, screen.height * 0.9).toDouble(),
      );

  /// تغيير الحجم من الزاوية السفلية اليمنى (الزاوية العليا اليسرى ثابتة).
  void resize(int id, Offset d) {
    final w = byId(id);
    if (w == null) return;
    final old = w.size;
    final ns = _clampSize(Size(old.width + d.dx, old.height + d.dy));
    w.center += Offset((ns.width - old.width) / 2, (ns.height - old.height) / 2);
    w.size = ns;
    w.dir = unproject(w.center);
    notifyListeners();
  }

  /// تغيير الحجم حول المركز (للتكبير بيدين).
  void setSize(int id, Size s) {
    final w = byId(id);
    if (w == null) return;
    w.size = _clampSize(s);
    notifyListeners();
  }

  /// أي نافذة (وأي جزء منها) تحت النقطة، من الأعلى للأسفل.
  (AppWindow, WinPart)? hit(Offset p) {
    for (final w in windows.reversed) {
      if (!w.visible) continue;
      final r = w.rect;
      if (!r.contains(p)) continue;
      if (p.dx > r.right - kHandle && p.dy > r.bottom - kHandle) {
        return (w, WinPart.resize);
      }
      if (p.dy < r.top + kTitleH && p.dx < r.right - kCloseW) {
        return (w, WinPart.title);
      }
      return (w, WinPart.body);
    }
    return null;
  }
}
