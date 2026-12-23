import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:impetus/features/training/widgets/pose_overlay.dart';
import 'package:impetus/features/training/widgets/pose_painter.dart';

Pose _samplePose({double wristLikelihood = 0.9}) {
  PoseLandmark lm(
    PoseLandmarkType type,
    double x,
    double y, {
    double likelihood = 0.9,
  }) =>
      PoseLandmark(type: type, x: x, y: y, z: 0, likelihood: likelihood);

  return Pose(
    landmarks: {
      PoseLandmarkType.nose: lm(PoseLandmarkType.nose, 240, 100),
      PoseLandmarkType.leftEye: lm(PoseLandmarkType.leftEye, 250, 95),
      PoseLandmarkType.rightEye: lm(PoseLandmarkType.rightEye, 230, 95),
      PoseLandmarkType.leftEar: lm(PoseLandmarkType.leftEar, 265, 100),
      PoseLandmarkType.rightEar: lm(PoseLandmarkType.rightEar, 215, 100),
      PoseLandmarkType.leftShoulder: lm(PoseLandmarkType.leftShoulder, 290, 180),
      PoseLandmarkType.rightShoulder: lm(PoseLandmarkType.rightShoulder, 190, 180),
      PoseLandmarkType.leftElbow: lm(PoseLandmarkType.leftElbow, 310, 250),
      PoseLandmarkType.rightElbow: lm(PoseLandmarkType.rightElbow, 170, 250),
      PoseLandmarkType.leftWrist: lm(
        PoseLandmarkType.leftWrist,
        300,
        200,
        likelihood: wristLikelihood,
      ),
      PoseLandmarkType.rightWrist: lm(PoseLandmarkType.rightWrist, 180, 200),
      PoseLandmarkType.leftHip: lm(PoseLandmarkType.leftHip, 275, 340),
      PoseLandmarkType.rightHip: lm(PoseLandmarkType.rightHip, 205, 340),
      PoseLandmarkType.leftKnee: lm(PoseLandmarkType.leftKnee, 275, 450),
      PoseLandmarkType.rightKnee: lm(PoseLandmarkType.rightKnee, 205, 450),
      PoseLandmarkType.leftAnkle: lm(PoseLandmarkType.leftAnkle, 275, 560),
      PoseLandmarkType.rightAnkle: lm(PoseLandmarkType.rightAnkle, 205, 560),
    },
  );
}

void main() {
  group('PosePainter & PoseOverlay', () {
    test('paint gestisce pose nulla, pose completa/parziale Android e iOS e shouldRepaint',
        () {
      final notifier = ValueNotifier<Pose?>(null);
      addTearDown(notifier.dispose);

      final basePainter = PosePainter(
        imageSize: const Size(640, 480),
        poseNotifier: notifier,
        skeletonColor: Colors.cyanAccent,
        cameraLensDirection: CameraLensDirection.front,
        isAndroidOverride: true,
      );

      final emptyRecorder = ui.PictureRecorder();
      basePainter.paint(Canvas(emptyRecorder), const Size(360, 480));
      emptyRecorder.endRecording().dispose();

      // Posa completa + barra potenza + rotazione Android 90deg + mirror frontale
      notifier.value = _samplePose();
      final androidPainter = PosePainter(
        imageSize: const Size(640, 480),
        poseNotifier: notifier,
        skeletonColor: Colors.cyanAccent,
        cameraLensDirection: CameraLensDirection.front,
        lastEnergyJ: 320,
        isAndroidOverride: true,
      );
      final androidRec = ui.PictureRecorder();
      androidPainter.paint(Canvas(androidRec), const Size(360, 480));
      androidRec.endRecording().dispose();

      // Modalita iOS (nessuno swap/mirror) + landmark sotto soglia 0.25 filtrato
      notifier.value = _samplePose(wristLikelihood: 0.1);
      final iosPainter = PosePainter(
        imageSize: const Size(480, 640),
        poseNotifier: notifier,
        skeletonColor: Colors.orangeAccent,
        cameraLensDirection: CameraLensDirection.back,
        inputImageRotation: InputImageRotation.rotation0deg,
        isAndroidOverride: false,
      );
      final iosRec = ui.PictureRecorder();
      iosPainter.paint(Canvas(iosRec), const Size(360, 480));
      iosRec.endRecording().dispose();

      expect(basePainter.shouldRepaint(basePainter), isFalse);
      expect(basePainter.shouldRepaint(androidPainter), isTrue);
      expect(androidPainter.shouldRepaint(iosPainter), isTrue);
    });

    testWidgets('PoseOverlay renderizza CustomPaint con aspectRatio atteso',
        (tester) async {
      final notifier = ValueNotifier<Pose?>(_samplePose());
      addTearDown(notifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PoseOverlay(
              aspectRatio: 0.75,
              painter: PosePainter(
                imageSize: const Size(640, 480),
                poseNotifier: notifier,
                skeletonColor: Colors.cyanAccent,
                cameraLensDirection: CameraLensDirection.front,
                lastEnergyJ: 250,
                isAndroidOverride: true,
              ),
            ),
          ),
        ),
      );

      final aspect = tester.widget<AspectRatio>(find.byType(AspectRatio));
      expect(aspect.aspectRatio, 0.75);
      expect(find.byType(CustomPaint), findsAtLeastNWidgets(1));
    });
  });
}
