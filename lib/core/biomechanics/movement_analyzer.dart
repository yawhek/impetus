import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

// Punto anatomico 3D normalizzato sui landmark estratti dalla pose estimation.
class NormalizedPoint3D {
  const NormalizedPoint3D({
    required this.x,
    required this.y,
    this.z = 0.0,
    this.likelihood = 1.0,
  });

  final double x;
  final double y;
  final double z;
  final double likelihood;
}

// Rappresentazione astratta di un frame scheletrico timestampato.
class MovementPose {
  const MovementPose({
    required this.landmarks,
    required this.timestamp,
  });

  factory MovementPose.fromMlKit(Pose pose, {DateTime? timestamp}) {
    final mapped = <PoseLandmarkType, NormalizedPoint3D>{
      for (final entry in pose.landmarks.entries)
        entry.key: NormalizedPoint3D(
          x: entry.value.x,
          y: entry.value.y,
          z: entry.value.z,
          likelihood: entry.value.likelihood,
        ),
    };
    return MovementPose(
      landmarks: mapped,
      timestamp: timestamp ?? DateTime.now(),
    );
  }

  final Map<PoseLandmarkType, NormalizedPoint3D> landmarks;
  final DateTime timestamp;
}

// Contratto comune per analizzatori biomeccanici multi-disciplina.
abstract interface class MovementAnalyzer<TEvent> {
  String get disciplineId;
  void reset();
  TEvent? analyze(
    MovementPose pose,
    DateTime now, {
    required double heightCm,
    required double weightKg,
  });
}
