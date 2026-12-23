import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:impetus/core/biomechanics/movement_analyzer.dart';
import 'package:impetus/core/globals.dart';
import 'package:impetus/core/services/sync_service.dart';
import 'package:impetus/features/training/engine/biomechanics_config.dart';
import 'package:impetus/features/training/engine/biomechanics_engine.dart';

enum TrainingSessionState {
  calibration,
  training,
  finished,
}

class TrainingState {
  TrainingState({
    required this.sessionState,
    this.mainFeedback = 'IN ATTESA',
    this.secondaryFeedback = 'Posizionati al centro',
    this.skeletonColorValue = BiomechanicsConfig.colorReadyValue,
    this.hitFlash = false,
    this.counters = const {},
    this.currentTime = 120,
    this.currentRound = 1,
    this.isResting = false,
    this.lastStrikeEnergyJ = 0.0,
    this.impactHistory = const [],
    this.velocityHistory = const [],
    this.workDuration = 120,
    this.restDuration = 60,
    this.totalRounds = 3,
  });

  final TrainingSessionState sessionState;
  final String mainFeedback;
  final String secondaryFeedback;
  final int skeletonColorValue;
  final bool hitFlash;

  final Map<String, int> counters;

  final int currentTime;
  final int currentRound;
  final bool isResting;

  final double lastStrikeEnergyJ;
  final List<double> impactHistory;
  final List<double> velocityHistory;

  final int workDuration;
  final int restDuration;
  final int totalRounds;

  bool get isStarted => sessionState != TrainingSessionState.calibration;

  double get averageImpact => impactHistory.isEmpty
      ? 0.0
      : impactHistory.reduce((a, b) => a + b) / impactHistory.length;

  double get averageVelocity => velocityHistory.isEmpty
      ? 0.0
      : velocityHistory.reduce((a, b) => a + b) / velocityHistory.length;

  TrainingState copyWith({
    TrainingSessionState? sessionState,
    String? mainFeedback,
    String? secondaryFeedback,
    int? skeletonColorValue,
    bool? hitFlash,
    Map<String, int>? counters,
    int? currentTime,
    int? currentRound,
    bool? isResting,
    double? lastStrikeEnergyJ,
    List<double>? impactHistory,
    List<double>? velocityHistory,
    int? workDuration,
    int? restDuration,
    int? totalRounds,
  }) {
    return TrainingState(
      sessionState: sessionState ?? this.sessionState,
      mainFeedback: mainFeedback ?? this.mainFeedback,
      secondaryFeedback: secondaryFeedback ?? this.secondaryFeedback,
      skeletonColorValue: skeletonColorValue ?? this.skeletonColorValue,
      hitFlash: hitFlash ?? this.hitFlash,
      counters: counters ?? this.counters,
      currentTime: currentTime ?? this.currentTime,
      currentRound: currentRound ?? this.currentRound,
      isResting: isResting ?? this.isResting,
      lastStrikeEnergyJ: lastStrikeEnergyJ ?? this.lastStrikeEnergyJ,
      impactHistory: impactHistory ?? this.impactHistory,
      velocityHistory: velocityHistory ?? this.velocityHistory,
      workDuration: workDuration ?? this.workDuration,
      restDuration: restDuration ?? this.restDuration,
      totalRounds: totalRounds ?? this.totalRounds,
    );
  }
}

final trainingControllerProvider =
    StateNotifierProvider<TrainingController, TrainingState>((ref) {
  return TrainingController(
    ref.read(historyBoxProvider),
    ref.read(profileBoxProvider),
  );
});

class TrainingController extends StateNotifier<TrainingState> {
  TrainingController(this.historyBox, [this.profileBox])
      : super(TrainingState(
          sessionState: TrainingSessionState.calibration,
        )) {
    _initEngine();
  }

  final Box<dynamic> historyBox;
  final Box<dynamic>? profileBox;
  final BiomechanicsConfig _config = BiomechanicsConfig.pro();
  late MovementAnalyzer<StrikeEvent> _analyzer;

  Timer? _roundTimer;
  Timer? _hitFlashTimer;

  int _calibrationFrames = 0;
  int _comboCount = 0;
  int _totalWorkoutSeconds = 0;
  int _lastSuggestionSecond = 0;
  DateTime _lastHitTime = DateTime.fromMillisecondsSinceEpoch(0);
  final List<String> _hitBuffer = [];

  static const List<String> _suggestedCombos = [
    'PROVA: Diretto + Circolare Basso',
    'PROVA: Diretto + Montante',
    'PROVA: 1-2 + Calcio Medio',
    'PROVA: Gancio + Circolare Basso',
    'PROVA: Calcio Frontale + Diretto',
    'PROVA: Montante + Ginocchiata',
    'PROVA: Diretto + Calcio Circolare Alto',
    'PROVA: Gancio + Circolare Medio',
  ];
  int _comboSuggestionIndex = 0;

