import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

// Disegna lo scheletro rilevato e la barra dell'energia di impatto in sovrimpressione
class PosePainter extends CustomPainter {
  PosePainter({
    required this.imageSize,
    required this.poseNotifier,
    required this.skeletonColor,
    required this.cameraLensDirection,
    this.inputImageRotation = InputImageRotation.rotation90deg,
    this.lastEnergyJ = 0.0,
    bool? isAndroidOverride,
  })  : isAndroid = isAndroidOverride ?? Platform.isAndroid,
        super(repaint: poseNotifier);

  final Size imageSize;
  final ValueNotifier<Pose?> poseNotifier;
  final Color skeletonColor;
  final CameraLensDirection cameraLensDirection;
  final InputImageRotation inputImageRotation;
  final double lastEnergyJ;
  final bool isAndroid;

  final Paint _leftGlow = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..color = Colors.cyanAccent.withValues(alpha: 0.25);
  final Paint _rightGlow = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..color = Colors.deepOrangeAccent.withValues(alpha: 0.25);
  final Paint _leftCore = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..color = Colors.cyanAccent;
  final Paint _rightCore = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..color = Colors.deepOrangeAccent;

  final Paint _torsoGlow = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final Paint _torsoCore = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  final Paint _headGlow = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final Paint _headCore = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  final Paint _leftFingerGlow = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..color = Colors.cyanAccent.withValues(alpha: 0.15);
  final Paint _leftFingerCore = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..color = Colors.cyanAccent.withValues(alpha: 0.7);
  final Paint _rightFingerGlow = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..color = Colors.deepOrangeAccent.withValues(alpha: 0.15);
  final Paint _rightFingerCore = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..color = Colors.deepOrangeAccent.withValues(alpha: 0.7);

  final Paint _jointFill = Paint()..style = PaintingStyle.fill;
  final Paint _jointBorder = Paint()
    ..style = PaintingStyle.stroke
    ..color = Colors.black54;
  final Paint _jointGlow = Paint()..style = PaintingStyle.fill;

  final Paint _powerBarBg = Paint()..color = Colors.white10;
  final Paint _powerBarFill = Paint();
  final Paint _powerBarPeak = Paint()
    ..color = Colors.white
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.0;

  static const List<(PoseLandmarkType, PoseLandmarkType)> _headBones = [
    (PoseLandmarkType.nose, PoseLandmarkType.leftEar),
    (PoseLandmarkType.nose, PoseLandmarkType.rightEar),
    (PoseLandmarkType.leftEar, PoseLandmarkType.leftShoulder),
    (PoseLandmarkType.rightEar, PoseLandmarkType.rightShoulder),
  ];

  static const List<(PoseLandmarkType, PoseLandmarkType)> _torsoBones = [
    (PoseLandmarkType.leftShoulder, PoseLandmarkType.rightShoulder),
    (PoseLandmarkType.leftHip, PoseLandmarkType.rightHip),
  ];

  static const List<(PoseLandmarkType, PoseLandmarkType)> _leftBones = [
    (PoseLandmarkType.leftShoulder, PoseLandmarkType.leftElbow),
    (PoseLandmarkType.leftElbow, PoseLandmarkType.leftWrist),
    (PoseLandmarkType.leftShoulder, PoseLandmarkType.leftHip),
    (PoseLandmarkType.leftHip, PoseLandmarkType.leftKnee),
    (PoseLandmarkType.leftKnee, PoseLandmarkType.leftAnkle),
    (PoseLandmarkType.leftAnkle, PoseLandmarkType.leftHeel),
    (PoseLandmarkType.leftHeel, PoseLandmarkType.leftFootIndex),
    (PoseLandmarkType.leftAnkle, PoseLandmarkType.leftFootIndex),
  ];

  static const List<(PoseLandmarkType, PoseLandmarkType)> _leftFingerBones = [
    (PoseLandmarkType.leftWrist, PoseLandmarkType.leftIndex),
    (PoseLandmarkType.leftWrist, PoseLandmarkType.leftThumb),
    (PoseLandmarkType.leftWrist, PoseLandmarkType.leftPinky),
  ];

