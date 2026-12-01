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
  });
}
