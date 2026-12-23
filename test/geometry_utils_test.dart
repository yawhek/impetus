import 'package:flutter_test/flutter_test.dart';
import 'package:impetus/core/biomechanics/movement_analyzer.dart';
import 'package:impetus/core/math/geometry_utils.dart';

void main() {
  group('GeometryUtils', () {
    test('calcola correttamente angoli retti, piatti e degeneri in 2D', () {
      const hip = NormalizedPoint3D(x: 0, y: 0);
      const knee = NormalizedPoint3D(x: 0, y: 100);
      const ankleRight = NormalizedPoint3D(x: 100, y: 100);
      const ankleStraight = NormalizedPoint3D(x: 0, y: 200);

      expect(
        GeometryUtils.calculateAnglePoints(hip, knee, ankleRight),
        closeTo(90, 0.01),
      );
      expect(
        GeometryUtils.calculateAnglePoints(hip, knee, ankleStraight),
        closeTo(180, 0.01),
      );
      expect(GeometryUtils.calculateAnglePoints(knee, knee, knee), 0);
    });

    test('calcola correttamente angoli 3D con profondita sull asse Z e casi degeneri',
        () {
      const shoulder = NormalizedPoint3D(x: 0, y: 0);
      const elbow = NormalizedPoint3D(x: 0, y: 100);
      const wristForward = NormalizedPoint3D(x: 0, y: 100, z: -100);
      const wristExtended = NormalizedPoint3D(x: 0, y: 200);

      expect(
        GeometryUtils.calculateAngle3DPoints(shoulder, elbow, wristForward),
        closeTo(90, 0.01),
      );
      expect(
        GeometryUtils.calculateAngle3DPoints(shoulder, elbow, wristExtended),
        closeTo(180, 0.01),
      );
      expect(GeometryUtils.calculateAngle3DPoints(elbow, elbow, elbow), 0);
    });
  });
}