  static const List<(PoseLandmarkType, PoseLandmarkType)> _rightBones = [
    (PoseLandmarkType.rightShoulder, PoseLandmarkType.rightElbow),
    (PoseLandmarkType.rightElbow, PoseLandmarkType.rightWrist),
    (PoseLandmarkType.rightShoulder, PoseLandmarkType.rightHip),
    (PoseLandmarkType.rightHip, PoseLandmarkType.rightKnee),
    (PoseLandmarkType.rightKnee, PoseLandmarkType.rightAnkle),
    (PoseLandmarkType.rightAnkle, PoseLandmarkType.rightHeel),
    (PoseLandmarkType.rightHeel, PoseLandmarkType.rightFootIndex),
    (PoseLandmarkType.rightAnkle, PoseLandmarkType.rightFootIndex),
  ];

  static const List<(PoseLandmarkType, PoseLandmarkType)> _rightFingerBones = [
    (PoseLandmarkType.rightWrist, PoseLandmarkType.rightIndex),
    (PoseLandmarkType.rightWrist, PoseLandmarkType.rightThumb),
    (PoseLandmarkType.rightWrist, PoseLandmarkType.rightPinky),
  ];

  static const List<PoseLandmarkType> _torsoJoints = [
    PoseLandmarkType.leftShoulder,
    PoseLandmarkType.rightShoulder,
    PoseLandmarkType.leftHip,
    PoseLandmarkType.rightHip,
  ];
  static const List<PoseLandmarkType> _midJoints = [
    PoseLandmarkType.leftElbow,
    PoseLandmarkType.rightElbow,
    PoseLandmarkType.leftKnee,
    PoseLandmarkType.rightKnee,
  ];
  static const List<PoseLandmarkType> _extremityJoints = [
    PoseLandmarkType.leftWrist,
    PoseLandmarkType.rightWrist,
    PoseLandmarkType.leftAnkle,
    PoseLandmarkType.rightAnkle,
  ];
  static const List<PoseLandmarkType> _detailJoints = [
    PoseLandmarkType.leftHeel,
    PoseLandmarkType.leftFootIndex,
    PoseLandmarkType.rightHeel,
    PoseLandmarkType.rightFootIndex,
    PoseLandmarkType.leftIndex,
    PoseLandmarkType.leftThumb,
    PoseLandmarkType.leftPinky,
    PoseLandmarkType.rightIndex,
    PoseLandmarkType.rightThumb,
    PoseLandmarkType.rightPinky,
  ];

  bool get _swapsAxes {
    if (!isAndroid) return false;
    return inputImageRotation == InputImageRotation.rotation90deg ||
        inputImageRotation == InputImageRotation.rotation270deg;
  }

  double get _frameWidth => _swapsAxes ? imageSize.height : imageSize.width;
  double get _frameHeight => _swapsAxes ? imageSize.width : imageSize.height;

  double _toCanvasX(double x, Size canvasSize) {
    final w = _frameWidth > 0 ? _frameWidth : 1.0;
    return x * canvasSize.width / w;
  }

  double _toCanvasY(double y, Size canvasSize) {
    final h = _frameHeight > 0 ? _frameHeight : 1.0;
    return y * canvasSize.height / h;
  }

  Map<PoseLandmarkType, Offset> _projectLandmarks(
    Pose pose,
    Size size, {
    required bool shouldMirrorX,
  }) {
    final projected = <PoseLandmarkType, Offset>{};
    pose.landmarks.forEach((type, p) {
      if (p.likelihood < 0.25) return;
      var x = _toCanvasX(p.x, size);
      final y = _toCanvasY(p.y, size);
      if (shouldMirrorX) {
        x = size.width - x;
      }
      projected[type] = Offset(x, y);
    });
    return projected;
  }

