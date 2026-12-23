import 'dart:math' as math;

enum ArmPhase { guard, extending, apex, retracting }

enum LegPhase { planted, chambering, apex, landing }

// Macchina a stati per il tracciamento dei colpi di braccio (diretto, gancio, montante)
class ArmFSM {
  ArmFSM({
    required this.guardReturnAngle,
    required this.extensionThreshold,
    required this.minTriggerVelocity,
    required this.safetyTimeoutMs,
    this.hookDxRatio = 0.35,
    this.uppercutDyRatio = 0.24,
    this.punchStartDyRatio = 0.06,
    this.idleDxRatio = 0.16,
    this.idleDyRatio = 0.12,
  });

  final double guardReturnAngle;
  final double extensionThreshold;
  final double minTriggerVelocity;
  final int safetyTimeoutMs;
  final double hookDxRatio;
  final double uppercutDyRatio;
  final double punchStartDyRatio;
  final double idleDxRatio;
  final double idleDyRatio;

  ArmPhase _phase = ArmPhase.guard;
  ArmPhase get phase => _phase;

  DateTime _phaseEnteredAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastStrikeAt = DateTime.fromMillisecondsSinceEpoch(0);

  double _maxAngularVelocity = 0;
  double _maxLinearSpeedMps = 0;
  double _accumDX = 0;
  double _accumDY = 0;
  bool _rearmed = true;

  double get maxAngularVelocity => _maxAngularVelocity;
  double get maxLinearSpeedMps => _maxLinearSpeedMps;
  double get accumDX => _accumDX;
  double get accumDY => _accumDY;

  /// Aggiorna la FSM del braccio. [wristDX] e [wristDY] devono essere normalizzati su torsoLength.
  bool update({
    required double currentAngle,
    required double angularVelocity,
    required double linearSpeedMps,
    required double wristDX,
    required double wristDY,
    required double armReach,
    required DateTime now,
  }) {
    switch (_phase) {
      case ArmPhase.guard:
        if (!_rearmed &&
            currentAngle < guardReturnAngle &&
            armReach < 0.65) {
          _rearmed = true;
        }

        final isAngleTrigger = angularVelocity > minTriggerVelocity;
        final isUppercutTrigger =
            wristDY > punchStartDyRatio && currentAngle < 130;
        final isReachTrigger = _rearmed &&
            armReach > 0.65 &&
            angularVelocity > (minTriggerVelocity * 0.4);

        if (isAngleTrigger || isUppercutTrigger || isReachTrigger) {
          _phase = ArmPhase.extending;
          _phaseEnteredAt = now;
          _maxAngularVelocity = math.max<double>(0, angularVelocity);
          _maxLinearSpeedMps = math.max<double>(0, linearSpeedMps);
          _accumDX = wristDX > 0 ? wristDX : 0;
          _accumDY = wristDY > 0 ? wristDY : 0;
        }
        return false;

      case ArmPhase.extending:
        if (now.difference(_phaseEnteredAt).inMilliseconds > safetyTimeoutMs) {
          _resetToGuard(now, rearmed: currentAngle < guardReturnAngle);
          return false;
        }

        if (angularVelocity > _maxAngularVelocity) {
          _maxAngularVelocity = angularVelocity;
        }
        if (linearSpeedMps > _maxLinearSpeedMps) {
          _maxLinearSpeedMps = linearSpeedMps;
        }
        if (wristDX > 0) _accumDX += wristDX;
        if (wristDY > 0) _accumDY += wristDY;

        final isFullExtension = currentAngle > extensionThreshold;
        final isHookApex = _accumDX > hookDxRatio && currentAngle > 75;
        final isUppercutApex = _accumDY > uppercutDyRatio &&
            currentAngle > 65 &&
            currentAngle < 135;
        final isReachApex = _rearmed && armReach > 0.85;

        if (isFullExtension || isHookApex || isUppercutApex || isReachApex) {
          _phase = ArmPhase.apex;
          _phaseEnteredAt = now;
          _lastStrikeAt = now;
          _rearmed = false;
          return true;
        }

        if (currentAngle < guardReturnAngle &&
            _accumDY < idleDyRatio &&
            _accumDX < idleDxRatio) {
          _resetToGuard(now, rearmed: true);
        }
        return false;

      case ArmPhase.apex:
        _phase = ArmPhase.retracting;
        _phaseEnteredAt = now;
        return false;

      case ArmPhase.retracting:
        if (currentAngle < guardReturnAngle && armReach < 0.65) {
          _resetToGuard(now, rearmed: true);
          return false;
        }
        // Evita il doppio conteggio se il braccio resta fermo esteso dopo lo scatto
        if (now.difference(_phaseEnteredAt).inMilliseconds > safetyTimeoutMs &&
            (currentAngle < extensionThreshold - 12 || armReach < 0.72) &&
            now.difference(_lastStrikeAt).inMilliseconds > safetyTimeoutMs) {
          _resetToGuard(now, rearmed: false);
        }
        return false;
    }
  }

