import 'package:flutter/material.dart';
import 'package:impetus/core/ui_constants.dart';

class SessionReportData {
  const SessionReportData({
    required this.counters,
    required this.avgSpeed,
    required this.impactScore,
    required this.fighterStats,
  });

  final Map<String, int> counters;
  final double avgSpeed;
  final double impactScore;
  final Map<String, int> fighterStats;

  int get jabs => counters['jab'] ?? 0;
  int get cross => counters['cross'] ?? 0;
  int get hooks => counters['hook'] ?? 0;
  int get uppercuts => counters['uppercut'] ?? 0;
  int get totalPunches => jabs + cross + hooks + uppercuts;

  int get low => counters['low'] ?? 0;
  int get middle => counters['middle'] ?? 0;
  int get high => counters['high'] ?? 0;
  int get front => counters['front'] ?? 0;
  int get axe => counters['axe'] ?? 0;
  int get knee => counters['knee'] ?? 0;
  int get totalKicks => low + middle + high + front + axe + knee;

  int get badGuardErrors => counters['bad_guard'] ?? 0;
  int get balanceErrors => counters['balance_loss'] ?? 0;
  int get torqueErrors => counters['torque_errors'] ?? 0;

  int get powerScore => fighterStats['power'] ?? 0;
  int get speedScore => fighterStats['speed'] ?? 0;
  int get techniqueScore => fighterStats['technique'] ?? 0;
  int get varietyScore => fighterStats['variety'] ?? 0;
  int get staminaScore => fighterStats['stamina'] ?? 0;
}

class SessionReportPage extends StatelessWidget {
  const SessionReportPage({
    required this.data,
    super.key,
  });

  final SessionReportData data;

