import 'dart:math' as math;

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:impetus/core/biomechanics/movement_analyzer.dart';
import 'package:impetus/core/math/geometry_utils.dart';
import 'package:impetus/features/training/engine/biomechanics_config.dart';
import 'package:impetus/features/training/engine/limb_fsm.dart';

// Evento restituito al rilevamento di un colpo valido
class StrikeEvent {
  StrikeEvent({
    required this.name,
    required this.type,
    required this.impactEnergyJ,
    required this.velocity,
    this.badGuard = false,
    this.torqueError = false,
    this.balanceError = false,
  });

  final String name;
  final String type;
  final double impactEnergyJ;
  final double velocity;

  final bool badGuard;
  final bool torqueError;
  final bool balanceError;
}

class _ArmTracker {
  _ArmTracker(this.fsm);

  final ArmFSM fsm;
  double? prevElbowAngle;
  double? prevWristX;
  double? prevWristY;

  void reset() {
    fsm.reset();
    prevElbowAngle = null;
    prevWristX = null;
    prevWristY = null;
  }
}

class _LegTracker {
  _LegTracker(this.fsm);

  final LegFSM fsm;
  double? prevAnkleX;
  double? prevAnkleY;

  void reset() {
    fsm.reset();
    prevAnkleX = null;
    prevAnkleY = null;
  }
}

// Motore di analisi cinematica per pugni, calci, torsione e postura (WAKO/FEDERKOMBAT)
class BiomechanicsEngine implements MovementAnalyzer<StrikeEvent> {
  BiomechanicsEngine(this.config) {
    _leftArm = _ArmTracker(_createArmFsm());
    _rightArm = _ArmTracker(_createArmFsm());
    _leftLeg = _LegTracker(_createLegFsm());
    _rightLeg = _LegTracker(_createLegFsm());
  }

  ArmFSM _createArmFsm() => ArmFSM(
        guardReturnAngle: config.guardReturnAnglePunch,
        extensionThreshold: config.extensionThreshold,
        minTriggerVelocity: config.minStrikeVelocity,
        safetyTimeoutMs: config.fsmSafetyTimeoutMs,
        hookDxRatio: config.hookDxRatio,
        uppercutDyRatio: config.uppercutDyRatio,
        punchStartDyRatio: config.punchStartDyRatio,
        idleDxRatio: config.idleDxRatio,
        idleDyRatio: config.idleDyRatio,
      );

  LegFSM _createLegFsm() => LegFSM(
        minAnkleVelocity: config.activeAnkleVelMps,
        safetyTimeoutMs: config.fsmSafetyTimeoutMs,
      );

  final BiomechanicsConfig config;

  late final _ArmTracker _leftArm;
  late final _ArmTracker _rightArm;
  late final _LegTracker _leftLeg;
  late final _LegTracker _rightLeg;

  DateTime? _prevAnalysisTime;

  int _southpawFrames = 0;
  bool _isSouthpawStance = false;

  @override
  String get disciplineId => 'kickboxing_wako';

  @override
  void reset() {
    _leftArm.reset();
    _rightArm.reset();
    _leftLeg.reset();
    _rightLeg.reset();
    _prevAnalysisTime = null;
    _southpawFrames = 0;
    _isSouthpawStance = false;
  }

