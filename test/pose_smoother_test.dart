import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:impetus/features/training/engine/pose_smoother.dart';

void main() {
  group('PoseSmoother', () {
    test('attenua maggiormente le oscillazioni su asse Z rispetto al piano XY',
        () {
      final smoother = PoseSmoother();
      final t0 = DateTime(2026, 1, 1, 10);

      for (var i = 0; i < 3; i++) {
        smoother.smooth(
          Pose(
            landmarks: {
              PoseLandmarkType.leftWrist: PoseLandmark(
                type: PoseLandmarkType.leftWrist,
                x: 220,
                y: 180,
                z: -20,
                likelihood: 0.9,
              ),
            },
          ),
          t0.add(Duration(milliseconds: i * 33)),
        );
      }

      final spiked = smoother.smooth(
        Pose(
          landmarks: {
            PoseLandmarkType.leftWrist: PoseLandmark(
              type: PoseLandmarkType.leftWrist,
              x: 250,
              y: 180,
              z: 10,
              likelihood: 0.9,
            ),
          },
        ),
        t0.add(const Duration(milliseconds: 99)),
      );

      final wrist = spiked.landmarks[PoseLandmarkType.leftWrist]!;
      final deltaX = (wrist.x - 220).abs();
      final deltaZ = (wrist.z - (-20)).abs();

      expect(deltaZ, lessThan(30));
      expect(deltaZ, lessThan(deltaX));
    });

    test('mantiene il landmark per 5 frame di occlusione e lo rimuove al 6o',
        () {
      final smoother = PoseSmoother();
      final t0 = DateTime(2026, 1, 1, 10);

      final initial = smoother.smooth(
        Pose(
          landmarks: {
            PoseLandmarkType.leftWrist: PoseLandmark(
              type: PoseLandmarkType.leftWrist,
              x: 220,
              y: 180,
              z: -20,
              likelihood: 0.9,
            ),
          },
        ),
        t0,
      );
      expect(initial.landmarks.containsKey(PoseLandmarkType.leftWrist), isTrue);

      for (var i = 1; i <= 5; i++) {
        final held = smoother.smooth(
          Pose(landmarks: const {}),
          t0.add(Duration(milliseconds: i * 33)),
        );
        expect(
          held.landmarks.containsKey(PoseLandmarkType.leftWrist),
          isTrue,
          reason: 'Frame mancante #$i dovrebbe essere tollerato',
        );
      }

      final expired = smoother.smooth(
        Pose(landmarks: const {}),
        t0.add(const Duration(milliseconds: 6 * 33)),
      );
      expect(expired.landmarks.containsKey(PoseLandmarkType.leftWrist), isFalse);
    });
  });
}
