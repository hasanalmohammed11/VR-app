import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:hand_landmarker/hand_landmarker.dart';

/// يدير الكاميرا وتتبع اليد (MediaPipe عبر حزمة hand_landmarker).
class HandCamera extends ChangeNotifier {
  CameraController? controller;
  HandLandmarkerPlugin? _plugin;
  List<CameraDescription> _cameras = const [];
  int _index = 0;
  bool ready = false;
  bool _busy = false;
  String? error;

  Stream<List<Hand>>? get stream => _plugin?.landmarkStream;

  bool get isFront =>
      controller?.description.lensDirection == CameraLensDirection.front;

  Future<void> start() async {
    if (_busy || ready) return;
    _busy = true;
    try {
      error = null;
      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
        final f = _cameras
            .indexWhere((c) => c.lensDirection == CameraLensDirection.front);
        _index = f >= 0 ? f : 0;
      }
      if (_cameras.isEmpty) {
        throw 'لا توجد كاميرا';
      }
      await _open();
    } catch (e) {
      error = 'تعذر تشغيل الكاميرا: $e';
      ready = false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> _open() async {
    final c = CameraController(
      _cameras[_index],
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );
    await c.initialize();
    _plugin ??= HandLandmarkerPlugin.create(
      numHands: 2,
      minHandDetectionConfidence: 0.6,
      delegate: HandLandmarkerDelegate.gpu,
    );
    await c.startImageStream((image) {
      _plugin?.processFrame(image, c.description.sensorOrientation);
    });
    controller = c;
    ready = true;
  }

  Future<void> stop() async {
    final c = controller;
    ready = false;
    controller = null;
    notifyListeners();
    if (c != null) {
      await Future.delayed(const Duration(milliseconds: 100));
      try {
        await c.stopImageStream();
      } catch (_) {}
      await c.dispose();
    }
  }

  Future<void> switchCamera() async {
    if (_busy || _cameras.length < 2) return;
    _busy = true;
    try {
      final current = _cameras[_index].lensDirection;
      await stop();
      final next = _cameras.indexWhere((c) => c.lensDirection != current);
      _index = next >= 0 ? next : (_index + 1) % _cameras.length;
      await _open();
    } catch (e) {
      error = 'تعذر تبديل الكاميرا: $e';
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    final c = controller;
    controller = null;
    try {
      c?.stopImageStream();
    } catch (_) {}
    c?.dispose();
    _plugin?.dispose();
    super.dispose();
  }
}
