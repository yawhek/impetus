import 'package:flutter_test/flutter_test.dart';
import 'package:impetus/features/training/engine/limb_fsm.dart';

void main() {
  group('ArmFSM & LegFSM', () {
    test('ArmFSM separa velocità angolare (deg/s) e velocità lineare (m/s)', () {
      final fsm = ArmFSM(
        guardReturnAngle: 125,
        extensionThreshold: 142,
        minTriggerVelocity: 240,
        safetyTimeoutMs: 300,
      );
      final t0 = DateTime(2026, 1, 1, 10);

      // Trigger da movimento verso l'alto (montante) con velocità angolare nulla e lineare nota
      final trigger = fsm.update(
        currentAngle: 90,
        angularVelocity: 0,
        linearSpeedMps: 3.4,
        wristDX: 0.02,
        wristDY: 0.10,
        armReach: 0.55,
        now: t0,
      );
      expect(trigger, isFalse);
      expect(fsm.phase, ArmPhase.extending);
      expect(fsm.maxAngularVelocity, 0);
      expect(fsm.maxLinearSpeedMps, 3.4);

      final fired = fsm.update(
        currentAngle: 105,
        angularVelocity: 310,
        linearSpeedMps: 6.8,
        wristDX: 0.04,
        wristDY: 0.18,
        armReach: 0.72,
        now: t0.add(const Duration(milliseconds: 40)),
      );
      expect(fired, isTrue);
      expect(fsm.phase, ArmPhase.apex);
      expect(fsm.maxAngularVelocity, 310);
      expect(fsm.maxLinearSpeedMps, 6.8);
    });

    test('ArmFSM resetta a guard dopo timeout di 300 ms senza apice', () {
      final fsm = ArmFSM(
        guardReturnAngle: 125,
        extensionThreshold: 142,
        minTriggerVelocity: 240,
        safetyTimeoutMs: 300,
      );
      final t0 = DateTime(2026, 1, 1, 10);

      fsm.update(
        currentAngle: 95,
        angularVelocity: 400,
        linearSpeedMps: 4,
        wristDX: 0.1,
        wristDY: 0.05,
        armReach: 0.5,
        now: t0,
      );
      expect(fsm.phase, ArmPhase.extending);

      final afterTimeout = fsm.update(
        currentAngle: 110,
        angularVelocity: 50,
        linearSpeedMps: 1,
        wristDX: 0.05,
        wristDY: 0.02,
        armReach: 0.55,
        now: t0.add(const Duration(milliseconds: 350)),
      );
      expect(afterTimeout, isFalse);
      expect(fsm.phase, ArmPhase.guard);
    });

    test('LegFSM rispetta timeout 300 ms e blocca doppio conteggio senza riarmo',
        () {
      final fsm = LegFSM(
        minAnkleVelocity: 3.2,
        safetyTimeoutMs: 300,
      );
      final t0 = DateTime(2026, 1, 1, 10);

      // Ingresso in chambering
      expect(
        fsm.update(
          footUp: true,
          kneeUp: true,
          kneeAngle: 108,
          ankleVelocity: 4.5,
          now: t0,
        ),
        isFalse,
      );
      expect(fsm.phase, LegPhase.chambering);

      // Timeout > 300 ms in chambering con gamba ancora alta -> torna planted non riarmato
      expect(
        fsm.update(
          footUp: true,
          kneeUp: false,
          kneeAngle: 108,
          ankleVelocity: 2,
          now: t0.add(const Duration(milliseconds: 350)),
        ),
        isFalse,
      );
      expect(fsm.phase, LegPhase.planted);

      // Non deve ri-triggerare finché la gamba non torna a terra (!footUp && !kneeUp)
      expect(
        fsm.update(
          footUp: true,
          kneeUp: false,
          kneeAngle: 108,
          ankleVelocity: 6,
          now: t0.add(const Duration(milliseconds: 380)),
        ),
        isFalse,
      );
      expect(fsm.phase, LegPhase.planted);

      // Piede a terra -> riarmo completato
      fsm.update(
        footUp: false,
        kneeUp: false,
        kneeAngle: 170,
        ankleVelocity: 0.2,
        now: t0.add(const Duration(milliseconds: 420)),
      );

      // Nuovo calcio valido
      fsm.update(
        footUp: true,
        kneeUp: true,
        kneeAngle: 108,
        ankleVelocity: 5,
        now: t0.add(const Duration(milliseconds: 460)),
      );
      final fired = fsm.update(
        footUp: true,
        kneeUp: false,
        kneeAngle: 155,
        ankleVelocity: 7.5,
        now: t0.add(const Duration(milliseconds: 500)),
      );
      expect(fired, isTrue);
      expect(fsm.phase, LegPhase.apex);

      // Frame seguente va in landing, e non può ri-scattare mentre la gamba resta su
      fsm.update(
        footUp: true,
        kneeUp: false,
        kneeAngle: 155,
        ankleVelocity: 6,
        now: t0.add(const Duration(milliseconds: 540)),
      );
      expect(fsm.phase, LegPhase.landing);

      // Anche dopo >300ms con gamba tenuta in posizione intermedio-alta, non ri-arma
      final afterLandingTimeout = fsm.update(
        footUp: true,
        kneeUp: false,
        kneeAngle: 107,
        ankleVelocity: 5,
        now: t0.add(const Duration(milliseconds: 900)),
      );
      expect(afterLandingTimeout, isFalse);
      expect(fsm.phase, LegPhase.planted);

      final phantomSecondKick = fsm.update(
        footUp: true,
        kneeUp: false,
        kneeAngle: 150,
        ankleVelocity: 8,
        now: t0.add(const Duration(milliseconds: 940)),
      );
      expect(phantomSecondKick, isFalse);
    });
  });
}
