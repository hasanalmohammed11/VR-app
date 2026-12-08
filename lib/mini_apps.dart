import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'window_manager.dart';

Widget buildApp(AppKind kind) {
  switch (kind) {
    case AppKind.clock:
      return const ClockApp();
    case AppKind.notes:
      return const NotesApp();
    case AppKind.calc:
      return const CalcApp();
    case AppKind.browser:
      return const BrowserApp();
    case AppKind.stopwatch:
      return const StopwatchApp();
  }
}

// ───────────────────────── الساعة ─────────────────────────
class ClockApp extends StatefulWidget {
  const ClockApp({super.key});
  @override
  State<ClockApp> createState() => _ClockAppState();
}

class _ClockAppState extends State<ClockApp> {
  late final Timer _t;
  DateTime _now = DateTime.now();
  static const _days = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد'
  ];

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FittedBox(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${_two(_now.hour)}:${_two(_now.minute)}:${_two(_now.second)}',
                style: const TextStyle(
                  fontSize: 48,
                  fontWeight: FontWeight.w300,
                  color: Colors.white,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                '${_days[_now.weekday - 1]}  ${_now.day}/${_now.month}/${_now.year}',
                style: const TextStyle(fontSize: 16, color: Color(0xFF00E5FF)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── الملاحظات ─────────────────────────
class NotesApp extends StatelessWidget {
  const NotesApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const TextField(
      expands: true,
      maxLines: null,
      minLines: null,
      textAlignVertical: TextAlignVertical.top,
      textDirection: TextDirection.rtl,
      style: TextStyle(color: Colors.white, fontSize: 15),
      decoration: InputDecoration(
        border: InputBorder.none,
        hintText: 'اكتب ملاحظتك هنا...',
        hintStyle: TextStyle(color: Colors.white38),
        contentPadding: EdgeInsets.all(12),
      ),
    );
  }
}

// ───────────────────────── الحاسبة ─────────────────────────
class CalcApp extends StatefulWidget {
  const CalcApp({super.key});
  @override
  State<CalcApp> createState() => _CalcAppState();
}

class _CalcAppState extends State<CalcApp> {
  String display = '0';
  double? acc;
  String? op;
  bool fresh = true;

  double _calc(double a, double b, String o) {
    switch (o) {
      case '+':
        return a + b;
      case '-':
        return a - b;
      case '×':
        return a * b;
      case '÷':
        return b == 0 ? double.nan : a / b;
    }
    return b;
  }

  String _fmt(double v) {
    if (v.isNaN || v.isInfinite) return 'خطأ';
    if (v == v.roundToDouble() && v.abs() < 1e12) return v.toInt().toString();
    var s = v.toStringAsFixed(8);
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
    return s;
  }

  void _press(String k) {
    setState(() {
      if ('0123456789.'.contains(k)) {
        if (fresh) {
          display = k == '.' ? '0.' : k;
          fresh = false;
        } else {
          if (k == '.' && display.contains('.')) return;
          display += k;
        }
      } else if (k == 'C') {
        display = '0';
        acc = null;
        op = null;
        fresh = true;
      } else if (k == '⌫') {
        if (!fresh) {
          display =
              display.length > 1 ? display.substring(0, display.length - 1) : '0';
        }
      } else {
        final cur = double.tryParse(display) ?? 0;
        if (op != null && !fresh && acc != null) {
          acc = _calc(acc!, cur, op!);
          display = _fmt(acc!);
        } else {
          acc = cur;
        }
        op = k == '=' ? null : k;
        fresh = true;
      }
    });
  }

  Widget _btn(String k, {int flex = 1}) {
    final isOp = '÷×-+='.contains(k);
    return Expanded(
      flex: flex,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _press(k),
        child: Container(
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: isOp
                ? const Color(0xFFFF8A65).withValues(alpha: .85)
                : Colors.white.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(k,
              style: const TextStyle(fontSize: 20, color: Colors.white)),
        ),
      ),
    );
  }

  Widget _row(List<Widget> c) => Expanded(child: Row(children: c));

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Column(
        children: [
          Expanded(
            flex: 2,
            child: Container(
              alignment: Alignment.bottomRight,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: FittedBox(
                child: Text(display,
                    style: const TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.w300,
                        color: Colors.white)),
              ),
            ),
          ),
          _row([_btn('C'), _btn('⌫'), _btn('÷'), _btn('×')]),
          _row([_btn('7'), _btn('8'), _btn('9'), _btn('-')]),
          _row([_btn('4'), _btn('5'), _btn('6'), _btn('+')]),
          _row([_btn('1'), _btn('2'), _btn('3'), _btn('=')]),
          _row([_btn('0', flex: 3), _btn('.')]),
        ],
      ),
    );
  }
}

