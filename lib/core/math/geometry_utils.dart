import 'dart:math' as math;

import 'package:impetus/core/biomechanics/movement_analyzer.dart';

// Funzioni di geometria per il calcolo degli angoli articolari dai landmark.
class GeometryUtils {
  // Angolo 2D tra tre punti articolari con vertice in b
  static double calculateAnglePoints(
    NormalizedPoint3D a,
    NormalizedPoint3D b,
    NormalizedPoint3D c,
  ) {
    final radians =
        math.atan2(c.y - b.y, c.x - b.x) - math.atan2(a.y - b.y, a.x - b.x);
    var angle = (radians * 180.0 / math.pi).abs();
    if (angle > 180.0) angle = 360.0 - angle;
    return angle;
  }

  // Angolo 3D tra a-b-c; clamping su [-1, 1] per evitare NaN su acos per errori floating-point
  static double calculateAngle3DPoints(
    NormalizedPoint3D a,
    NormalizedPoint3D b,
    NormalizedPoint3D c,
  ) {
    final ax = a.x - b.x;
    final ay = a.y - b.y;
    final az = a.z - b.z;

    final bx = c.x - b.x;
    final by = c.y - b.y;
    final bz = c.z - b.z;

    final dotProduct = (ax * bx) + (ay * by) + (az * bz);
    final magA = math.sqrt(ax * ax + ay * ay + az * az);
    final magB = math.sqrt(bx * bx + by * by + bz * bz);

    if (magA == 0 || magB == 0) return 0;

    var cosTheta = dotProduct / (magA * magB);
    cosTheta = cosTheta.clamp(-1.0, 1.0);

    return math.acos(cosTheta) * (180.0 / math.pi);
  }
}
