import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:impetus/features/training/screens/session_report_page.dart';

void main() {
  group('SessionReportPage', () {
    testWidgets('mostra riepilogo a zero colpi con suggerimenti dedicati',
        (tester) async {
      const data = SessionReportData(
        counters: {},
        avgSpeed: 0,
        impactScore: 0,
        fighterStats: {
          'power': 0,
          'speed': 0,
          'technique': 0,
          'variety': 0,
          'stamina': 0,
        },
      );

      await tester.pumpWidget(
        const MaterialApp(home: SessionReportPage(data: data)),
      );

      expect(find.text('RIEPILOGO SESSIONE'), findsOneWidget);
      expect(find.textContaining('Volume nullo (0 pugni, 0 calci)'), findsOneWidget);
      expect(find.text('CHIUDI REPORT'), findsOneWidget);
    });

    testWidgets('genera analisi deterministica per errori guardia, torsione e soli pugni',
        (tester) async {
      const data = SessionReportData(
        counters: {
          'jab': 6,
          'cross': 4,
          'bad_guard': 2,
          'torque_errors': 3,
        },
        avgSpeed: 5.2,
        impactScore: 145,
        fighterStats: {
          'power': 42,
          'speed': 35,
          'technique': 66,
          'variety': 20,
          'stamina': 55,
        },
      );

      await tester.pumpWidget(
        const MaterialApp(home: SessionReportPage(data: data)),
      );

      expect(find.textContaining('2 errori di guardia bassa'), findsOneWidget);
      expect(find.textContaining('3 torsioni carenti'), findsOneWidget);
      expect(find.textContaining('Solo colpi di braccia (10 pugni, 0 calci)'),
          findsOneWidget);
    });
  });
}
