import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:impetus/core/biomechanics/movement_analyzer.dart';
import 'package:impetus/features/fitness_demo/squat_analyzer.dart';

MovementPose _squatPose({
  required DateTime timestamp,
  required double shoulderX,
  required double shoulderY,
  required double hipX,
  required double hipY,
  required double kneeX,
  required double kneeY,
  required double ankleX,
  required double ankleY,
}) {
  return MovementPose(
    timestamp: timestamp,
    landmarks: {
      PoseLandmarkType.leftShoulder:
          NormalizedPoint3D(x: shoulderX, y: shoulderY),
      PoseLandmarkType.leftHip: NormalizedPoint3D(x: hipX, y: hipY),
      PoseLandmarkType.leftKnee: NormalizedPoint3D(x: kneeX, y: kneeY),
      PoseLandmarkType.leftAnkle: NormalizedPoint3D(x: ankleX, y: ankleY),
    },
  );
}

void main() {
  group('SquatAnalyzer', () {
    test('rileva una ripetizione valida di squat profondo con busto composto',
        () {
      final analyzer = SquatAnalyzer();
      expect(analyzer.disciplineId, 'fitness_squat');
      expect(analyzer.currentPhase, SquatPhase.standing);

      final t0 = DateTime(2026, 1, 1, 10);

      // Posizione eretta (~180°)
      expect(
        analyzer.analyze(
          _squatPose(
            timestamp: t0,
            shoulderX: 200,
            shoulderY: 100,
            hipX: 200,
            hipY: 250,
            kneeX: 200,
            kneeY: 380,
            ankleX: 200,
            ankleY: 510,
          ),
          t0,
          heightCm: 175,
          weightKg: 75,
        ),
        isNull,
      );
      expect(analyzer.currentPhase, SquatPhase.standing);

      // Discesa (~125°)
      expect(
        analyzer.analyze(
          _squatPose(
            timestamp: t0.add(const Duration(milliseconds: 200)),
            shoulderX: 210,
            shoulderY: 150,
            hipX: 195,
            hipY: 300,
            kneeX: 245,
            kneeY: 380,
            ankleX: 200,
            ankleY: 510,
          ),
          t0.add(const Duration(milliseconds: 200)),
          heightCm: 175,
          weightKg: 75,
        ),
        isNull,
      );
      expect(analyzer.currentPhase, SquatPhase.descending);

      // Punto di massima accosciata (< 105°, busto ~11° < 45°)
      expect(
        analyzer.analyze(
          _squatPose(
            timestamp: t0.add(const Duration(milliseconds: 450)),
            shoulderX: 220,
            shoulderY: 210,
            hipX: 190,
            hipY: 360,
            kneeX: 260,
            kneeY: 380,
            ankleX: 200,
            ankleY: 510,
          ),
          t0.add(const Duration(milliseconds: 450)),
          heightCm: 175,
          weightKg: 75,
        ),
        isNull,
      );
      expect(analyzer.currentPhase, SquatPhase.bottom);

      // Risalita (~125°)
      expect(
        analyzer.analyze(
          _squatPose(
            timestamp: t0.add(const Duration(milliseconds: 700)),
            shoulderX: 210,
            shoulderY: 150,
            hipX: 195,
            hipY: 300,
            kneeX: 245,
            kneeY: 380,
            ankleX: 200,
            ankleY: 510,
          ),
          t0.add(const Duration(milliseconds: 700)),
          heightCm: 175,
          weightKg: 75,
        ),
        isNull,
      );
      expect(analyzer.currentPhase, SquatPhase.ascending);

      // Chiusura ripetizione (> 155°)
      final event = analyzer.analyze(
        _squatPose(
          timestamp: t0.add(const Duration(milliseconds: 950)),
          shoulderX: 200,
          shoulderY: 100,
          hipX: 200,
          hipY: 250,
          kneeX: 200,
          kneeY: 380,
          ankleX: 200,
          ankleY: 510,
        ),
        t0.add(const Duration(milliseconds: 950)),
        heightCm: 175,
        weightKg: 75,
      );

      expect(event, isNotNull);
      expect(event!.isValid, isTrue);
      expect(event.minKneeAngle, lessThan(105.0));
      expect(event.maxTorsoLeanDeg, lessThan(45.0));
      expect(event.estimatedDepthCm, greaterThan(15.0));
      expect(event.errorFeedback, isNull);
      expect(analyzer.currentPhase, SquatPhase.standing);
    });

    test('segnala accosciata insufficiente se non raggiunge la profondità target',
        () {
      final analyzer = SquatAnalyzer();
      final t0 = DateTime(2026, 1, 1, 10);

      analyzer.analyze(
        _squatPose(
          timestamp: t0,
          shoulderX: 200,
          shoulderY: 100,
          hipX: 200,
          hipY: 250,
          kneeX: 200,
          kneeY: 380,
          ankleX: 200,
          ankleY: 510,
        ),
        t0,
        heightCm: 175,
        weightKg: 75,
      );

      // Mezzo squat (~126°, > 105°)
      analyzer.analyze(
        _squatPose(
          timestamp: t0.add(const Duration(milliseconds: 250)),
          shoulderX: 210,
          shoulderY: 150,
          hipX: 195,
          hipY: 300,
          kneeX: 245,
          kneeY: 380,
          ankleX: 200,
          ankleY: 510,
        ),
        t0.add(const Duration(milliseconds: 250)),
        heightCm: 175,
        weightKg: 75,
      );

      final event = analyzer.analyze(
        _squatPose(
          timestamp: t0.add(const Duration(milliseconds: 550)),
          shoulderX: 200,
          shoulderY: 100,
          hipX: 200,
          hipY: 250,
          kneeX: 200,
          kneeY: 380,
          ankleX: 200,
          ankleY: 510,
        ),
        t0.add(const Duration(milliseconds: 550)),
        heightCm: 175,
        weightKg: 75,
      );

      expect(event, isNotNull);
      expect(event!.isValid, isFalse);
      expect(event.minKneeAngle, greaterThanOrEqualTo(105.0));
      expect(event.errorFeedback, 'Accosciata insufficiente');
    });

    test('segnala inclinazione eccessiva del busto in avanti (> 45°)', () {
      final analyzer = SquatAnalyzer();
      final t0 = DateTime(2026, 1, 1, 10);

      analyzer.analyze(
        _squatPose(
          timestamp: t0,
          shoulderX: 200,
          shoulderY: 100,
          hipX: 200,
          hipY: 250,
          kneeX: 200,
          kneeY: 380,
          ankleX: 200,
          ankleY: 510,
        ),
        t0,
        heightCm: 175,
        weightKg: 75,
      );

      // Accosciata profonda ma busto molto inclinato in avanti (~68° > 45°)
      analyzer.analyze(
        _squatPose(
          timestamp: t0.add(const Duration(milliseconds: 300)),
          shoulderX: 340,
          shoulderY: 300,
          hipX: 190,
          hipY: 360,
          kneeX: 260,
          kneeY: 380,
          ankleX: 200,
          ankleY: 510,
        ),
        t0.add(const Duration(milliseconds: 300)),
        heightCm: 175,
        weightKg: 75,
      );

      final event = analyzer.analyze(
        _squatPose(
          timestamp: t0.add(const Duration(milliseconds: 650)),
          shoulderX: 200,
          shoulderY: 100,
          hipX: 200,
          hipY: 250,
          kneeX: 200,
          kneeY: 380,
          ankleX: 200,
          ankleY: 510,
        ),
        t0.add(const Duration(milliseconds: 650)),
        heightCm: 175,
        weightKg: 75,
      );

      expect(event, isNotNull);
      expect(event!.isValid, isFalse);
      expect(event.maxTorsoLeanDeg, greaterThan(45.0));
      expect(event.errorFeedback, 'Busto troppo inclinato in avanti');
    });
  });
}