// ───────────────────────── المتصفح ─────────────────────────
class BrowserApp extends StatefulWidget {
  const BrowserApp({super.key});
  @override
  State<BrowserApp> createState() => _BrowserAppState();
}

class _BrowserAppState extends State<BrowserApp> {
  late final WebViewController _wc;
  final _url = TextEditingController();

  @override
  void initState() {
    super.initState();
    _wc = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..loadRequest(Uri.parse('https://www.google.com'));
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _go() {
    final t = _url.text.trim();
    if (t.isEmpty) return;
    final Uri u;
    if (t.contains(' ') || !t.contains('.')) {
      u = Uri.parse(
          'https://www.google.com/search?q=${Uri.encodeQueryComponent(t)}');
    } else {
      u = Uri.parse(t.startsWith('http') ? t : 'https://$t');
    }
    _wc.loadRequest(u);
    FocusScope.of(context).unfocus();
  }

  Widget _icon(IconData i, VoidCallback onTap) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 42,
          child: Icon(i, size: 20, color: Colors.white70),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 42,
          child: Row(
            children: [
              _icon(Icons.arrow_back, () => _wc.goBack()),
              Expanded(
                child: TextField(
                  controller: _url,
                  onSubmitted: (_) => _go(),
                  keyboardType: TextInputType.url,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'ابحث أو اكتب عنواناً',
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: .1),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              _icon(Icons.arrow_forward, _go),
            ],
          ),
        ),
        Expanded(child: WebViewWidget(controller: _wc)),
      ],
    );
  }
}

// ───────────────────────── المؤقت ─────────────────────────
class StopwatchApp extends StatefulWidget {
  const StopwatchApp({super.key});
  @override
  State<StopwatchApp> createState() => _StopwatchAppState();
}

class _StopwatchAppState extends State<StopwatchApp> {
  final _sw = Stopwatch();
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _toggle() {
    if (_sw.isRunning) {
      _sw.stop();
      _t?.cancel();
    } else {
      _sw.start();
      _t = Timer.periodic(const Duration(milliseconds: 50), (_) {
        if (mounted) setState(() {});
      });
    }
    setState(() {});
  }

  void _reset() {
    _sw.reset();
    setState(() {});
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  Widget _btn(String label, Color c, VoidCallback onTap) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: c.withValues(alpha: .85),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(label,
              style: const TextStyle(color: Colors.white, fontSize: 15)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final ms = _sw.elapsedMilliseconds;
    final text =
        '${_two(ms ~/ 60000)}:${_two((ms ~/ 1000) % 60)}.${_two((ms % 1000) ~/ 10)}';
    return Center(
      child: FittedBox(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                style: const TextStyle(
                  fontSize: 44,
                  fontWeight: FontWeight.w300,
                  color: Colors.white,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _btn(_sw.isRunning ? 'إيقاف' : 'ابدأ',
                      _sw.isRunning ? Colors.redAccent : Colors.green, _toggle),
                  const SizedBox(width: 12),
                  _btn('تصفير', Colors.blueGrey, _reset),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
