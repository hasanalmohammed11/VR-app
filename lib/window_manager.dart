import 'dart:math';

import 'package:flutter/material.dart';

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
  AppWindow(this.id, this.kind, this.pos, this.size);
  final int id;
  final AppKind kind;
  Offset pos;
  Size size;
  Rect get rect => pos & size;
}

class WindowManager extends ChangeNotifier {
  final List<AppWindow> windows = []; // الأخيرة = الأعلى
  Size screen = const Size(400, 800);
  double topInset = 60;
  int _next = 1;
  int _opened = 0;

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
    final x = (24.0 + step * 26)
        .clamp(0.0, max(0.0, screen.width - size.width))
        .toDouble();
    final y = (topInset + 30 + step * 44)
        .clamp(0.0, max(0.0, screen.height - size.height - 100))
        .toDouble();
    windows.add(AppWindow(_next++, kind, Offset(x, y), size));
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
    final nx = (w.pos.dx + d.dx)
        .clamp(-w.size.width + 90, screen.width - 90)
        .toDouble();
    final ny =
        (w.pos.dy + d.dy).clamp(0.0, screen.height - kTitleH - 10).toDouble();
    w.pos = Offset(nx, ny);
    notifyListeners();
  }

  void resize(int id, Offset d) {
    final w = byId(id);
    if (w == null) return;
    setSize(id, Size(w.size.width + d.dx, w.size.height + d.dy));
  }

  void setSize(int id, Size s) {
    final w = byId(id);
    if (w == null) return;
    w.size = Size(
      s.width.clamp(kMinW, screen.width * 1.2).toDouble(),
      s.height.clamp(kMinH, screen.height * 0.9).toDouble(),
    );
    notifyListeners();
  }

  /// أي نافذة (وأي جزء منها) تحت النقطة، من الأعلى للأسفل.
  (AppWindow, WinPart)? hit(Offset p) {
    for (final w in windows.reversed) {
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
