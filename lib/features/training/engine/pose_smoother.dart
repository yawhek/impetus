import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:impetus/core/math/one_euro_filter.dart';

class _LandmarkTrack {
  _LandmarkTrack({
    required this.x,
    required this.y,
    required this.z,
    required this.lastValid,
  });

  final OneEuroFilter x;
  final OneEuroFilter y;
  final OneEuroFilter z;
  PoseLandmark lastValid;
  int missingFrames = 0;
}

// Filtraggio temporale dei landmark: scarta punti poco affidabili, gestisce brevi occlusioni e applica One Euro Filter
class PoseSmoother {
  final Map<PoseLandmarkType, _LandmarkTrack> _tracks = {};

  static const double _likelihoodThreshold = 0.25;
  static const int _maxMissingFrames = 5;

  static const Set<PoseLandmarkType> _limbLandmarks = {
    PoseLandmarkType.leftWrist,
    PoseLandmarkType.rightWrist,
    PoseLandmarkType.leftIndex,
    PoseLandmarkType.rightIndex,
    PoseLandmarkType.leftThumb,
    PoseLandmarkType.rightThumb,
    PoseLandmarkType.leftPinky,
    PoseLandmarkType.rightPinky,
    PoseLandmarkType.leftElbow,
    PoseLandmarkType.rightElbow,
    PoseLandmarkType.leftAnkle,
    PoseLandmarkType.rightAnkle,
    PoseLandmarkType.leftHeel,
    PoseLandmarkType.rightHeel,
    PoseLandmarkType.leftFootIndex,
    PoseLandmarkType.rightFootIndex,
    PoseLandmarkType.leftKnee,
    PoseLandmarkType.rightKnee,
  };

  OneEuroFilter _createFilterFor(PoseLandmarkType type, {bool isDepth = false}) {
    // Arti e punti distali più reattivi rispetto al tronco; su Z riduco beta per attenuare il rumore di profondità monoculare
    final isLimb = _limbLandmarks.contains(type);

    final baseMinCutoff = isLimb ? 1.2 : 1.0;
    final baseBeta = isLimb ? 0.09 : 0.04;

    return OneEuroFilter(
      minCutoff: isDepth ? baseMinCutoff * 0.7 : baseMinCutoff,
      beta: isDepth ? baseBeta * 0.60 : baseBeta,
    );
  }

  void _handleMissingLandmark(
    PoseLandmarkType type,
    Map<PoseLandmarkType, PoseLandmark> smoothedLandmarks,
  ) {
    final track = _tracks[type];
    if (track == null) return;
    track.missingFrames++;
    // Mantiene esattamente fino a _maxMissingFrames (5) frame mancanti o a bassa confidenza
    if (track.missingFrames <= _maxMissingFrames) {
      smoothedLandmarks[type] = track.lastValid;
    } else {
      _tracks.remove(type);
    }
  }

  Pose smooth(Pose newPose, [DateTime? timestamp]) {
    final smoothedLandmarks = <PoseLandmarkType, PoseLandmark>{};
    final nowSeconds =
        (timestamp ?? DateTime.now()).microsecondsSinceEpoch / 1000000.0;

    // Gestisce eventuali occlusioni di landmark scomparsi dal frame corrente
    for (final type in _tracks.keys.toList()) {
      if (!newPose.landmarks.containsKey(type)) {
        _handleMissingLandmark(type, smoothedLandmarks);
      }
    }

    newPose.landmarks.forEach((type, point) {
      if (point.likelihood < _likelihoodThreshold) {
        _handleMissingLandmark(type, smoothedLandmarks);
        return;
      }

      final existing = _tracks[type];
      if (existing == null) {
        final fx = _createFilterFor(type)..filter(point.x, nowSeconds);
        final fy = _createFilterFor(type)..filter(point.y, nowSeconds);
        final fz = _createFilterFor(type, isDepth: true)
          ..filter(point.z, nowSeconds);
        _tracks[type] = _LandmarkTrack(
          x: fx,
          y: fy,
          z: fz,
          lastValid: point,
        );
        smoothedLandmarks[type] = point;
      } else {
        existing.missingFrames = 0;
        final smoothed = PoseLandmark(
          type: type,
          x: existing.x.filter(point.x, nowSeconds),
          y: existing.y.filter(point.y, nowSeconds),
          z: existing.z.filter(point.z, nowSeconds),
          likelihood: point.likelihood,
        );
        existing.lastValid = smoothed;
        smoothedLandmarks[type] = smoothed;
      }
    });

    return Pose(landmarks: smoothedLandmarks);
  }

  void reset() {
    _tracks.clear();
  }
}