  double _distance2D(NormalizedPoint3D a, NormalizedPoint3D b) {
    final dx = a.x - b.x;
    final dy = a.y - b.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  double _distance3D(NormalizedPoint3D a, NormalizedPoint3D b) {
    final dx = a.x - b.x;
    final dy = a.y - b.y;
    final dz = a.z - b.z;
    return math.sqrt(dx * dx + dy * dy + dz * dz);
  }

  double _estimateTorsoLength(MovementPose pose) {
    final lS = pose.landmarks[PoseLandmarkType.leftShoulder];
    final rS = pose.landmarks[PoseLandmarkType.rightShoulder];
    final lH = pose.landmarks[PoseLandmarkType.leftHip];
    final rH = pose.landmarks[PoseLandmarkType.rightHip];

    if (lS != null && rS != null) {
      if (lH != null && rH != null) {
        final midShoulderY = (lS.y + rS.y) / 2.0;
        final midHipY = (lH.y + rH.y) / 2.0;
        return math.max((midHipY - midShoulderY).abs(), 60);
      }
      return math.max((lS.x - rS.x).abs() * 1.5, 60);
    }
    return 100;
  }

  // Fattore di conversione pixel -> metri usando la caviglia d'appoggio (la più bassa) o il torso come fallback
  double _calculateMetricScale(
    MovementPose pose,
    double torsoLength, {
    required double heightCm,
  }) {
    final nose = pose.landmarks[PoseLandmarkType.nose];
    final lA = pose.landmarks[PoseLandmarkType.leftAnkle];
    final rA = pose.landmarks[PoseLandmarkType.rightAnkle];

    double skeletonHeightPixels;
    if (nose != null && (lA != null || rA != null)) {
      final standingAnkleY = (lA != null && rA != null)
          ? math.max(lA.y, rA.y)
          : (lA?.y ?? rA!.y);
      final verticalSpan = standingAnkleY - nose.y;
      if (verticalSpan > torsoLength * 0.8) {
        skeletonHeightPixels = verticalSpan * 1.15;
      } else {
        skeletonHeightPixels = torsoLength / 0.30;
      }
    } else {
      skeletonHeightPixels = torsoLength / 0.30;
    }

    skeletonHeightPixels = math.max(skeletonHeightPixels, 120);
    final athleteHeightMeters = heightCm / 100.0;
    return athleteHeightMeters / skeletonHeightPixels;
  }

  // Determina la guardia (ortodossa sx avanti vs mancina dx avanti) con isteresi anti-flicker su Z
  bool _isRightLeadStance(MovementPose pose, double torsoLength) {
    final lS = pose.landmarks[PoseLandmarkType.leftShoulder];
    final rS = pose.landmarks[PoseLandmarkType.rightShoulder];
    final lH = pose.landmarks[PoseLandmarkType.leftHip];
    final rH = pose.landmarks[PoseLandmarkType.rightHip];
    if (lS == null || rS == null) return _isSouthpawStance;

    final shoulderDepthDiff = lS.z - rS.z;
    final bool rawSouthpaw;
    if (lH != null && rH != null) {
      final hipDepthDiff = lH.z - rH.z;
      rawSouthpaw = shoulderDepthDiff > (torsoLength * 0.12) &&
          hipDepthDiff > (torsoLength * 0.06);
    } else {
      rawSouthpaw = shoulderDepthDiff > (torsoLength * 0.15);
    }

    if (rawSouthpaw) {
      _southpawFrames = math.min(_southpawFrames + 1, 5);
    } else {
      _southpawFrames = math.max(_southpawFrames - 1, 0);
    }

    if (_southpawFrames >= 3) {
      _isSouthpawStance = true;
    } else if (_southpawFrames == 0) {
      _isSouthpawStance = false;
    }
    return _isSouthpawStance;
  }

  @override
  StrikeEvent? analyze(
    MovementPose pose,
    DateTime now, {
    required double heightCm,
    required double weightKg,
  }) {
    var dt = _prevAnalysisTime == null
        ? 0.05
        : now.difference(_prevAnalysisTime!).inMicroseconds / 1000000.0;
    if (dt <= 0 || dt > 0.2) {
      dt = 0.05;
    }
    _prevAnalysisTime = now;

    final torsoLength = _estimateTorsoLength(pose);
    final metricScale =
        _calculateMetricScale(pose, torsoLength, heightCm: heightCm);
    _isRightLeadStance(pose, torsoLength);

    // Aggiorno sempre entrambi gli automi (gambe e braccia) per non congelare le storie in parallelo
    final kickEvent = _analyzeKicks(
      pose,
      now,
      dt,
      torsoLength,
      metricScale,
      weightKg: weightKg,
    );
    final punchEvent = _analyzePunches(
      pose,
      now,
      dt,
      torsoLength,
      metricScale,
      weightKg: weightKg,
    );
    return kickEvent ?? punchEvent;
  }

  StrikeEvent? _analyzePunches(
    MovementPose pose,
    DateTime now,
    double dt,
    double torsoLength,
    double metricScale, {
    required double weightKg,
  }) {
    final lW = pose.landmarks[PoseLandmarkType.leftWrist];
    final lElbow = pose.landmarks[PoseLandmarkType.leftElbow];
    final lS = pose.landmarks[PoseLandmarkType.leftShoulder];
    final rW = pose.landmarks[PoseLandmarkType.rightWrist];
    final rElbow = pose.landmarks[PoseLandmarkType.rightElbow];
    final rS = pose.landmarks[PoseLandmarkType.rightShoulder];
    final lH = pose.landmarks[PoseLandmarkType.leftHip];
    final rH = pose.landmarks[PoseLandmarkType.rightHip];

    if (lW == null ||
        lElbow == null ||
        lS == null ||
        rW == null ||
        rElbow == null ||
        rS == null) {
      return null;
    }

    final rootX = (lH != null && rH != null)
        ? (lH.x + rH.x) / 2.0
        : (lS.x + rS.x) / 2.0;
    final rootY = (lH != null && rH != null)
        ? (lH.y + rH.y) / 2.0
        : ((lS.y + rS.y) / 2.0 + torsoLength);

    // Aggiorno sempre entrambi gli arti prima del ritorno per preservare le storie parallele
    final leftEvent = _processArm(
      pose: pose,
      now: now,
      dt: dt,
      torsoLength: torsoLength,
      metricScale: metricScale,
      weightKg: weightKg,
      rootX: rootX,
      rootY: rootY,
      shoulder: lS,
      elbow: lElbow,
      wrist: lW,
      tracker: _leftArm,
      isLeft: true,
    );
    final rightEvent = _processArm(
      pose: pose,
      now: now,
      dt: dt,
      torsoLength: torsoLength,
      metricScale: metricScale,
      weightKg: weightKg,
      rootX: rootX,
      rootY: rootY,
      shoulder: rS,
      elbow: rElbow,
      wrist: rW,
      tracker: _rightArm,
      isLeft: false,
    );
    return leftEvent ?? rightEvent;
  }

  StrikeEvent? _processArm({
    required MovementPose pose,
    required DateTime now,
    required double dt,
    required double torsoLength,
    required double metricScale,
    required double weightKg,
    required double rootX,
    required double rootY,
    required NormalizedPoint3D shoulder,
    required NormalizedPoint3D elbow,
    required NormalizedPoint3D wrist,
    required _ArmTracker tracker,
    required bool isLeft,
  }) {
    final elbowAngle = GeometryUtils.calculateAngle3DPoints(
      shoulder,
      elbow,
      wrist,
    );
    final angVel = tracker.prevElbowAngle == null
        ? 0.0
        : (elbowAngle - tracker.prevElbowAngle!) / dt;

    // Coordinate polso relative al bacino per isolare la traslazione del corpo;
    // velocità lineare calcolata su proiezione planare 2D (XY) per evitare l'amplificazione del rumore monoculare su Z
    final relX = wrist.x - rootX;
    final relY = rootY - wrist.y;
    final wristDX =
        tracker.prevWristX == null ? 0.0 : (relX - tracker.prevWristX!).abs();
    final wristDY =
        tracker.prevWristY == null ? 0.0 : (relY - tracker.prevWristY!);

    final distPixels = math.sqrt(wristDX * wristDX + wristDY * wristDY);
    final linearSpeedMps = (distPixels / dt) * metricScale;
    final armReach = _distance3D(wrist, shoulder) / torsoLength;

    tracker.prevElbowAngle = elbowAngle;
    tracker.prevWristX = relX;
    tracker.prevWristY = relY;

    final fired = tracker.fsm.update(
      currentAngle: elbowAngle,
      angularVelocity: angVel,
      linearSpeedMps: linearSpeedMps,
      wristDX: wristDX / torsoLength,
      wristDY: wristDY / torsoLength,
      armReach: armReach,
      now: now,
    );

    if (!fired) return null;

    return _buildPunchEvent(
      pose: pose,
      isLeft: isLeft,
      torsoLength: torsoLength,
      weightKg: weightKg,
      wristDX: tracker.fsm.accumDX,
      wristDY: tracker.fsm.accumDY,
      peakLinearSpeedMps: tracker.fsm.maxLinearSpeedMps,
    );
  }

  StrikeEvent _buildPunchEvent({
    required MovementPose pose,
    required bool isLeft,
    required double torsoLength,
    required double weightKg,
    required double wristDX,
    required double wristDY,
    required double peakLinearSpeedMps,
  }) {
    String strikeTypeKey;
    String strikeDisplayName;

    final isLeadArm = isLeft != _isSouthpawStance;

    // wristDX e wristDY arrivano già normalizzati rispetto a torsoLength dall'ArmFSM
    if (wristDY > config.uppercutDyRatio && wristDY > wristDX * 0.7) {
      strikeTypeKey = 'uppercut';
      strikeDisplayName = 'MONTANTE';
    } else if (wristDX > config.hookDxRatio && wristDX > wristDY * 1.1) {
      strikeTypeKey = 'hook';
      strikeDisplayName = 'GANCIO';
    } else if (isLeadArm) {
      strikeTypeKey = 'jab';
      strikeDisplayName = 'DIRETTO AVANZATO';
    } else {
      strikeTypeKey = 'cross';
      strikeDisplayName = 'DIRETTO POSTERIORE';
    }

    final torque = _calculateTorque(pose, torsoLength);
    final torqueThreshold = switch (strikeTypeKey) {
      'jab' => config.torqueThresholdJab,
      'cross' => config.torqueThresholdCross,
      _ => config.torqueThresholdHook,
    };
    final torqueError = torque < torqueThreshold;

    final badGuard =
        _checkGuardDrop(pose, isLeftStrike: isLeft, torsoLength: torsoLength);
    final balanceError = _checkBalanceLoss(pose, torsoLength: torsoLength);

    // Velocità di picco del polso nel range fisiologico
    final speedMps =
        peakLinearSpeedMps.clamp(0.5, config.maxValidPunchSpeedMps);

    // Massa efficace Winter/Dempster: arto superiore (~4.9%) + accoppiamento tronco in torsione (fino a +2.6%)
    final torqueFactor = (torque / 35.0).clamp(0.0, 1.0);
    final effectiveMassKg = weightKg *
        (config.upperLimbBaseMassRatio +
            (config.torsoCouplingMassRatio * torqueFactor));

    // Energia cinetica traslazionale stimata (1/2 * m_eff * v^2)
    final impactJoules =
        (0.5 * effectiveMassKg * speedMps * speedMps).clamp(0.0, 600.0);

    return StrikeEvent(
      name: strikeDisplayName,
      type: strikeTypeKey,
      impactEnergyJ: impactJoules,
      velocity: speedMps,
      badGuard: badGuard,
      torqueError: torqueError,
      balanceError: balanceError,
    );
  }

  // Rotazione assiale del busto rispetto al bacino (yaw su piano XZ)
  double _calculateTorque(MovementPose pose, double torsoLength) {
    final lS = pose.landmarks[PoseLandmarkType.leftShoulder];
    final rS = pose.landmarks[PoseLandmarkType.rightShoulder];
    final lH = pose.landmarks[PoseLandmarkType.leftHip];
    final rH = pose.landmarks[PoseLandmarkType.rightHip];
    if (lS == null || rS == null || lH == null || rH == null) return 0;

    final shoulderWidthPx = (lS.x - rS.x).abs();
    if (shoulderWidthPx <= torsoLength * 0.20) return 0;

    final shoulderYaw = math.atan2(rS.z - lS.z, rS.x - lS.x);
    final hipYaw = math.atan2(rH.z - lH.z, rH.x - lH.x);
    var diffYaw = (shoulderYaw - hipYaw).abs() * (180.0 / math.pi);
    if (diffYaw > 180.0) diffYaw = 360.0 - diffYaw;
    return diffYaw;
  }

  bool _checkBalanceLoss(MovementPose pose, {required double torsoLength}) {
    final lA = pose.landmarks[PoseLandmarkType.leftAnkle];
    final rA = pose.landmarks[PoseLandmarkType.rightAnkle];
    final lH = pose.landmarks[PoseLandmarkType.leftHip];
    final rH = pose.landmarks[PoseLandmarkType.rightHip];
    final lS = pose.landmarks[PoseLandmarkType.leftShoulder];
    final rS = pose.landmarks[PoseLandmarkType.rightShoulder];
    if (lH == null || rH == null || lS == null || rS == null) {
      return false;
    }
    final shoulderWidth = (lS.x - rS.x).abs();
    final minWidth = math.max(torsoLength * 0.18, 12);
    if (shoulderWidth < minWidth) return false;

    final baseLeft = lA?.x ?? lH.x;
    final baseRight = rA?.x ?? rH.x;
    final midBaseX = (baseLeft + baseRight) / 2.0;
    final midHipX = (lH.x + rH.x) / 2.0;
    final lateralShift = (midHipX - midBaseX).abs();
    return lateralShift > (shoulderWidth * 0.70);
  }

  // Controllo della guardia: distanza relativa tra la mano non impegnata e il viso
  bool _checkGuardDrop(
    MovementPose pose, {
    required bool isLeftStrike,
    required double torsoLength,
  }) {
    final nose = pose.landmarks[PoseLandmarkType.nose];
    final guardWrist = isLeftStrike
        ? pose.landmarks[PoseLandmarkType.rightWrist]
        : pose.landmarks[PoseLandmarkType.leftWrist];

    if (nose != null && guardWrist != null) {
      final safeTorso = math.max(torsoLength, 60);
      final distNose = _distance2D(guardWrist, nose);
      return distNose > (safeTorso * 0.42);
    }
    return false;
  }

  StrikeEvent? _analyzeKicks(
    MovementPose pose,
    DateTime now,
    double dt,
    double torsoLength,
    double metricScale, {
    required double weightKg,
  }) {
    final lA = pose.landmarks[PoseLandmarkType.leftAnkle];
    final lH = pose.landmarks[PoseLandmarkType.leftHip];
    final lS = pose.landmarks[PoseLandmarkType.leftShoulder];
    final lK = pose.landmarks[PoseLandmarkType.leftKnee];

    final rA = pose.landmarks[PoseLandmarkType.rightAnkle];
    final rH = pose.landmarks[PoseLandmarkType.rightHip];
    final rS = pose.landmarks[PoseLandmarkType.rightShoulder];
    final rK = pose.landmarks[PoseLandmarkType.rightKnee];

    if (lH == null ||
        lS == null ||
        lK == null ||
        rH == null ||
        rS == null ||
        rK == null) {
      return null;
    }

    final leftKick = _processLeg(
      pose,
      now,
      dt,
      torsoLength,
      metricScale,
      weightKg,
      lA,
      lH,
      lS,
      lK,
      rA,
      _leftLeg,
      isLeft: true,
    );

    final rightKick = _processLeg(
      pose,
      now,
      dt,
      torsoLength,
      metricScale,
      weightKg,
      rA,
      rH,
      rS,
      rK,
      lA,
      _rightLeg,
      isLeft: false,
    );

    return leftKick ?? rightKick;
  }

  StrikeEvent? _processLeg(
    MovementPose pose,
    DateTime now,
    double dt,
    double torsoLength,
    double metricScale,
    double weightKg,
    NormalizedPoint3D? ankle,
    NormalizedPoint3D hip,
    NormalizedPoint3D shoulder,
    NormalizedPoint3D knee,
    NormalizedPoint3D? otherAnkle,
    _LegTracker tracker, {
    required bool isLeft,
  }) {
    final thighLen = math.max(_distance2D(hip, knee), torsoLength * 0.45);
    final effectiveAnkleX = ankle?.x ?? knee.x;
    final effectiveAnkleY = ankle?.y ?? (knee.y + thighLen);

    // Lunghezza anatomica lungo i due segmenti: resta valida anche su calci orizzontali
    final shinLen = ankle != null ? _distance2D(knee, ankle) : thighLen;
    final legLength = math.max(thighLen + shinLen, torsoLength * 0.9);
    final otherAnkleY = otherAnkle?.y ?? (hip.y + legLength * 0.85);

    // Scarta i saltelli sul posto in cui si sollevano entrambe le gambe insieme
    final differentialElevation = otherAnkleY - effectiveAnkleY;
    final isBouncing = otherAnkle != null &&
        ankle != null &&
        (otherAnkle.y - ankle.y).abs() < (legLength * 0.08);

    final footUp =
        !isBouncing && differentialElevation > (legLength * 0.16);
    final kneeUp = knee.y < (hip.y - torsoLength * 0.12);

    final currentRelX = effectiveAnkleX - hip.x;
    final currentRelY = effectiveAnkleY - hip.y;

    final dx = tracker.prevAnkleX == null ? 0.0 : (currentRelX - tracker.prevAnkleX!);
    final dy = tracker.prevAnkleY == null ? 0.0 : (currentRelY - tracker.prevAnkleY!);
    final vTotPixels = math.sqrt(dx * dx + dy * dy);
    final ankleSpeedMps =
        ((vTotPixels / dt) * metricScale).clamp(0.0, config.maxValidKickSpeedMps);

    tracker.prevAnkleX = currentRelX;
    tracker.prevAnkleY = currentRelY;

    // Se la caviglia esce dall'inquadratura ma il ginocchio è alto, assumo piega chiusa per rilevare la ginocchiata
    final kneeAngle = ankle != null
        ? GeometryUtils.calculateAnglePoints(hip, knee, ankle)
        : (kneeUp ? 85.0 : 135.0);

    final fsm = tracker.fsm;
    final fired = fsm.update(
      footUp: footUp,
      kneeUp: kneeUp,
      kneeAngle: kneeAngle,
      ankleVelocity: ankleSpeedMps,
      now: now,
    );

    if (!fired) return null;

    String kickTypeKey;
    String kickDisplayName;
    final isSagittal = (effectiveAnkleX - hip.x).abs() < (legLength * 0.40);

    if (kneeUp && kneeAngle < 105) {
      kickTypeKey = 'knee';
      kickDisplayName = 'GINOCCHIATA';
    } else if (effectiveAnkleY < shoulder.y &&
        dy > (torsoLength * 0.10) &&
        kneeAngle > 135) {
      kickTypeKey = 'axe';
      kickDisplayName = 'CALCIO AD ASCIA';
    } else if (kneeAngle > 120 && effectiveAnkleY < hip.y && isSagittal) {
      kickTypeKey = 'front';
      kickDisplayName = 'CALCIO FRONTALE';
    } else if (effectiveAnkleY < shoulder.y) {
      kickTypeKey = 'high';
      kickDisplayName = 'CALCIO CIRCOLARE ALTO';
    } else if (effectiveAnkleY < hip.y) {
      kickTypeKey = 'middle';
      kickDisplayName = 'CALCIO CIRCOLARE MEDIO';
    } else {
      kickTypeKey = 'low';
      kickDisplayName = 'CALCIO CIRCOLARE BASSO';
    }

    final badGuard =
        _checkGuardDrop(pose, isLeftStrike: isLeft, torsoLength: torsoLength);
    final balanceError = _checkBalanceLoss(pose, torsoLength: torsoLength);

    // Picco lineare caviglia entro il range valido
    final kickSpeedMps =
        fsm.maxAnkleSpeedMps.clamp(0.5, config.maxValidKickSpeedMps);

    // Massa efficace arto inferiore (~16% massa corporea Winter/Dempster) e fattore di trasferimento stimato
    final kickEffectiveMassKg = weightKg * config.lowerLimbEffectiveMassRatio;
    final totalKickEnergyJoules =
        0.5 * kickEffectiveMassKg * kickSpeedMps * kickSpeedMps;
    final impactJoules =
        (totalKickEnergyJoules * config.kickTransferFactor).clamp(0.0, 800.0);

    return StrikeEvent(
      name: kickDisplayName,
      type: kickTypeKey,
      impactEnergyJ: impactJoules,
      velocity: kickSpeedMps,
      badGuard: badGuard,
      balanceError: balanceError,
    );
  }
}
