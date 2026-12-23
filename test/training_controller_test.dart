import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:impetus/features/training/providers/training_controller.dart';

Pose _mlKitPose({
  double lElbowX = 280,
  double lElbowY = 250,
  double lElbowZ = -30,
  double lWristX = 275,
  double lWristY = 185,
  double lWristZ = -80,
}) {
  PoseLandmark lm(PoseLandmarkType t, double x, double y, double z) =>
      PoseLandmark(type: t, x: x, y: y, z: z, likelihood: 0.95);

  return Pose(
    landmarks: {
      PoseLandmarkType.nose: lm(PoseLandmarkType.nose, 240, 100, 0),
      PoseLandmarkType.leftShoulder:
          lm(PoseLandmarkType.leftShoulder, 280, 180, -20),
      PoseLandmarkType.rightShoulder:
          lm(PoseLandmarkType.rightShoulder, 200, 180, 20),
      PoseLandmarkType.leftElbow:
          lm(PoseLandmarkType.leftElbow, lElbowX, lElbowY, lElbowZ),
      PoseLandmarkType.rightElbow:
          lm(PoseLandmarkType.rightElbow, 195, 250, 10),
      PoseLandmarkType.leftWrist:
          lm(PoseLandmarkType.leftWrist, lWristX, lWristY, lWristZ),
      PoseLandmarkType.rightWrist:
          lm(PoseLandmarkType.rightWrist, 215, 150, -10),
      PoseLandmarkType.leftHip: lm(PoseLandmarkType.leftHip, 270, 330, -10),
      PoseLandmarkType.rightHip: lm(PoseLandmarkType.rightHip, 210, 330, 10),
      PoseLandmarkType.leftKnee: lm(PoseLandmarkType.leftKnee, 270, 450, 0),
      PoseLandmarkType.rightKnee: lm(PoseLandmarkType.rightKnee, 210, 450, 0),
      PoseLandmarkType.leftAnkle: lm(PoseLandmarkType.leftAnkle, 270, 560, 0),
      PoseLandmarkType.rightAnkle: lm(PoseLandmarkType.rightAnkle, 210, 560, 0),
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late Box<dynamic> historyBox;
  late Box<dynamic> profileBox;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('impetus_ctrl_test_');
    Hive.init(tempDir.path);
    historyBox = await Hive.openBox<dynamic>('test_history');
    profileBox = await Hive.openBox<dynamic>('test_profile');
  });

  tearDown(() async {
    await historyBox.close();
    await profileBox.close();
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('TrainingController', () {
    test('inizializza stato, configurazione round e blocca start fuori calibrazione',
        () {
      final controller = TrainingController(historyBox, profileBox);
      addTearDown(controller.dispose);

      expect(controller.state.sessionState, TrainingSessionState.calibration);
      controller.updateConfig(work: 180, rest: 45, rounds: 5);
      expect(controller.state.workDuration, 180);
      expect(controller.state.restDuration, 45);
      expect(controller.state.totalRounds, 5);
      expect(controller.state.currentTime, 180);

      controller.startTraining(DateTime(2026, 1, 1, 10));
      expect(controller.state.sessionState, TrainingSessionState.training);
      expect(controller.state.isStarted, isTrue);

      controller.stopSession();
      expect(controller.state.sessionState, TrainingSessionState.finished);

      // Da finished non deve ripartire senza resetToMenu/initSession
      controller.startTraining(DateTime(2026, 1, 1, 10, 1));
      expect(controller.state.sessionState, TrainingSessionState.finished);

      controller.resetToMenu();
      expect(controller.state.sessionState, TrainingSessionState.calibration);
      expect(controller.state.isStarted, isFalse);
    });

    test('rileva colpi su updatePose, attiva hitFlash e salva in historyBox',
        () async {
      final controller = TrainingController(historyBox, profileBox);
      addTearDown(controller.dispose);

      final t0 = DateTime(2026, 1, 1, 10);
      controller.startTraining(t0);

      // Salvataggio su sessione vuota (0 colpi, 0s) non deve sporcare lo storico
      await controller.saveSession();
      expect(historyBox.isEmpty, isTrue);

      for (var i = 0; i < 3; i++) {
        controller.updatePose(
          _mlKitPose(),
          480,
          t0.add(Duration(milliseconds: i * 30)),
        );
      }

      controller.updatePose(
        _mlKitPose(
          lElbowX: 282,
          lElbowY: 215,
          lElbowZ: -70,
          lWristX: 295,
          lWristY: 182,
          lWristZ: -135,
        ),
        480,
        t0.add(const Duration(milliseconds: 90)),
      );
      controller.updatePose(
        _mlKitPose(
          lElbowX: 292,
          lElbowY: 185,
          lElbowZ: -95,
          lWristX: 312,
          lWristY: 180,
          lWristZ: -175,
        ),
        480,
        t0.add(const Duration(milliseconds: 120)),
      );

      expect(controller.state.counters['jab'], 1);
      expect(controller.state.counters['total_hits'], 1);
      expect(controller.state.hitFlash, isTrue);

      final stats = controller.calculateFighterStats();
      expect(stats['power'], greaterThan(0));
      expect(stats['speed'], greaterThan(0));

      await controller.saveSession();
      expect(historyBox.length, 1);

      // Verifica rientro hitFlash dopo 100 ms tramite Timer cancellabile
      await Future<void>.delayed(const Duration(milliseconds: 140));
      expect(controller.state.hitFlash, isFalse);
    });

    test('ignora valori numerici non validi in profileBox e applica fallback',
        () async {
      await profileBox.put('height', 0);
      await profileBox.put('weight', -10);
      final controller = TrainingController(historyBox, profileBox);
      addTearDown(controller.dispose);

      expect(controller.userHeightCm, 175.0);
      expect(controller.userWeightKg, 75.0);

      await profileBox.put('height', double.nan);
      await profileBox.put('weight', 350.0);
      expect(controller.userHeightCm, 175.0);
      expect(controller.userWeightKg, 75.0);
    });

    test(
        'transita a pausa recupero dopo esattamente workDuration secondi (no off-by-one)',
        () async {
      final controller = TrainingController(historyBox, profileBox);
      addTearDown(controller.dispose);

      controller.updateConfig(work: 2, rest: 1, rounds: 2);
      controller.startTraining(DateTime(2026, 1, 1, 10));

      await Future<void>.delayed(const Duration(milliseconds: 1200));
      expect(controller.state.isResting, isFalse);
      expect(controller.state.currentTime, 1);

      await Future<void>.delayed(const Duration(milliseconds: 1050));
      expect(controller.state.isResting, isTrue);
      expect(controller.state.currentTime, 1);
    });
  });
}