  void _resetToGuard(DateTime now, {required bool rearmed}) {
    _phase = ArmPhase.guard;
    _phaseEnteredAt = now;
    _maxAngularVelocity = 0;
    _maxLinearSpeedMps = 0;
    _accumDX = 0;
    _accumDY = 0;
    _rearmed = rearmed;
  }

  void reset() {
    _lastStrikeAt = DateTime.fromMillisecondsSinceEpoch(0);
    _resetToGuard(DateTime.fromMillisecondsSinceEpoch(0), rearmed: true);
  }
}

// Macchina a stati per i colpi di gamba (calci e ginocchiate)
class LegFSM {
  LegFSM({
    required this.minAnkleVelocity,
    required this.safetyTimeoutMs,
  });

  final double minAnkleVelocity;
  final int safetyTimeoutMs;

  LegPhase _phase = LegPhase.planted;
  LegPhase get phase => _phase;

  DateTime _phaseEnteredAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastStrikeAt = DateTime.fromMillisecondsSinceEpoch(0);

  double _maxAnkleSpeedMps = 0;
  bool _rearmed = true;

  double get maxAnkleSpeedMps => _maxAnkleSpeedMps;

  bool update({
    required bool footUp,
    required bool kneeUp,
    required double kneeAngle,
    required double ankleVelocity,
    required DateTime now,
  }) {
    switch (_phase) {
      case LegPhase.planted:
        if (!_rearmed && !footUp && !kneeUp) {
          _rearmed = true;
        }
        if (_rearmed &&
            (footUp || kneeUp) &&
            ankleVelocity > minAnkleVelocity) {
          _phase = LegPhase.chambering;
          _phaseEnteredAt = now;
          _maxAnkleSpeedMps = math.max<double>(0, ankleVelocity);
        }
        return false;

      case LegPhase.chambering:
        if ((!footUp && !kneeUp) ||
            now.difference(_phaseEnteredAt).inMilliseconds > safetyTimeoutMs) {
          _resetToPlanted(now, rearmed: !footUp && !kneeUp);
          return false;
        }
        if (ankleVelocity > _maxAnkleSpeedMps) {
          _maxAnkleSpeedMps = ankleVelocity;
        }
        final isKneeStrike = kneeUp && kneeAngle < 105;
        final isExtendedKick = (footUp || kneeUp) && kneeAngle > 110;
        final isFastLowKick =
            footUp && ankleVelocity > (minAnkleVelocity * 1.1);

        if (isKneeStrike || isExtendedKick || isFastLowKick) {
          _phase = LegPhase.apex;
          _phaseEnteredAt = now;
          _lastStrikeAt = now;
          _rearmed = false;
          return true;
        }
        return false;

      case LegPhase.apex:
        _phase = LegPhase.landing;
        _phaseEnteredAt = now;
        return false;

      case LegPhase.landing:
        if (!footUp && !kneeUp) {
          _resetToPlanted(now, rearmed: true);
          return false;
        }
        final stillHoldingStrike =
            (footUp && kneeAngle > 110) || (kneeUp && kneeAngle < 105);
        // Blocco riarmo anti-doppio conteggio finché il piede non rientra a terra
        if (!stillHoldingStrike &&
            now.difference(_phaseEnteredAt).inMilliseconds > safetyTimeoutMs &&
            now.difference(_lastStrikeAt).inMilliseconds > safetyTimeoutMs) {
          _resetToPlanted(now, rearmed: false);
        }
        return false;
    }
  }

  void _resetToPlanted(DateTime now, {required bool rearmed}) {
    _phase = LegPhase.planted;
    _phaseEnteredAt = now;
    _maxAnkleSpeedMps = 0;
    _rearmed = rearmed;
  }

  void reset() {
    _lastStrikeAt = DateTime.fromMillisecondsSinceEpoch(0);
    _resetToPlanted(DateTime.fromMillisecondsSinceEpoch(0), rearmed: true);
  }
}