  void _drawBones(
    Canvas canvas,
    Map<PoseLandmarkType, Offset> points,
    List<(PoseLandmarkType, PoseLandmarkType)> bones,
    Paint glow,
    Paint core,
  ) {
    for (final (t1, t2) in bones) {
      final o1 = points[t1];
      final o2 = points[t2];
      if (o1 == null || o2 == null) continue;
      canvas.drawLine(o1, o2, glow);
      canvas.drawLine(o1, o2, core);
    }
  }

  void _drawJointAt(
    Canvas canvas,
    Offset? point,
    double radius, {
    Color? color,
  }) {
    if (point == null) return;
    _jointFill.color = color ?? Colors.white;
    _jointGlow.color = (color ?? Colors.white).withValues(alpha: 0.2);

    canvas.drawCircle(point, radius * 1.5, _jointGlow);
    canvas.drawCircle(point, radius, _jointFill);
    canvas.drawCircle(point, radius, _jointBorder);
  }

  void _drawHead(
    Canvas canvas,
    Map<PoseLandmarkType, Offset> points,
    double smallJointRadius,
  ) {
    _drawBones(canvas, points, _headBones, _headGlow, _headCore);

    final lEye = points[PoseLandmarkType.leftEye];
    final rEye = points[PoseLandmarkType.rightEye];
    if (lEye != null && rEye != null) {
      canvas.drawLine(lEye, rEye, _headCore);
    }

    _drawJointAt(
      canvas,
      points[PoseLandmarkType.nose],
      smallJointRadius,
      color: skeletonColor,
    );
    _drawJointAt(
      canvas,
      points[PoseLandmarkType.leftEar],
      smallJointRadius * 0.7,
      color: skeletonColor.withValues(alpha: 0.6),
    );
    _drawJointAt(
      canvas,
      points[PoseLandmarkType.rightEar],
      smallJointRadius * 0.7,
      color: skeletonColor.withValues(alpha: 0.6),
    );
    _drawJointAt(
      canvas,
      lEye,
      smallJointRadius * 0.5,
      color: skeletonColor.withValues(alpha: 0.5),
    );
    _drawJointAt(
      canvas,
      rEye,
      smallJointRadius * 0.5,
      color: skeletonColor.withValues(alpha: 0.5),
    );
  }

  static const LinearGradient _energyBarGradient = LinearGradient(
    colors: [Colors.cyanAccent, Colors.orangeAccent, Colors.redAccent],
  );
  Rect? _cachedEnergyBarRect;

