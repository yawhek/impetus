// Soglie e parametri antropometrici di configurazione per il motore biomeccanico
class BiomechanicsConfig {
  const BiomechanicsConfig({
    required this.minFrameDelayMs,
    required this.comboResetMs,
    required this.minStrikeVelocity,
    required this.activeAnkleVelMps,
    required this.extensionThreshold,
    required this.hookDxRatio,
    required this.uppercutDyRatio,
    required this.punchStartDyRatio,
    required this.idleDxRatio,
    required this.idleDyRatio,
    required this.upperLimbBaseMassRatio,
    required this.torsoCouplingMassRatio,
    required this.lowerLimbEffectiveMassRatio,
    required this.kickTransferFactor,
    required this.maxValidPunchSpeedMps,
    required this.maxValidKickSpeedMps,
    required this.torqueThresholdJab,
    required this.torqueThresholdCross,
    required this.torqueThresholdHook,
    required this.calibrationFramesRequired,
    required this.minShoulderWidthRatio,
    required this.guardReturnAnglePunch,
    required this.fsmSafetyTimeoutMs,
  });

  factory BiomechanicsConfig.pro() {
    return const BiomechanicsConfig(
      minFrameDelayMs: 16,
      comboResetMs: 1200,
      minStrikeVelocity: 240,
      activeAnkleVelMps: 3.2,
      extensionThreshold: 142,
      hookDxRatio: 0.35,
      uppercutDyRatio: 0.24,
      punchStartDyRatio: 0.06,
      idleDxRatio: 0.16,
      idleDyRatio: 0.12,
      upperLimbBaseMassRatio: 0.049,
      torsoCouplingMassRatio: 0.026,
      lowerLimbEffectiveMassRatio: 0.16,
      kickTransferFactor: 0.35,
      maxValidPunchSpeedMps: 18,
      maxValidKickSpeedMps: 22,
      torqueThresholdJab: 12,
      torqueThresholdCross: 18,
      torqueThresholdHook: 18,
      calibrationFramesRequired: 15,
      minShoulderWidthRatio: 0.11,
      guardReturnAnglePunch: 125,
      fsmSafetyTimeoutMs: 300,
    );
  }

  final int minFrameDelayMs;
  final int comboResetMs;

  final double minStrikeVelocity;
  final double activeAnkleVelMps;

  final double extensionThreshold;
  final double hookDxRatio;
  final double uppercutDyRatio;
  final double punchStartDyRatio;
  final double idleDxRatio;
  final double idleDyRatio;

  // Parametri antropometrici (tabelle Winter/Dempster) e limiti fisici anti-rumore
  final double upperLimbBaseMassRatio;
  final double torsoCouplingMassRatio;
  final double lowerLimbEffectiveMassRatio;
  final double kickTransferFactor;
  final double maxValidPunchSpeedMps;
  final double maxValidKickSpeedMps;

  final double torqueThresholdJab;
  final double torqueThresholdCross;
  final double torqueThresholdHook;

  final int calibrationFramesRequired;
  final double minShoulderWidthRatio;

  final double guardReturnAnglePunch;
  final int fsmSafetyTimeoutMs;

  static const int colorReadyValue = 0xFF00FFE0;
  static const int colorCriticalValue = 0xFFFF0055;
  static const int colorWarningValue = 0xFFFFB800;
  static const int colorCalibrationValue = 0xFF9000FF;
}
