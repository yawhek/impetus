import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:impetus/core/globals.dart';
import 'package:impetus/core/ui_constants.dart';
import 'package:impetus/features/auth/providers/auth_provider.dart';
import 'package:impetus/features/training/providers/training_controller.dart';

class TrainingDashboard extends ConsumerWidget {
  const TrainingDashboard({
    required this.onStop,
    required this.onStart,
    this.onFlip,
    super.key,
  });
  final VoidCallback onStop;
  final VoidCallback onStart;
  final VoidCallback? onFlip;

  Widget _circleActionButton({
    required IconData icon,
    required Color iconColor,
    required VoidCallback onPressed,
    String? tooltip,
  }) =>
      CircleAvatar(
        backgroundColor: Colors.black54,
        child: IconButton(
          icon: Icon(icon, color: iconColor),
          tooltip: tooltip,
          onPressed: onPressed,
        ),
      );

  Widget _athleteSlider({
    required String label,
    required String valueLabel,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) =>
      Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              Text(
                valueLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          Slider(
            value: value,
            min: min,
            max: max,
            divisions: divisions,
            activeColor: UIConstants.primaryCyan,
            inactiveColor: Colors.white12,
            onChanged: onChanged,
          ),
        ],
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isStarted =
        ref.watch(trainingControllerProvider.select((s) => s.isStarted));
    final topOffset = MediaQuery.sizeOf(context).height * 0.15;
    return Stack(
      children: [
        if (!isStarted) ...[
          if (onFlip != null)
            Positioned(
              top: topOffset,
              left: 20,
              child: SafeArea(
                child: _circleActionButton(
                  icon: Icons.flip_camera_ios,
                  iconColor: UIConstants.primaryCyan,
                  onPressed: onFlip!,
                ),
              ),
            ),
          Positioned(
            top: topOffset,
            right: 20,
            child: SafeArea(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _circleActionButton(
                    icon: Icons.history,
                    iconColor: UIConstants.primaryCyan,
                    tooltip: 'Storico sessioni',
                    onPressed: () => _showHistorySheet(context, ref),
                  ),
                  const SizedBox(width: 10),
                  _circleActionButton(
                    icon: Icons.logout,
                    iconColor: UIConstants.errorRed,
                    tooltip: 'Esci',
                    onPressed: () => showLogoutDialog(context, ref),
                  ),
                ],
              ),
            ),
          ),
        ],
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                _buildTopBar(context, ref, isStarted: isStarted),
                const Spacer(),
                _buildFeedbackArea(ref),
                const SizedBox(height: 40),
                _buildControls(isStarted),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    WidgetRef ref, {
    required bool isStarted,
  }) {
    final round =
        ref.watch(trainingControllerProvider.select((s) => s.currentRound));
    final hits = ref.watch(trainingControllerProvider
        .select((s) => s.counters['total_hits'] ?? 0));

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _buildStatTile('ROUND', '$round'),
        GestureDetector(
          onTap: isStarted ? null : () => _showSetupDialog(context, ref),
          child: _TimerDisplay(isEditable: !isStarted),
        ),
        _buildStatTile('COLPI', '$hits'),
      ],
    );
  }

  void _showSetupDialog(BuildContext context, WidgetRef ref) {
    final state = ref.read(trainingControllerProvider);
    final controller = ref.read(trainingControllerProvider.notifier);
    var tempRounds = state.totalRounds;
    var tempWork = state.workDuration;
    var tempRest = state.restDuration;
    var tempHeight = controller.userHeightCm.clamp(140.0, 220.0);
    var tempWeight = controller.userWeightKg.clamp(40.0, 150.0);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: UIConstants.cardGrey,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'CONFIGURAZIONE SESSIONE',
                    style: TextStyle(
                      color: UIConstants.primaryCyan,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 25),
                  _setupRow('NUMERO ROUND', tempRounds, [1, 2, 3, 5, 10, 12],
                      (val) {
                    setModalState(() => tempRounds = val);
                  }),
                  const SizedBox(height: 15),
                  _setupRow('LAVORO (MIN)', tempWork ~/ 60, [1, 2, 3, 5],
                      (val) {
                    setModalState(() => tempWork = val * 60);
                  }),
                  const SizedBox(height: 15),
                  _setupRow('RECUPERO (SEC)', tempRest, [30, 60], (val) {
                    setModalState(() => tempRest = val);
                  }),
                  const SizedBox(height: 20),
                  const Divider(color: Colors.white12),
                  const SizedBox(height: 16),
                  const Text(
                    'DATI ATLETA (SCALA METRICA)',
                    style: TextStyle(
                      color: UIConstants.primaryCyan,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _athleteSlider(
                    label: 'ALTEZZA',
                    valueLabel: '${tempHeight.round()} cm',
                    value: tempHeight,
                    min: 140,
                    max: 220,
                    divisions: 80,
                    onChanged: (val) => setModalState(() => tempHeight = val),
                  ),
                  _athleteSlider(
                    label: 'PESO',
                    valueLabel: '${tempWeight.round()} kg',
                    value: tempWeight,
                    min: 40,
                    max: 150,
                    divisions: 110,
                    onChanged: (val) => setModalState(() => tempWeight = val),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: UIConstants.primaryCyan,
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      onPressed: () {
                        controller.updateConfig(
                          rounds: tempRounds,
                          work: tempWork,
                          rest: tempRest,
                        );
                        unawaited(
                          controller.updateAthleteProfile(
                            heightCm: tempHeight.roundToDouble(),
                            weightKg: tempWeight.roundToDouble(),
                          ),
                        );
                        Navigator.pop(context);
                      },
                      child: const Text(
                        'CONFERMA E APPLICA',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _setupRow(String label, int current, List<int> options,
      void Function(int) onSelect) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: options.map((o) {
            final isSelected = o == current;
            return GestureDetector(
              onTap: () => onSelect(o),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: isSelected ? UIConstants.primaryCyan : Colors.white10,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$o',
                  style: TextStyle(
                    color: isSelected ? Colors.black : Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildFeedbackArea(WidgetRef ref) {
    final mainFeedback =
        ref.watch(trainingControllerProvider.select((s) => s.mainFeedback));
    final secondaryFeedback = ref
        .watch(trainingControllerProvider.select((s) => s.secondaryFeedback));

    return Column(
      children: [
        Text(
          mainFeedback,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 40,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          secondaryFeedback,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70, fontSize: 16),
        ),
      ],
    );
  }

  Widget _buildControls(bool isStarted) {
    if (!isStarted) {
      return SizedBox(
        width: 200,
        height: 60,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: UIConstants.primaryCyan,
            foregroundColor: Colors.black,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(30),
            ),
          ),
          onPressed: onStart,
          icon: const Icon(Icons.play_arrow),
          label: const Text(
            'INIZIA ROUND',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
          ),
        ),
      );
    }
    return IconButton(
      icon: const Icon(Icons.stop_circle, color: UIConstants.errorRed, size: 80),
      onPressed: onStop,
    );
  }

  Widget _buildStatTile(String label, String value) {
    return Column(
      children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        Text(
          value,
          style: const TextStyle(
            color: UIConstants.primaryCyan,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  void _showHistorySheet(BuildContext context, WidgetRef ref) {
    final historyBox = ref.read(historyBoxProvider);
    if (!historyBox.isOpen) return;
    final entries = historyBox.values
        .whereType<Map<dynamic, dynamic>>()
        .map(Map<String, dynamic>.from)
        .toList()
      ..sort(
        (a, b) => (b['date'] as String? ?? '')
            .compareTo(a['date'] as String? ?? ''),
      );

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: UIConstants.cardGrey,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'STORICO SESSIONI',
                style: TextStyle(
                  color: UIConstants.primaryCyan,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 16),
              if (entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      'Nessuna sessione registrata in locale.',
                      style: TextStyle(color: Colors.white60),
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: entries.length,
                    separatorBuilder: (_, __) =>
                        const Divider(color: Colors.white12),
                    itemBuilder: (_, index) {
                      final e = entries[index];
                      final rawDate = e['date'] as String? ?? '';
                      final dateLabel = rawDate.length >= 16
                          ? rawDate.substring(0, 16).replaceFirst('T', ' ')
                          : rawDate;
                      final hits = (e['total_hits'] as num?)?.toInt() ?? 0;
                      final score = (e['score'] as num?)?.toInt() ?? 0;
                      final avgSpeed =
                          (e['avg_speed'] as num?)?.toDouble() ?? 0.0;
                      final avgImpact =
                          (e['impact_score'] as num?)?.toDouble() ?? 0.0;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '$hits colpi • Punteggio $score/100',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Text(
                          '$dateLabel • ${avgSpeed.toStringAsFixed(1)} m/s • ${avgImpact.toInt()} J',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _TimerDisplay extends ConsumerWidget {
  const _TimerDisplay({required this.isEditable});

  final bool isEditable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final time =
        ref.watch(trainingControllerProvider.select((s) => s.currentTime));

    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'TEMPO',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
            if (isEditable) ...[
              const SizedBox(width: 4),
              const Icon(Icons.tune, size: 12, color: Colors.white54),
            ],
          ],
        ),
        Text(
          _formatTime(time),
          style: const TextStyle(
              color: Colors.orangeAccent,
              fontSize: 24,
              fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  String _formatTime(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
