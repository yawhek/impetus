import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:impetus/core/biomechanics/movement_analyzer.dart';
import 'package:impetus/features/training/engine/biomechanics_config.dart';
import 'package:impetus/features/training/engine/biomechanics_engine.dart';

MovementPose _buildPose({
  required DateTime timestamp,
  double scale = 1,
  double lElbowX = 280,
  double lElbowY = 250,
  double lElbowZ = -30,
  double lWristX = 275,
  double lWristY = 185,
  double lWristZ = -80,
  double rElbowX = 195,
  double rElbowY = 250,
  double rElbowZ = 10,
  double rWristX = 215,
  double rWristY = 150,
  double rWristZ = -10,
  double lShoulderZ = -20,
  double rShoulderZ = 20,
  double lHipZ = -10,
  double rHipZ = 10,
  double lKneeY = 450,
  double rKneeY = 450,
  double lAnkleY = 560,
  double rAnkleY = 560,
}) {
  NormalizedPoint3D pt(double x, double y, double z) => NormalizedPoint3D(
        x: x * scale,
        y: y * scale,
        z: z * scale,
      );

  return MovementPose(
    timestamp: timestamp,
    landmarks: {
      PoseLandmarkType.nose: pt(240, 100, 0),
      PoseLandmarkType.leftShoulder: pt(280, 180, lShoulderZ),
      PoseLandmarkType.rightShoulder: pt(200, 180, rShoulderZ),
      PoseLandmarkType.leftElbow: pt(lElbowX, lElbowY, lElbowZ),
      PoseLandmarkType.rightElbow: pt(rElbowX, rElbowY, rElbowZ),
      PoseLandmarkType.leftWrist: pt(lWristX, lWristY, lWristZ),
      PoseLandmarkType.rightWrist: pt(rWristX, rWristY, rWristZ),
      PoseLandmarkType.leftHip: pt(270, 330, lHipZ),
      PoseLandmarkType.rightHip: pt(210, 330, rHipZ),
      PoseLandmarkType.leftKnee: pt(270, lKneeY, 0),
      PoseLandmarkType.rightKnee: pt(210, rKneeY, 0),
      PoseLandmarkType.leftAnkle: pt(270, lAnkleY, 0),
      PoseLandmarkType.rightAnkle: pt(210, rAnkleY, 0),
    },
  );
}

StrikeEvent? _runJabSequence(
  BiomechanicsEngine engine, {
  required double scale,
  required int frameStepMs,
}) {
  final t0 = DateTime(2026, 1, 1, 10);

  // Frame di guardia iniziale (posizione stabile, ortodossa)
  for (var i = 0; i < 3; i++) {
    final ts = t0.add(Duration(milliseconds: i * frameStepMs));
    engine.analyze(
      _buildPose(timestamp: ts, scale: scale),
      ts,
      heightCm: 175,
      weightKg: 75,
    );
  }

  // Frame di estensione verso il bersaglio (dx/dy ridotti per classificare Jab e non Gancio)
  final tExtend = t0.add(Duration(milliseconds: 3 * frameStepMs));
  final midEvent = engine.analyze(
    _buildPose(
      timestamp: tExtend,
      scale: scale,
      lElbowX: 282,
      lElbowY: 215,
      lElbowZ: -70,
      lWristX: 295,
      lWristY: 182,
      lWristZ: -135,
    ),
    tExtend,
    heightCm: 175,
    weightKg: 75,
  );
  if (midEvent != null) return midEvent;

  // Frame di apice (gomito esteso > 142°)
  final tApex = t0.add(Duration(milliseconds: 4 * frameStepMs));
  return engine.analyze(
    _buildPose(
      timestamp: tApex,
      scale: scale,
      lElbowX: 292,
      lElbowY: 185,
      lElbowZ: -95,
      lWristX: 312,
      lWristY: 180,
      lWristZ: -175,
    ),
    tApex,
    heightCm: 175,
    weightKg: 75,
  );
}