  int get minFrameDelayMs => _config.minFrameDelayMs;
  double get userHeightCm => _getUserHeight();
  double get userWeightKg => _getUserWeight();

  @override
  void dispose() {
    _roundTimer?.cancel();
    _hitFlashTimer?.cancel();
    super.dispose();
  }

  double _readProfileMetric({
    required String key,
    required double minExclusive,
    required double maxExclusive,
    required double fallback,
  }) {
    if (profileBox != null && profileBox!.isOpen) {
      final dynamic val = profileBox!.get(key);
      final double? parsed = switch (val) {
        num() => val.toDouble(),
        String() => double.tryParse(val.replaceAll(',', '.')),
        _ => null,
      };
      if (parsed != null &&
          parsed.isFinite &&
          parsed > minExclusive &&
          parsed < maxExclusive) {
        return parsed;
      }
    }
    return fallback;
  }

  double _getUserHeight() => _readProfileMetric(
        key: 'height',
        minExclusive: 50,
        maxExclusive: 250,
        fallback: _overrideHeightCm ?? 175.0,
      );

  double _getUserWeight() => _readProfileMetric(
        key: 'weight',
        minExclusive: 30,
        maxExclusive: 200,
        fallback: _overrideWeightKg ?? 75.0,
      );

  double? _overrideHeightCm;
  double? _overrideWeightKg;

  void _initEngine() {
    _analyzer = BiomechanicsEngine(_config);
  }

  Future<void> updateAthleteProfile({
    required double heightCm,
    required double weightKg,
  }) async {
    final safeHeight = heightCm.clamp(140.0, 220.0);
    final safeWeight = weightKg.clamp(40.0, 150.0);
    _overrideHeightCm = safeHeight;
    _overrideWeightKg = safeWeight;

    if (profileBox != null && profileBox!.isOpen) {
      await profileBox!.put('height', safeHeight);
      await profileBox!.put('weight', safeWeight);
      await profileBox!.flush();
      try {
        await SyncService.syncUserProfile(profileBox!);
      } catch (e) {
        debugPrint('Sincronizzazione profilo rimandata: $e');
      }
    }
  }

  void initSession() {
    _roundTimer?.cancel();
    _hitFlashTimer?.cancel();
    _initEngine();
    _calibrationFrames = 0;
    _comboCount = 0;
    _totalWorkoutSeconds = 0;
    _lastSuggestionSecond = 0;
    _comboSuggestionIndex = 0;
    _lastHitTime = DateTime.fromMillisecondsSinceEpoch(0);
    _hitBuffer.clear();

    state = state.copyWith(
      sessionState: TrainingSessionState.calibration,
      mainFeedback: 'IN ATTESA',
      secondaryFeedback: 'Posizionati al centro',
      skeletonColorValue: BiomechanicsConfig.colorReadyValue,
      hitFlash: false,
      currentTime: state.workDuration,
      currentRound: 1,
      isResting: false,
      lastStrikeEnergyJ: 0,
      counters: {
        'jab': 0,
        'cross': 0,
        'hook': 0,
        'uppercut': 0,
        'low': 0,
        'middle': 0,
        'high': 0,
        'front': 0,
        'axe': 0,
        'knee': 0,
        'total_hits': 0,
        'bad_guard': 0,
        'balance_loss': 0,
        'torque_errors': 0,
      },
      impactHistory: [],
      velocityHistory: [],
    );
  }

  void startTraining([DateTime? now]) {
    if (state.sessionState == TrainingSessionState.calibration) {
      _lastHitTime = now ?? DateTime.now();
      _lastSuggestionSecond = 0;
      _comboSuggestionIndex = 0;
      state = state.copyWith(
        sessionState: TrainingSessionState.training,
        mainFeedback: 'COMBATTI!',
        secondaryFeedback: 'Alterna pugni e calci!',
        skeletonColorValue: BiomechanicsConfig.colorReadyValue,
      );
      HapticFeedback.heavyImpact();
      _startTimer();
    }
  }

  void pauseForBackground() {
    _roundTimer?.cancel();
  }

  void resumeFromBackground() {
    if (state.sessionState == TrainingSessionState.training) {
      _startTimer();
    }
  }

  void updateConfig({int? work, int? rest, int? rounds}) {
    state = state.copyWith(
      workDuration: work,
      restDuration: rest,
      totalRounds: rounds,
      currentTime: work ?? state.workDuration,
    );
  }

  void stopSession() {
    _roundTimer?.cancel();
    state = state.copyWith(sessionState: TrainingSessionState.finished);
  }

  void resetToMenu() => initSession();

