import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// إعدادات المعايرة (تُحفظ على الهاتف).
class Calib extends ChangeNotifier {
  bool flipX = false; // فوق العكس التلقائي للكاميرا الأمامية
  bool flipY = false;
  double offX = 0;
  double offY = 0;
  double scaleX = 1;
  double scaleY = 1;
  double fov = 60; // مجال الرؤية لتثبيت النوافذ في الغرفة
  bool anchored = true; // تثبيت النوافذ بالغرفة
  bool handOnTop = true; // اليد الحقيقية فوق النوافذ
  double maskScale = 1; // سماكة قناع اليد

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      flipX = p.getBool('flipX') ?? flipX;
      flipY = p.getBool('flipY') ?? flipY;
      offX = p.getDouble('offX') ?? offX;
      offY = p.getDouble('offY') ?? offY;
      scaleX = p.getDouble('scaleX') ?? scaleX;
      scaleY = p.getDouble('scaleY') ?? scaleY;
      fov = p.getDouble('fov') ?? fov;
      anchored = p.getBool('anchored') ?? anchored;
      handOnTop = p.getBool('handOnTop') ?? handOnTop;
      maskScale = p.getDouble('maskScale') ?? maskScale;
    } catch (_) {}
    notifyListeners();
  }

  Future<void> save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool('flipX', flipX);
      await p.setBool('flipY', flipY);
      await p.setDouble('offX', offX);
      await p.setDouble('offY', offY);
      await p.setDouble('scaleX', scaleX);
      await p.setDouble('scaleY', scaleY);
      await p.setDouble('fov', fov);
      await p.setBool('anchored', anchored);
      await p.setBool('handOnTop', handOnTop);
      await p.setDouble('maskScale', maskScale);
    } catch (_) {}
  }

  void resetCalibration() {
    flipX = false;
    flipY = false;
    offX = 0;
    offY = 0;
    scaleX = 1;
    scaleY = 1;
    notifyListeners();
    save();
  }
}