  List<String> _buildTechnicalSuggestions() {
    final totalStrikes = data.totalPunches + data.totalKicks;
    final speedText = data.avgSpeed.toStringAsFixed(1);

    final String guardAndBalanceTip;
    if (data.badGuardErrors > 0 && data.balanceErrors > 0) {
      guardAndBalanceTip =
          'Guardia e stabilità: ${data.badGuardErrors} aperture di guardia e ${data.balanceErrors} perdite di equilibrio; richiama le mani al mento mantenendo il baricentro basso.';
    } else if (data.badGuardErrors > 0) {
      guardAndBalanceTip =
          'Protezione in fase di rientro: ${data.badGuardErrors} errori di guardia bassa; riporta subito il pugno al viso dopo ogni estensione.';
    } else if (data.balanceErrors > 0) {
      guardAndBalanceTip =
          'Stabilità sugli appoggi: ${data.balanceErrors} perdite di equilibrio; allarga la base tra i piedi e rientra composto dopo i calci.';
    } else {
      guardAndBalanceTip =
          'Guardia ed equilibrio solidi: 0 errori di copertura e baricentro stabile durante tutta la sessione.';
    }

    final String torqueAndSpeedTip;
    if (totalStrikes == 0) {
      torqueAndSpeedTip =
          "Velocità e torsione non valutabili ($speedText m/s): esegui colpi esplosivi ruotando il tronco insieme al piede d'appoggio.";
    } else if (data.torqueErrors > 0 && data.avgSpeed < 6.0) {
      torqueAndSpeedTip =
          'Catena cinetica lenta ($speedText m/s, ${data.torqueErrors} torsioni carenti): ruota prima bacino e spalle per aumentare frustata e velocità.';
    } else if (data.torqueErrors > 0) {
      torqueAndSpeedTip =
          'Buona velocità ($speedText m/s), ma ${data.torqueErrors} torsioni carenti: completa la rotazione del busto su Diretto Posteriore e Gancio.';
    } else if (data.avgSpeed < 6.0) {
      torqueAndSpeedTip =
          'Torsione efficace (0 errori), ritmo controllato ($speedText m/s): accelera il rilascio delle spalle per colpi più esplosivi.';
    } else {
      torqueAndSpeedTip =
          'Catena cinetica reattiva: $speedText m/s di velocità media con corretta torsione busto-bacino.';
    }

    final String volumeAndBalanceTip;
    if (totalStrikes == 0) {
      volumeAndBalanceTip =
          'Volume nullo (0 pugni, 0 calci): verifica il posizionamento in inquadratura prima di avviare il round.';
    } else if (data.totalKicks == 0) {
      volumeAndBalanceTip =
          'Solo colpi di braccia (${data.totalPunches} pugni, 0 calci): inserisci Calci Circolari Bassi o Frontali per variare i livelli.';
    } else if (data.totalPunches == 0) {
      volumeAndBalanceTip =
          'Solo tecniche di gamba (${data.totalKicks} calci, 0 pugni): apri la distanza con Diretto Avanzato e Diretto Posteriore.';
    } else if (data.totalPunches > data.totalKicks * 3) {
      volumeAndBalanceTip =
          'Volume orientato ai pugni (${data.totalPunches} pugni, ${data.totalKicks} calci): chiudi più combinazioni con calci di chiusura.';
    } else if (data.totalKicks > data.totalPunches * 2) {
      volumeAndBalanceTip =
          "Alta frequenza di calci (${data.totalKicks} calci, ${data.totalPunches} pugni): alterna più combinazioni di pugni per preparare l'attacco.";
    } else {
      volumeAndBalanceTip =
          "Combinazioni equilibrate (${data.totalPunches} pugni, ${data.totalKicks} calci): mantieni l'alternanza tra braccia e gambe.";
    }

    return [guardAndBalanceTip, torqueAndSpeedTip, volumeAndBalanceTip];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: UIConstants.deepBlack,
      appBar: AppBar(
        title: const Text(
          'RIEPILOGO SESSIONE',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2),
        ),
        automaticallyImplyLeading: false,
        centerTitle: true,
        backgroundColor: Colors.transparent,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Center(
              child: Text(
                'ALLENAMENTO COMPLETATO',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            const SizedBox(height: 30),
            _buildPerformanceBreakdown(),
            const SizedBox(height: 30),
            Row(
              children: [
                Expanded(
                  child: _buildMetricCard(
                    'ENERGIA IMPATTO',
                    '${data.impactScore.toInt()} J',
                    UIConstants.primaryCyan,
                  ),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: _buildMetricCard(
                    'VELOCITÀ MEDIA',
                    '${data.avgSpeed.toStringAsFixed(1)} m/s',
                    Colors.orangeAccent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 30),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: _sectionCardDecoration(),
              child: Column(
                children: [
                  _statRow(
                    'PUGNI A BERSAGLIO',
                    '${data.totalPunches}',
                    UIConstants.primaryCyan,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      _chip('Diretto Avanzato', data.jabs, Colors.white38),
                      _chip(
                        'Diretto Posteriore',
                        data.cross,
                        UIConstants.primaryCyan,
                      ),
                      _chip('Gancio', data.hooks, Colors.orangeAccent),
                      _chip('Montante', data.uppercuts, UIConstants.errorRed),
                    ],
                  ),
                  const Divider(color: Colors.white10, height: 30),
                  _statRow(
                    'CALCI A BERSAGLIO',
                    '${data.totalKicks}',
                    Colors.orangeAccent,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 30),
            _sectionHeader('DETTAGLIO CALCI (FEDERKOMBAT)'),
            const SizedBox(height: 15),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _chip('Circolare Basso', data.low, Colors.white38),
                _chip('Circolare Medio', data.middle, Colors.orangeAccent),
                _chip('Circolare Alto', data.high, UIConstants.errorRed),
                _chip('Frontale', data.front, UIConstants.primaryCyan),
                _chip('Ad Ascia', data.axe, Colors.purpleAccent),
                _chip('Ginocchiata', data.knee, Colors.tealAccent),
              ],
            ),
            const SizedBox(height: 40),
            _sectionHeader('ANALISI BIOMECCANICA ERRORI'),
            const SizedBox(height: 15),
            _errorCard(
              'Guardia Bassa',
              data.badGuardErrors,
              Icons.shield_outlined,
            ),
            _errorCard(
              'Perdita di Equilibrio',
              data.balanceErrors,
              Icons.balance,
            ),
            _errorCard(
              'Torsione Busto Carente',
              data.torqueErrors,
              Icons.rotate_right,
            ),
            const SizedBox(height: 30),
            _buildCoachAdviceSection(),
            const SizedBox(height: 50),
            SizedBox(
              width: double.infinity,
              height: 60,
              child: ElevatedButton.icon(
                icon: const Icon(
                  Icons.check_circle_outline,
                  color: Colors.black,
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: UIConstants.primaryCyan,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                },
                label: const Text(
                  'CHIUDI REPORT',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                    color: Colors.black,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricCard(String title, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: UIConstants.cardGrey,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 36,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            title,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statRow(String label, String value, Color color) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 32,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      );

  Widget _chip(String label, int count, Color borderColor) => Chip(
        label: Text('$label: $count'),
        backgroundColor: UIConstants.cardGrey,
        side: BorderSide(color: borderColor.withValues(alpha: 0.5)),
        labelStyle:
            const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
      );

  BoxDecoration _sectionCardDecoration() => BoxDecoration(
        color: UIConstants.cardGrey,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white10),
        boxShadow: [
          BoxShadow(
            color: UIConstants.primaryCyan.withValues(alpha: 0.05),
            blurRadius: 20,
          ),
        ],
      );

  Widget _sectionHeader(String title) => Text(
        title,
        style: const TextStyle(
          color: Colors.grey,
          fontSize: 12,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      );

  Widget _errorCard(String label, int errorCount, IconData icon) {
    final hasErrors = errorCount > 0;
    final accent = hasErrors ? UIConstants.errorRed : Colors.greenAccent;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: hasErrors
            ? UIConstants.errorRed.withValues(alpha: 0.1)
            : Colors.green.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: accent, size: 20),
          const SizedBox(width: 15),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Text(
            hasErrors ? '$errorCount Errori' : 'Regolare',
            style: TextStyle(fontWeight: FontWeight.w900, color: accent),
          ),
        ],
      ),
    );
  }

  Widget _buildCoachAdviceSection() {
    final suggestions = _buildTechnicalSuggestions();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.orangeAccent.withValues(alpha: 0.1),
            UIConstants.errorRed.withValues(alpha: 0.1),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.orangeAccent.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.analytics_outlined, color: Colors.orangeAccent),
              SizedBox(width: 10),
              Text(
                'ANALISI TECNICA POST-ROUND',
                style: TextStyle(
                  color: Colors.orangeAccent,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < suggestions.length; i++)
            Padding(
              padding: EdgeInsets.only(
                bottom: i == suggestions.length - 1 ? 0 : 12,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${i + 1}.',
                    style: const TextStyle(
                      color: Colors.orangeAccent,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      suggestions[i],
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPerformanceBreakdown() {
    final metrics = <({
      String label,
      int score,
      Color color,
      IconData icon,
    })>[
      (
        label: 'IMPATTO',
        score: data.powerScore,
        color: UIConstants.errorRed,
        icon: Icons.flash_on_rounded,
      ),
      (
        label: 'VELOCITÀ',
        score: data.speedScore,
        color: UIConstants.primaryCyan,
        icon: Icons.speed_rounded,
      ),
      (
        label: 'TECNICA',
        score: data.techniqueScore,
        color: Colors.greenAccent,
        icon: Icons.sports_mma_rounded,
      ),
      (
        label: 'VARIETÀ',
        score: data.varietyScore,
        color: Colors.purpleAccent,
        icon: Icons.shuffle_rounded,
      ),
      (
        label: 'RESISTENZA',
        score: data.staminaScore,
        color: Colors.amberAccent,
        icon: Icons.battery_charging_full_rounded,
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _sectionCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.analytics_rounded,
                color: UIConstants.primaryCyan,
                size: 20,
              ),
              SizedBox(width: 10),
              Text(
                'PROFILO PRESTAZIONALE ATLETA',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 13,
                  letterSpacing: 1.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ...metrics.map((metric) {
            final progress = (metric.score / 100.0).clamp(0.0, 1.0);

            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(metric.icon, color: metric.color, size: 14),
                          const SizedBox(width: 6),
                          Text(
                            metric.label,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${metric.score}%',
                        style: TextStyle(
                          color: metric.color,
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 8,
                      backgroundColor: Colors.white.withValues(alpha: 0.05),
                      valueColor: AlwaysStoppedAnimation<Color>(metric.color),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
