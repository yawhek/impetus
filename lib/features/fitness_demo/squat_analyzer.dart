import 'dart:math' as math;

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:impetus/core/biomechanics/movement_analyzer.dart';
import 'package:impetus/core/math/geometry_utils.dart';

enum SquatPhase { standing, descending, bottom, ascending }

class SquatRepEvent {
  const SquatRepEvent({
    required this.isValid,
    required this.minKneeAngle,
    required this.maxTorsoLeanDeg,
    required this.estimatedDepthCm,
    this.errorFeedback,
  });

  final bool isValid;
  final double minKneeAngle;
  final double maxTorsoLeanDeg;
  final double estimatedDepthCm;
  final String? errorFeedback;
}

typedef _SquatSide = ({
  NormalizedPoint3D shoulder,
  NormalizedPoint3D hip,
  NormalizedPoint3D knee,
  NormalizedPoint3D ankle,
  double confidence,
});

// Analizzatore dimostrativo fitness per il conteggio e la qualità tecnica dello squat.
class SquatAnalyzer implements MovementAnalyzer<SquatRepEvent> {
  static const double _minLikelihood = 0.4;
  static const double _descentStartThreshold = 145;
  static const double _bottomAngleThreshold = 105;
  static const double _standingAngleThreshold = 155;
  static const double _maxTorsoLeanThreshold = 45;

  SquatPhase _phase = SquatPhase.standing;
  double _minKneeAngle = 180;
  double _maxTorsoLeanDeg = 0;

  SquatPhase get currentPhase => _phase;

  @override
  String get disciplineId => 'fitness_squat';

  @override
  void reset() {
    _phase = SquatPhase.standing;
    _minKneeAngle = 180;
    _maxTorsoLeanDeg = 0;
  }

  @override
  SquatRepEvent? analyze(
    MovementPose pose,
    DateTime now, {
    required double heightCm,
    required double weightKg,
  }) {
    final side = _pickMostConfidentSide(pose.landmarks);
    if (side == null) return null;

    final kneeAngle = GeometryUtils.calculateAnglePoints(side.hip, side.knee, side.ankle);
    final torsoLeanDeg = math.atan2(
          (side.shoulder.x - side.hip.x).abs(),
          (side.hip.y - side.shoulder.y).abs(),
        ) *
        (180.0 / math.pi);
    if (!kneeAngle.isFinite || !torsoLeanDeg.isFinite) return null;

    if (_phase == SquatPhase.standing) {
      if (kneeAngle < _descentStartThreshold) {
        _minKneeAngle = kneeAngle;
        _maxTorsoLeanDeg = torsoLeanDeg;
        _phase = kneeAngle < _bottomAngleThreshold ? SquatPhase.bottom : SquatPhase.descending;
      }
      return null;
    }

    _minKneeAngle = math.min(_minKneeAngle, kneeAngle);
    _maxTorsoLeanDeg = math.max(_maxTorsoLeanDeg, torsoLeanDeg);

    if (kneeAngle > _standingAngleThreshold) return _completeRep();
    if (_phase == SquatPhase.descending && kneeAngle < _bottomAngleThreshold) {
      _phase = SquatPhase.bottom;
    } else if (_phase == SquatPhase.bottom && kneeAngle >= _bottomAngleThreshold + 5) {
      _phase = SquatPhase.ascending;
    } else if (_phase == SquatPhase.ascending && kneeAngle < _bottomAngleThreshold) {
      _phase = SquatPhase.bottom;
    }
    return null;
  }

  SquatRepEvent _completeRep() {
    final String? error;
    if (_minKneeAngle >= _bottomAngleThreshold) {
      error = 'Accosciata insufficiente';
    } else if (_maxTorsoLeanDeg > _maxTorsoLeanThreshold) {
      error = 'Busto troppo inclinato in avanti';
    } else {
      error = null;
    }
    final event = SquatRepEvent(
      isValid: error == null,
      minKneeAngle: _minKneeAngle,
      maxTorsoLeanDeg: _maxTorsoLeanDeg,
      estimatedDepthCm: 0,
      errorFeedback: error,
    );
    reset();
    return event;
  }

  _SquatSide? _pickMostConfidentSide(Map<PoseLandmarkType, NormalizedPoint3D> lm) {
    _SquatSide? side(PoseLandmarkType s, PoseLandmarkType h, PoseLandmarkType k, PoseLandmarkType a) {
      final (sp, hp, kp, ap) = (lm[s], lm[h], lm[k], lm[a]);
      if (sp == null || hp == null || kp == null || ap == null) return null;
      if (sp.likelihood < _minLikelihood || hp.likelihood < _minLikelihood || kp.likelihood < _minLikelihood || ap.likelihood < _minLikelihood) return null;
      return (shoulder: sp, hip: hp, knee: kp, ankle: ap, confidence: (sp.likelihood + hp.likelihood + kp.likelihood + ap.likelihood) / 4.0);
    }

    final left = side(PoseLandmarkType.leftShoulder, PoseLandmarkType.leftHip, PoseLandmarkType.leftKnee, PoseLandmarkType.leftAnkle);
    final right = side(PoseLandmarkType.rightShoulder, PoseLandmarkType.rightHip, PoseLandmarkType.rightKnee, PoseLandmarkType.rightAnkle);
    if (left == null) return right;
    if (right == null) return left;
    return left.confidence >= right.confidence ? left : right;
  }
}
