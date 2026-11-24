// Punto anatomico 3D normalizzato per frame scheletrici.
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

  final Map<int, NormalizedPoint3D> landmarks;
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