  void updatePose(Pose pose, double width, [DateTime? frameTimestamp]) {
    if (state.sessionState == TrainingSessionState.calibration) {
      _runCalibration(pose, width);
    } else if (state.sessionState == TrainingSessionState.training &&
        !state.isResting) {
      final now = frameTimestamp ?? DateTime.now();
      final event = _analyzer.analyze(
        MovementPose.fromMlKit(pose, timestamp: now),
        now,
        heightCm: userHeightCm,
        weightKg: userWeightKg,
      );
      if (event != null) {
        _registerHit(event, now);
      }
    }
  }

  void _runCalibration(Pose pose, double width) {
    final nose = pose.landmarks[PoseLandmarkType.nose];
    final lW = pose.landmarks[PoseLandmarkType.leftWrist];
    final rW = pose.landmarks[PoseLandmarkType.rightWrist];
    final lS = pose.landmarks[PoseLandmarkType.leftShoulder];
    final rS = pose.landmarks[PoseLandmarkType.rightShoulder];

    if (nose == null || lW == null || rW == null || lS == null || rS == null) {
      if (state.mainFeedback != 'VISO NON VISIBILE') {
        state = state.copyWith(
          mainFeedback: 'VISO NON VISIBILE',
          skeletonColorValue: BiomechanicsConfig.colorCriticalValue,
        );
      }
      _calibrationFrames = 0;
      return;
    }

    final safeWidth = width > 0 ? width : 480.0;
    final shoulderWidthRatio = (lS.x - rS.x).abs() / safeWidth;
    if (shoulderWidthRatio < _config.minShoulderWidthRatio) {
      if (state.mainFeedback != 'AVVICINATI') {
        state = state.copyWith(
          mainFeedback: 'AVVICINATI',
          secondaryFeedback: 'Troppo lontano dalla camera',
          skeletonColorValue: BiomechanicsConfig.colorWarningValue,
        );
      }
      _calibrationFrames = 0;
      return;
    }

    final guardUp = lW.y < lS.y && rW.y < rS.y;
    if (guardUp) {
      _calibrationFrames++;
      if (_calibrationFrames < 10) {
        if (state.mainFeedback != 'MANTIENI LA POSIZIONE...') {
          state = state.copyWith(
            mainFeedback: 'MANTIENI LA POSIZIONE...',
            skeletonColorValue: BiomechanicsConfig.colorCalibrationValue,
          );
        }
      } else if (_calibrationFrames < _config.calibrationFramesRequired) {
        if (state.mainFeedback != 'PREPARATI') {
          state = state.copyWith(
            mainFeedback: 'PREPARATI',
            secondaryFeedback: '3... 2... 1...',
            skeletonColorValue: BiomechanicsConfig.colorWarningValue,
          );
        }
      } else {
        if (state.mainFeedback != 'PRONTO') {
          state = state.copyWith(
            mainFeedback: 'PRONTO',
            secondaryFeedback: 'Premi INIZIA ROUND per iniziare',
            skeletonColorValue: BiomechanicsConfig.colorCalibrationValue,
          );
        }
      }
    } else {
      if (state.mainFeedback != 'METTITI IN GUARDIA') {
        state = state.copyWith(
          mainFeedback: 'METTITI IN GUARDIA',
          secondaryFeedback: 'Mani alte e gambe pronte (pugni e calci)',
          skeletonColorValue: BiomechanicsConfig.colorCriticalValue,
        );
      }
      _calibrationFrames = 0;
    }
  }

