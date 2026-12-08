import 'package:flutter/material.dart';

import 'mini_apps.dart';
import 'window_manager.dart';

class WindowFrame extends StatelessWidget {
  const WindowFrame({super.key, required this.win, required this.wm});

  final AppWindow win;
  final WindowManager wm;

  @override
  Widget build(BuildContext context) {
    final info = infoOf(win.kind);
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xDD0B141E),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: info.color.withValues(alpha: .55), width: 1.2),
        boxShadow: [
          BoxShadow(color: info.color.withValues(alpha: .25), blurRadius: 18),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Stack(
          children: [
            Column(
              children: [
                // شريط العنوان: سحب النافذة
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanDown: (_) => wm.bringToFront(win.id),
                  onPanUpdate: (d) => wm.move(win.id, d.delta),
                  child: SizedBox(
                    height: kTitleH,
                    child: Row(
                      children: [
                        const SizedBox(width: 12),
                        Icon(info.icon, size: 18, color: info.color),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            info.title,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 14),
                          ),
                        ),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => wm.close(win.id),
                          child: const SizedBox(
                            width: kCloseW,
                            height: kTitleH,
                            child: Icon(Icons.close,
                                size: 20, color: Colors.white70),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // المحتوى
                Expanded(
                  child: Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: (_) => wm.bringToFront(win.id),
                    child: buildApp(win.kind),
                  ),
                ),
              ],
            ),
            // مقبض تغيير الحجم
            Positioned(
              right: 0,
              bottom: 0,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (d) => wm.resize(win.id, d.delta),
                child: const SizedBox(
                  width: kHandle,
                  height: kHandle,
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: Padding(
                      padding: EdgeInsets.all(6),
                      child: Icon(Icons.open_in_full,
                          size: 16, color: Colors.white54),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