  void _drawEnergyHUD(Canvas canvas, Size size, double scaleFactor) {
    if (lastEnergyJ <= 0) return;

    final barWidth = size.width * 0.4;
    final barHeight = (12.0 * scaleFactor).clamp(8.0, 20.0);
    final center = Offset(size.width / 2, size.height - 100);
    final barRect =
        Rect.fromCenter(center: center, width: barWidth, height: barHeight);

    if (_cachedEnergyBarRect != barRect) {
      _powerBarFill.shader = _energyBarGradient.createShader(barRect);
      _cachedEnergyBarRect = barRect;
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(barRect, Radius.circular(barHeight / 2)),
      _powerBarBg,
    );

    final progress = (lastEnergyJ / 580.0).clamp(0.0, 1.0);
    final fillRect = Rect.fromLTWH(
      barRect.left,
      barRect.top,
      barWidth * progress,
      barHeight,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(fillRect, Radius.circular(barHeight / 2)),
      _powerBarFill,
    );

    canvas.drawLine(
      Offset(barRect.left + barWidth * progress, barRect.top - 5),
      Offset(barRect.left + barWidth * progress, barRect.bottom + 5),
      _powerBarPeak,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final pose = poseNotifier.value;
    if (pose == null) return;

    final lS = pose.landmarks[PoseLandmarkType.leftShoulder];
    final rS = pose.landmarks[PoseLandmarkType.rightShoulder];
    double scaleFactor = 1;
    if (lS != null && rS != null) {
      final rawSW = (lS.x - rS.x).abs();
      final mappedSW = _toCanvasX(rawSW, size);
      scaleFactor = (mappedSW / size.width) * 2.5;
    }

    final boneGlowWidth = (8.0 * scaleFactor).clamp(4.0, 16.0);
    final boneCoreWidth = (3.0 * scaleFactor).clamp(2.0, 6.0);
    final spineWidth = (4.0 * scaleFactor).clamp(2.5, 8.0);
    final jointRadius = (6.0 * scaleFactor).clamp(3.0, 12.0);
    final smallJointRadius = (3.5 * scaleFactor).clamp(2.0, 7.0);

    _leftGlow.strokeWidth = boneGlowWidth;
    _rightGlow.strokeWidth = boneGlowWidth;
    _leftCore.strokeWidth = boneCoreWidth;
    _rightCore.strokeWidth = boneCoreWidth;
    _torsoGlow
      ..strokeWidth = boneGlowWidth
      ..color = skeletonColor.withValues(alpha: 0.2);
    _torsoCore
      ..strokeWidth = spineWidth
      ..color = skeletonColor;
    _headGlow
      ..strokeWidth = boneGlowWidth * 0.7
      ..color = skeletonColor.withValues(alpha: 0.2);
    _headCore
      ..strokeWidth = boneCoreWidth * 0.8
      ..color = skeletonColor.withValues(alpha: 0.8);
    _leftFingerGlow.strokeWidth = boneGlowWidth * 0.5;
    _leftFingerCore.strokeWidth = boneCoreWidth * 0.6;
    _rightFingerGlow.strokeWidth = boneGlowWidth * 0.5;
    _rightFingerCore.strokeWidth = boneCoreWidth * 0.6;
    _jointBorder.strokeWidth = (1.5 * scaleFactor).clamp(1.0, 3.0);

    final shouldMirrorX =
        isAndroid && cameraLensDirection == CameraLensDirection.front;
    final points = _projectLandmarks(pose, size, shouldMirrorX: shouldMirrorX);

    _drawHead(canvas, points, smallJointRadius);
    _drawBones(canvas, points, _torsoBones, _torsoGlow, _torsoCore);

    final ls = points[PoseLandmarkType.leftShoulder];
    final rs = points[PoseLandmarkType.rightShoulder];
    final lh = points[PoseLandmarkType.leftHip];
    final rh = points[PoseLandmarkType.rightHip];
    if (ls != null && rs != null && lh != null && rh != null) {
      final midShoulder = Offset((ls.dx + rs.dx) / 2, (ls.dy + rs.dy) / 2);
      final midHip = Offset((lh.dx + rh.dx) / 2, (lh.dy + rh.dy) / 2);
      canvas.drawLine(midShoulder, midHip, _torsoGlow);
      canvas.drawLine(midShoulder, midHip, _torsoCore);
    }

    _drawEnergyHUD(canvas, size, scaleFactor);
    _drawBones(canvas, points, _leftBones, _leftGlow, _leftCore);
    _drawBones(
      canvas,
      points,
      _leftFingerBones,
      _leftFingerGlow,
      _leftFingerCore,
    );
    _drawBones(canvas, points, _rightBones, _rightGlow, _rightCore);
    _drawBones(
      canvas,
      points,
      _rightFingerBones,
      _rightFingerGlow,
      _rightFingerCore,
    );

    for (final j in _torsoJoints) {
      _drawJointAt(canvas, points[j], jointRadius, color: skeletonColor);
    }
    for (final j in _midJoints) {
      _drawJointAt(canvas, points[j], jointRadius * 0.85);
    }
    for (final j in _extremityJoints) {
      _drawJointAt(canvas, points[j], smallJointRadius, color: skeletonColor);
    }
    for (final j in _detailJoints) {
      _drawJointAt(canvas, points[j], smallJointRadius * 0.6);
    }
  }

  @override
  bool shouldRepaint(covariant PosePainter oldDelegate) {
    return oldDelegate.poseNotifier != poseNotifier ||
        oldDelegate.lastEnergyJ != lastEnergyJ ||
        oldDelegate.skeletonColor != skeletonColor ||
        oldDelegate.imageSize != imageSize ||
        oldDelegate.cameraLensDirection != cameraLensDirection ||
        oldDelegate.inputImageRotation != inputImageRotation;
  }
}