  void _startTimer() {
    _roundTimer?.cancel();
    _roundTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (!state.isResting) {
        _totalWorkoutSeconds++;

        final secondsSinceHit =
            DateTime.now().difference(_lastHitTime).inSeconds;
        if (state.isStarted &&
            secondsSinceHit >= 3 &&
            secondsSinceHit - _lastSuggestionSecond >= 3) {
          _lastSuggestionSecond = secondsSinceHit;
          final nextSuggestion =
              _suggestedCombos[_comboSuggestionIndex % _suggestedCombos.length];
          _comboSuggestionIndex++;
          state = state.copyWith(secondaryFeedback: nextSuggestion);
        }
      }
      if (state.currentTime > 1) {
        state = state.copyWith(currentTime: state.currentTime - 1);
      } else {
        _switchPhase();
      }
    });
  }

  void _switchPhase() {
    // Terminato l'ultimo round (in lavoro o recupero) la sessione si conclude direttamente
    if (state.currentRound >= state.totalRounds) {
      stopSession();
      return;
    }
    if (state.isResting) {
      state = state.copyWith(
        isResting: false,
        currentTime: state.workDuration,
        currentRound: state.currentRound + 1,
        mainFeedback: 'ROUND ${state.currentRound + 1}',
      );
    } else {
      state = state.copyWith(
        isResting: true,
        currentTime: state.restDuration,
        mainFeedback: 'PAUSA RECUPERO',
      );
    }
  }

  void _registerHit(StrikeEvent event, DateTime now) {
    final updatedCounters = Map<String, int>.from(state.counters);
    updatedCounters[event.type] = (updatedCounters[event.type] ?? 0) + 1;
    updatedCounters['total_hits'] = (updatedCounters['total_hits'] ?? 0) + 1;
    if (event.badGuard) {
      updatedCounters['bad_guard'] = (updatedCounters['bad_guard'] ?? 0) + 1;
    }
    if (event.torqueError) {
      updatedCounters['torque_errors'] =
          (updatedCounters['torque_errors'] ?? 0) + 1;
    }
    if (event.balanceError) {
      updatedCounters['balance_loss'] =
          (updatedCounters['balance_loss'] ?? 0) + 1;
    }

    if (now.difference(_lastHitTime).inMilliseconds <=
        _config.comboResetMs) {
      _comboCount++;
      _hitBuffer.add(event.name);
      if (_hitBuffer.length > 3) {
        _hitBuffer.removeAt(0);
      }
    } else {
      _comboCount = 1;
      _hitBuffer
        ..clear()
        ..add(event.name);
    }
    _lastHitTime = now;
    _lastSuggestionSecond = 0;

    final feedbackSub = _comboCount >= 2
        ? 'COMBO x$_comboCount • ${_hitBuffer.join(' + ')}'
        : '${event.velocity.toStringAsFixed(1)} m/s • ${event.impactEnergyJ.toStringAsFixed(0)} J';

    state = state.copyWith(
      counters: updatedCounters,
      lastStrikeEnergyJ: event.impactEnergyJ,
      mainFeedback: event.name,
      secondaryFeedback: feedbackSub,
      hitFlash: true,
      impactHistory: [...state.impactHistory, event.impactEnergyJ],
      velocityHistory: [...state.velocityHistory, event.velocity],
    );

    HapticFeedback.lightImpact();
    _hitFlashTimer?.cancel();
    _hitFlashTimer = Timer(const Duration(milliseconds: 100), () {
      if (mounted) {
        state = state.copyWith(hitFlash: false);
      }
    });
  }

  Map<String, int> calculateFighterStats() {
    final counters = state.counters;
    final totalHits = counters['total_hits'] ?? 0;

    if (totalHits == 0) {
      return {
        'power': 0,
        'speed': 0,
        'technique': 0,
        'variety': 0,
        'stamina': 0,
      };
    }

    final power = (state.averageImpact / 4.0).clamp(0, 100).toInt();
    final speed = (state.averageVelocity * 6.0).clamp(0, 100).toInt();

    final totalErrors = (counters['bad_guard'] ?? 0) +
        (counters['torque_errors'] ?? 0) +
        (counters['balance_loss'] ?? 0);
    final errorRatio = totalErrors / (totalHits * 1.5);
    final technique = ((1.0 - errorRatio) * 100.0).round().clamp(10, 100);

    const trackedStrikes = [
      'jab',
      'cross',
      'hook',
      'uppercut',
      'low',
      'middle',
      'high',
      'front',
      'axe',
      'knee',
    ];
    final strikeTypes =
        trackedStrikes.where((k) => (counters[k] ?? 0) > 0).length;

    final variety = (strikeTypes * 10).clamp(10, 100);
    final effectiveMinutes = math.max(_totalWorkoutSeconds / 60.0, 0.5);
    final strikesPerMinute = totalHits / effectiveMinutes;
    final volumeScore = (totalHits * 0.8).clamp(0.0, 50.0);
    final paceScore = (strikesPerMinute * 2.0).clamp(0.0, 50.0);
    final stamina = (volumeScore + paceScore).round().clamp(10, 100);

    return {
      'power': power,
      'speed': speed,
      'technique': technique,
      'variety': variety,
      'stamina': stamina,
    };
  }

  Future<void> saveSession() async {
    final totalHits = state.counters['total_hits'] ?? 0;
    if (totalHits == 0 && _totalWorkoutSeconds < 1) return;
    final avgImpact = state.averageImpact;
    final avgVelocity = state.averageVelocity;
    final sessionScore =
        ((totalHits * 2) + (avgImpact / 4.0)).toInt().clamp(0, 100);
    final sessionKey = 'session_${DateTime.now().microsecondsSinceEpoch}';
    final sessionData = {
      'date': DateTime.now().toIso8601String(),
      'total_hits': totalHits,
      'score': sessionScore,
      'duration_seconds': _totalWorkoutSeconds,
      'avg_speed': avgVelocity,
      'impact_score': avgImpact,
    };
    await historyBox.put(sessionKey, sessionData);
    await historyBox.flush();
    try {
      await SyncService.syncWorkoutHistory(historyBox);
    } catch (e) {
      debugPrint('Sincronizzazione remota rimandata: $e');
    }
  }
}