void main() {
  group('BiomechanicsEngine', () {
    test('espone disciplineId kickboxing_wako e scarta saltelli rumorosi', () {
      final engine = BiomechanicsEngine(BiomechanicsConfig.pro());
      expect(engine.disciplineId, 'kickboxing_wako');

      final t0 = DateTime(2026, 1, 1, 10);
      for (var i = 0; i < 20; i++) {
        final ts = t0.add(Duration(milliseconds: i * 40));
        final double bounceOffset = i.isEven ? 0 : -35;
        final event = engine.analyze(
          _buildPose(
            timestamp: ts,
            lKneeY: 450 + bounceOffset,
            rKneeY: 450 + bounceOffset,
            lAnkleY: 560 + bounceOffset,
            rAnkleY: 560 + bounceOffset,
          ),
          ts,
          heightCm: 175,
          weightKg: 75,
        );
        expect(event, isNull);
      }
    });

    test(
        'scala velocità ed energia cinetica in proporzione alla rapidità del jab',
        () {
      final slowEngine = BiomechanicsEngine(BiomechanicsConfig.pro());
      final fastEngine = BiomechanicsEngine(BiomechanicsConfig.pro());

      // Sequenza a ritmo controllato (~2.2-3.0 m/s)
      final slowEvent = _runJabSequence(
        slowEngine,
        scale: 1,
        frameStepMs: 50,
      );
      // Sequenza rapida (~7-9 m/s)
      final fastEvent = _runJabSequence(
        fastEngine,
        scale: 1,
        frameStepMs: 15,
      );

      expect(slowEvent, isNotNull);
      expect(fastEvent, isNotNull);
      expect(slowEvent!.velocity, greaterThan(0.5));
      expect(slowEvent.velocity, lessThan(5));
      expect(fastEvent!.velocity, greaterThan(slowEvent.velocity));
      expect(fastEvent.impactEnergyJ, greaterThan(slowEvent.impactEnergyJ));
      // Energia coerente con 1/2 m v^2 anche su colpi lenti
      expect(slowEvent.impactEnergyJ, lessThan(40));
    });

    test('invarianza spaziale tra scala a 1.5 m e scala a 2.5 m', () {
      final nearEngine = BiomechanicsEngine(BiomechanicsConfig.pro());
      final farEngine = BiomechanicsEngine(BiomechanicsConfig.pro());

      // Rapporto di prospettiva ~ 1.5m vs 2.5m (1.5 / 2.5 = 0.6)
      final nearEvent = _runJabSequence(
        nearEngine,
        scale: 1.5,
        frameStepMs: 30,
      );
      final farEvent = _runJabSequence(
        farEngine,
        scale: 0.9,
        frameStepMs: 30,
      );

      expect(nearEvent, isNotNull);
      expect(farEvent, isNotNull);
      expect(nearEvent!.type, farEvent!.type);
      expect(nearEvent.velocity, closeTo(farEvent.velocity, 0.05));
      expect(
        nearEvent.impactEnergyJ,
        closeTo(
          farEvent.impactEnergyJ,
          math.max(1, nearEvent.impactEnergyJ * 0.02),
        ),
      );
    });

    test('isteresi cambio guardia ignora 1 frame rumoroso su Z', () {
      final engine = BiomechanicsEngine(BiomechanicsConfig.pro());
      final t0 = DateTime(2026, 1, 1, 10);

      // Due frame ortodossi + 1 frame rumoroso su Z (non sufficiente a invertire la guardia)
      engine.analyze(
        _buildPose(timestamp: t0),
        t0,
        heightCm: 175,
        weightKg: 75,
      );
      engine.analyze(
        _buildPose(
          timestamp: t0.add(const Duration(milliseconds: 30)),
          lShoulderZ: 30,
          rShoulderZ: -30,
          lHipZ: 20,
          rHipZ: -20,
          lElbowZ: 10,
          lWristZ: -30,
        ),
        t0.add(const Duration(milliseconds: 30)),
        heightCm: 175,
        weightKg: 75,
      );
      engine.analyze(
        _buildPose(timestamp: t0.add(const Duration(milliseconds: 60))),
        t0.add(const Duration(milliseconds: 60)),
        heightCm: 175,
        weightKg: 75,
      );

      final mid = engine.analyze(
        _buildPose(
          timestamp: t0.add(const Duration(milliseconds: 90)),
          lElbowX: 282,
          lElbowY: 215,
          lElbowZ: -70,
          lWristX: 295,
          lWristY: 182,
          lWristZ: -135,
        ),
        t0.add(const Duration(milliseconds: 90)),
        heightCm: 175,
        weightKg: 75,
      );
      final event = mid ??
          engine.analyze(
            _buildPose(
              timestamp: t0.add(const Duration(milliseconds: 120)),
              lElbowX: 292,
              lElbowY: 185,
              lElbowZ: -95,
              lWristX: 312,
              lWristY: 180,
              lWristZ: -175,
            ),
            t0.add(const Duration(milliseconds: 120)),
            heightCm: 175,
            weightKg: 75,
          );

      expect(event, isNotNull);
      expect(event!.type, 'jab');
    });

    test('rileva cross posteriore con segnalazione guardia sinistra bassa', () {
      final engine = BiomechanicsEngine(BiomechanicsConfig.pro());
      final t0 = DateTime(2026, 1, 1, 10);

      for (var i = 0; i < 3; i++) {
        final ts = t0.add(Duration(milliseconds: i * 25));
        engine.analyze(
          _buildPose(
            timestamp: ts,
            lWristX: 290,
            lWristY: 310,
          ),
          ts,
          heightCm: 175,
          weightKg: 75,
        );
      }

      StrikeEvent? fired;
      for (final (ms, ex, ey, ez, wx, wy, wz) in [
        (75, 192.0, 212.0, -45.0, 200.0, 182.0, -90.0),
        (100, 182.0, 185.0, -85.0, 170.0, 180.0, -165.0),
      ]) {
        final ts = t0.add(Duration(milliseconds: ms));
        fired ??= engine.analyze(
          _buildPose(
            timestamp: ts,
            lWristX: 290,
            lWristY: 310,
            rElbowX: ex,
            rElbowY: ey,
            rElbowZ: ez,
            rWristX: wx,
            rWristY: wy,
            rWristZ: wz,
          ),
          ts,
          heightCm: 175,
          weightKg: 75,
        );
      }

      expect(fired, isNotNull);
      expect(fired!.type, 'cross');
      expect(fired.badGuard, isTrue);
    });

    test('rileva calcio frontale con LegFSM e stima energia Winter/Dempster',
        () {
      final engine = BiomechanicsEngine(BiomechanicsConfig.pro());
      final t0 = DateTime(2026, 1, 1, 10);

      for (var i = 0; i < 3; i++) {
        final ts = t0.add(Duration(milliseconds: i * 30));
        engine.analyze(
          _buildPose(timestamp: ts),
          ts,
          heightCm: 175,
          weightKg: 75,
        );
      }

      final tChamber = t0.add(const Duration(milliseconds: 90));
      final chamber = engine.analyze(
        _buildPose(
          timestamp: tChamber,
          rKneeY: 270,
          rAnkleY: 430,
        ),
        tChamber,
        heightCm: 175,
        weightKg: 75,
      );
      expect(chamber, isNull);

      final tApex = t0.add(const Duration(milliseconds: 120));
      final kickEvent = engine.analyze(
        _buildPose(
          timestamp: tApex,
          rKneeY: 280,
          rAnkleY: 265,
        ),
        tApex,
        heightCm: 175,
        weightKg: 75,
      );

      expect(kickEvent, isNotNull);
      expect(kickEvent!.type, 'front');
      expect(kickEvent.impactEnergyJ, greaterThan(0));
    });

    test('rileva gancio con torsione valida vs errore torsione', () {
      final goodTorqueEngine = BiomechanicsEngine(BiomechanicsConfig.pro());
      final t0 = DateTime(2026, 1, 1, 10);

      for (var i = 0; i < 3; i++) {
        final ts = t0.add(Duration(milliseconds: i * 25));
        goodTorqueEngine.analyze(
          _buildPose(
            timestamp: ts,
            lShoulderZ: -55,
            rShoulderZ: 55,
          ),
          ts,
          heightCm: 175,
          weightKg: 75,
        );
      }

      StrikeEvent? hookEvent;
      for (final (ms, ex, ey, ez, wx, wy, wz) in [
        (75, 250.0, 215.0, -30.0, 240.0, 185.0, -75.0),
        (100, 235.0, 195.0, -50.0, 195.0, 185.0, -90.0),
        (125, 220.0, 185.0, -60.0, 155.0, 185.0, -95.0),
      ]) {
        final ts = t0.add(Duration(milliseconds: ms));
        hookEvent ??= goodTorqueEngine.analyze(
          _buildPose(
            timestamp: ts,
            lShoulderZ: -55,
            rShoulderZ: 55,
            lElbowX: ex,
            lElbowY: ey,
            lElbowZ: ez,
            lWristX: wx,
            lWristY: wy,
            lWristZ: wz,
          ),
          ts,
          heightCm: 175,
          weightKg: 75,
        );
      }
      expect(hookEvent, isNotNull);
      expect(hookEvent!.type, 'hook');
      expect(hookEvent.torqueError, isFalse);

      final flatTorqueEngine = BiomechanicsEngine(BiomechanicsConfig.pro());
      for (var i = 0; i < 3; i++) {
        final ts = t0.add(Duration(milliseconds: i * 25));
        flatTorqueEngine.analyze(
          _buildPose(
            timestamp: ts,
            lShoulderZ: 0,
            rShoulderZ: 0,
            lHipZ: 0,
            rHipZ: 0,
          ),
          ts,
          heightCm: 175,
          weightKg: 75,
        );
      }
      StrikeEvent? flatHook;
      for (final (ms, ex, ey, ez, wx, wy, wz) in [
        (75, 250.0, 215.0, -30.0, 240.0, 185.0, -75.0),
        (100, 235.0, 195.0, -50.0, 195.0, 185.0, -90.0),
        (125, 220.0, 185.0, -60.0, 155.0, 185.0, -95.0),
      ]) {
        final ts = t0.add(Duration(milliseconds: ms));
        flatHook ??= flatTorqueEngine.analyze(
          _buildPose(
            timestamp: ts,
            lShoulderZ: 0,
            rShoulderZ: 0,
            lHipZ: 0,
            rHipZ: 0,
            lElbowX: ex,
            lElbowY: ey,
            lElbowZ: ez,
            lWristX: wx,
            lWristY: wy,
            lWristZ: wz,
          ),
          ts,
          heightCm: 175,
          weightKg: 75,
        );
      }
      expect(flatHook, isNotNull);
      expect(flatHook!.type, 'hook');
      expect(flatHook.torqueError, isTrue);
    });

    test('rileva montante con spostamento verticale verso l alto', () {
      final engine = BiomechanicsEngine(BiomechanicsConfig.pro());
      final t0 = DateTime(2026, 1, 1, 10);

      for (var i = 0; i < 3; i++) {
        final ts = t0.add(Duration(milliseconds: i * 25));
        engine.analyze(
          _buildPose(
            timestamp: ts,
            lElbowY: 255,
            lElbowZ: -20,
            lWristX: 280,
            lWristY: 290,
            lWristZ: -85,
          ),
          ts,
          heightCm: 175,
          weightKg: 75,
        );
      }

      StrikeEvent? uppercut;
      for (final (ms, ey, ez, wy, wz) in [
        (75, 260.0, -35.0, 260.0, -95.0),
        (100, 260.0, -40.0, 230.0, -100.0),
        (125, 255.0, -40.0, 200.0, -105.0),
      ]) {
        final ts = t0.add(Duration(milliseconds: ms));
        uppercut ??= engine.analyze(
          _buildPose(
            timestamp: ts,
            lElbowY: ey,
            lElbowZ: ez,
            lWristX: 280,
            lWristY: wy,
            lWristZ: wz,
          ),
          ts,
          heightCm: 175,
          weightKg: 75,
        );
      }
      expect(uppercut, isNotNull);
      expect(uppercut!.type, 'uppercut');
    });

    test('rileva cambio guardia mancina dopo 3 frame su Z e flag balanceError',
        () {
      final engine = BiomechanicsEngine(BiomechanicsConfig.pro());
      final t0 = DateTime(2026, 1, 1, 10);

      for (var i = 0; i < 4; i++) {
        final ts = t0.add(Duration(milliseconds: i * 30));
        engine.analyze(
          _buildPose(
            timestamp: ts,
            lShoulderZ: 30,
            rShoulderZ: -30,
            lHipZ: 20,
            rHipZ: -20,
          ),
          ts,
          heightCm: 175,
          weightKg: 75,
        );
      }

      final tExtend = t0.add(const Duration(milliseconds: 120));
      var event = engine.analyze(
        _buildPose(
          timestamp: tExtend,
          lShoulderZ: 30,
          rShoulderZ: -30,
          lHipZ: 20,
          rHipZ: -20,
          lElbowX: 282,
          lElbowY: 215,
          lElbowZ: -70,
          lWristX: 295,
          lWristY: 182,
          lWristZ: -135,
        ),
        tExtend,
        heightCm: 175,
        weightKg: 75,
      );
      final tApex = t0.add(const Duration(milliseconds: 150));
      event ??= engine.analyze(
        MovementPose(
          timestamp: tApex,
          landmarks: {
            ..._buildPose(
              timestamp: tApex,
              lShoulderZ: 30,
              rShoulderZ: -30,
              lHipZ: 20,
              rHipZ: -20,
              lElbowX: 292,
              lElbowY: 185,
              lElbowZ: -95,
              lWristX: 312,
              lWristY: 180,
              lWristZ: -175,
            ).landmarks,
            // Spostamento laterale della base di appoggio rispetto al bacino (> 70% spalle)
            PoseLandmarkType.leftAnkle:
                const NormalizedPoint3D(x: 180, y: 560),
            PoseLandmarkType.rightAnkle:
                const NormalizedPoint3D(x: 120, y: 560),
          },
        ),
        tApex,
        heightCm: 175,
        weightKg: 75,
      );

      expect(event, isNotNull);
      // In guardia mancina il sinistro diventa colpo posteriore (cross)
      expect(event!.type, 'cross');
      expect(event.balanceError, isTrue);
    });

    test('rileva tutte le altre tecniche di gamba WAKO (low, middle, high, axe, knee)',
        () {
      StrikeEvent? runCustomLegSequence(
        List<({int ms, double ky, double ax, double ay, double kx})> frames,
      ) {
        final engine = BiomechanicsEngine(BiomechanicsConfig.pro());
        final t0 = DateTime(2026, 1, 1, 10);
        for (var i = 0; i < 3; i++) {
          final ts = t0.add(Duration(milliseconds: i * 30));
          engine.analyze(
            _buildPose(timestamp: ts),
            ts,
            heightCm: 175,
            weightKg: 75,
          );
        }
        StrikeEvent? hit;
        for (final f in frames) {
          final ts = t0.add(Duration(milliseconds: f.ms));
          final base = _buildPose(timestamp: ts).landmarks;
          hit ??= engine.analyze(
            MovementPose(
              timestamp: ts,
              landmarks: {
                ...base,
                PoseLandmarkType.rightKnee:
                    NormalizedPoint3D(x: f.kx, y: f.ky),
                PoseLandmarkType.rightAnkle:
                    NormalizedPoint3D(x: f.ax, y: f.ay),
              },
            ),
            ts,
            heightCm: 175,
            weightKg: 75,
          );
        }
        return hit;
      }

      final kneeHit = runCustomLegSequence([
        (ms: 90, kx: 210, ky: 295, ax: 245, ay: 420),
        (ms: 120, kx: 210, ky: 270, ax: 250, ay: 390),
      ]);
      expect(kneeHit?.type, 'knee');

      final lowHit = runCustomLegSequence([
        (ms: 90, kx: 170, ky: 410, ax: 130, ay: 460),
        (ms: 120, kx: 140, ky: 400, ax: 85, ay: 380),
      ]);
      expect(lowHit?.type, 'low');

      final middleHit = runCustomLegSequence([
        (ms: 90, kx: 165, ky: 350, ax: 120, ay: 390),
        (ms: 120, kx: 140, ky: 325, ax: 75, ay: 290),
      ]);
      expect(middleHit?.type, 'middle');

      final highHit = runCustomLegSequence([
        (ms: 90, kx: 160, ky: 300, ax: 115, ay: 260),
        (ms: 120, kx: 135, ky: 250, ax: 80, ay: 160),
      ]);
      expect(highHit?.type, 'high');

      final axeHit = runCustomLegSequence([
        (ms: 90, kx: 210, ky: 240, ax: 205, ay: 110),
        (ms: 120, kx: 210, ky: 265, ax: 205, ay: 165),
      ]);
      expect(axeHit?.type, 'axe');
    });
  });
}
