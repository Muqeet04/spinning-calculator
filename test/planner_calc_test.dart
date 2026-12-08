import 'package:flutter_test/flutter_test.dart';
import 'package:spin_logic/core/calc/department_chain.dart';
import 'package:spin_logic/core/calc/new_mills_plan.dart';
import 'package:spin_logic/core/calc/spin_plan.dart';

const _seedRows = [
  NewMillsRow(count: 40, bagsRequired: 100),
  NewMillsRow(quality: Quality.carded, count: 30, bagsRequired: 100),
];

NewMillsPlan _mills([NewMillsInputs i = const NewMillsInputs(rows: _seedRows)]) =>
    calculateNewMills(i).value!;

const _spinRows = [
  SpinRow(count: 40, frames: 10),
  SpinRow(count: 40, quality: Quality.carded, blend: 2, frames: 10),
];

SpinPlan _spin([SpinPlanInputs i = const SpinPlanInputs(rows: _spinRows)]) =>
    calculateSpinPlan(i).value!;

void main() {
  group('New Mills seeds (plan.md section 9)', () {
    final p = _mills();
    final combed = p.rows[0], carded = p.rows[1];

    test('ring and winder', () {
      expect([combed.aCount, carded.aCount], [40.5, 30.5]);
      expect([combed.tm, carded.tm], [3.6, 3.85]);
      expect(combed.tpi, closeTo(22.910, 0.001));
      expect(carded.tpi, closeTo(21.262, 0.001));
      expect([combed.spindleSpeed, carded.spindleSpeed], [23000, 19500]);
      expect([combed.ringEfficiency, carded.ringEfficiency], [0.95, 0.94]);
      expect(combed.ops, closeTo(5.981, 0.001));
      expect(carded.ops, closeTo(7.178, 0.001));
      expect(combed.winderSpeed, 1400);
      expect([combed.winderEfficiency, carded.winderEfficiency], [0.68, 0.66]);
    });

    test('bags per machine per day', () {
      double per(NewMillsRowResult r, Dept d) => r.loads[d]!.bagsPerMachine;
      expect(per(combed, Dept.simplex), closeTo(58.63, 0.01));
      expect(per(carded, Dept.simplex), closeTo(89.86, 0.01));
      expect(per(combed, Dept.finisher), closeTo(51.65, 0.01));
      expect(per(carded, Dept.finisher), closeTo(60.26, 0.01));
      expect(per(combed, Dept.comber), closeTo(27.94, 0.01));
      expect(per(combed, Dept.lapFormer), closeTo(202.47, 0.01));
      expect(per(combed, Dept.breaker), closeTo(57.39, 0.01));
      expect(per(carded, Dept.breaker), closeTo(66.96, 0.01));
      expect(carded.loads.containsKey(Dept.comber), isFalse);
      expect(carded.loads.containsKey(Dept.lapFormer), isFalse);
    });

    test('backward flow', () {
      final f = backwardFlow(100, Quality.combed);
      expect(f[Dept.simplex], closeTo(103, 1e-9));
      expect(f[Dept.finisher], closeTo(104.03, 1e-9));
      const comber = 104.03 * 1.01;
      const lap = comber / 0.84 * 0.18 + comber;
      expect(f[Dept.comber], closeTo(comber, 1e-9));
      expect(f[Dept.lapFormer], closeTo(lap, 1e-9));
      expect(f[Dept.breaker], closeTo(lap * 1.01, 1e-9));
      expect(f[Dept.cards], closeTo(lap * 1.01 * 1.01, 1e-9));
      expect(backwardFlow(100, Quality.carded)[Dept.breaker],
          closeTo(104.03 * 1.01, 1e-9));
    });

    test('reducing speed: whole machines, actual equals required', () {
      final l = combed.loads[Dept.simplex]!;
      expect(l.machinesUsed, 2);
      expect(l.runSpeed, closeTo(1200 * 103 / 58.63 / 2, 0.2));
      expect(l.actualBags, closeTo(103, 1e-9));
      expect(combed.simplexFlyers, 288);
      expect(combed.framesUsed, combed.framesRequired.ceil());
      expect(combed.runOps, lessThan(combed.ops));
      for (final s in p.summary) {
        expect(s.difference, closeTo(0, 1e-6), reason: s.label);
      }
    });

    test('decimal machines keeps full speed', () {
      final d = _mills(
          const NewMillsInputs(rows: _seedRows, decimalMachines: true));
      final l = d.rows[0].loads[Dept.simplex]!;
      expect(l.machinesUsed, l.machinesRequired);
      expect(l.runSpeed, 1200);
      expect(d.cardsUsed, d.cardsRequired);
    });

    test('cards and blow room', () {
      final kgDay = p.cardBags * 100 * 0.4536;
      expect(p.cardKgPerDay, closeTo(kgDay, 1e-9));
      expect(p.cardKgPerHr, closeTo(kgDay / 24, 1e-9));
      expect(p.blowRoomKgPerDay, closeTo(kgDay / 0.95, 1e-9));
      expect(p.blowRoomLines, 1);
      expect(p.beatingPoints, 2.5);
      expect(p.cardsUsed, p.cardsRequired.ceil());
      final two = _mills(const NewMillsInputs(rows: _seedRows, twoBlends: true));
      expect(two.blowRoomLines, 2);
      expect(two.beatingPoints, 5);
    });

    test('new combers: 500 nips up to 36s, 475 above', () {
      expect(combed.loads[Dept.comber]!.setSpeed, 475);
      final at36 = _mills(const NewMillsInputs(
          rows: [NewMillsRow(count: 36, bagsRequired: 10)]));
      expect(at36.rows[0].loads[Dept.comber]!.setSpeed, 500);
    });

    test('the /100 follows bag weight; capacity follows working hours', () {
      final heavy =
          _mills(const NewMillsInputs(rows: _seedRows, bagWeightLbs: 200));
      expect(heavy.rows[0].loads[Dept.simplex]!.bagsPerMachine,
          closeTo(58.63 / 2, 0.01));
      final short =
          _mills(const NewMillsInputs(rows: _seedRows, workingHours: 12));
      expect(short.rows[0].loads[Dept.simplex]!.bagsPerMachine,
          closeTo(58.63 / 2, 0.01));
      for (final d in [Dept.finisher, Dept.comber, Dept.lapFormer, Dept.breaker]) {
        expect(short.rows[0].loads[d]!.bagsPerMachine,
            closeTo(combed.loads[d]!.bagsPerMachine / 2, 1e-9));
      }
      expect(short.rows[0].bagsPerFrame, closeTo(combed.bagsPerFrame / 2, 1e-9));
    });

    test('manual OPS implies its spindle speed', () {
      final m = _mills(NewMillsInputs(rows: [
        NewMillsRow(count: 40, bagsRequired: 100, manualOps: combed.ops / 2)
      ]));
      expect(m.rows[0].spindleSpeed, closeTo(11500, 1e-6));
      expect(m.rows[0].framesRequired, closeTo(combed.framesRequired * 2, 1e-9));
    });
  });

  group('Spin Plan', () {
    final p = _spin();

    test('reference OPS, ring bags and tiles', () {
      expect([p.rows[0].ops, p.rows[1].ops], [6.02, 7.35]);
      const a = 10 * 1824 * (6.02 / 16) * 3 / 100;
      const b = 10 * 1824 * (7.35 / 16) * 3 / 100;
      expect(p.combedBags, closeTo(a, 1e-9));
      expect(p.cardedBags, closeTo(b, 1e-9));
      expect(p.totalBags, closeTo(a + b, 1e-9));
      expect(p.totalFrames, 20);
      expect(p.totalSpindles, 36480);
      expect(p.averageCount, closeTo(40, 1e-9));
      expect(p.blendBags, {1: closeTo(a, 1e-9), 2: closeTo(b, 1e-9), 3: 0});
      expect(p.combinedWastePct, closeTo(9.75, 1e-9));
      expect(p.cardFeedKgPerDay, closeTo(p.cardOutputKgPerDay / 0.95, 1e-9));
      expect(p.blowRoomFeedKgPerDay, closeTo(p.cardFeedKgPerDay / 0.95, 1e-9));
    });

    test('nothing set available: every department OK', () {
      expect(p.departments.map((d) => d.dept), Dept.values);
      for (final d in p.departments) {
        expect(d.ok, isTrue, reason: d.label);
        expect(d.runSpeedPct, lessThanOrEqualTo(100 + 1e-9), reason: d.label);
      }
    });

    test('breaker, finisher, simplex whole per blend even in decimal mode', () {
      final d = _spin(const SpinPlanInputs(
          rows: _spinRows, mode: BalanceMode.decimalMachines));
      for (final dept in [Dept.breaker, Dept.finisher]) {
        expect(d.dept(dept).machinesInPlan % 1, 0);
        expect(d.dept(dept).machinesInPlan, greaterThanOrEqualTo(2));
      }
      expect(d.dept(Dept.simplex).machinesInPlan % 144, 0);
      expect(d.dept(Dept.cards).machinesInPlan, d.dept(Dept.cards).machinesNeeded);
    });

    test('too few available: capped speed and shortfall', () {
      final s = _spin(const SpinPlanInputs(
          rows: _spinRows, available: {Dept.cards: 1}, maxSpeedIncreasePct: 10));
      final cards = s.dept(Dept.cards);
      expect(cards.runSpeedPct, closeTo(110, 1e-9));
      expect(cards.actualBags,
          closeTo(cards.requiredBags * 1.1 / cards.machinesNeeded, 1e-9));
      expect(cards.ok, isFalse);
    });

    test('surplus available runs slower; zero available makes nothing', () {
      final s = _spin(const SpinPlanInputs(
          rows: _spinRows,
          available: {Dept.cards: 100, Dept.simplex: 0, Dept.breaker: 1}));
      expect(s.dept(Dept.cards).runSpeedPct, lessThan(100));
      expect(s.dept(Dept.cards).ok, isTrue);
      expect(s.dept(Dept.simplex).actualBags, 0);
      expect(s.dept(Dept.simplex).runSpeedPct, isNull);
      // One breaker cannot serve two blends.
      expect(s.dept(Dept.breaker).ok, isFalse);
    });

    test('huge availability is instant and splits across blends', () {
      final s = _spin(const SpinPlanInputs(
          rows: _spinRows, available: {Dept.breaker: 1000000000}));
      expect(s.dept(Dept.breaker).ok, isTrue);
      final two = _spin(const SpinPlanInputs(
          rows: _spinRows, available: {Dept.breaker: 2}));
      expect(two.dept(Dept.breaker).actualBags, greaterThan(0));
    });

    test('increasing speed drops a machine only within the allowed increase', () {
      expect(machinesFor(10.4, BalanceMode.increaseSpeed, 1.05), 10);
      expect(machinesFor(10.6, BalanceMode.increaseSpeed, 1.05), 11);
      expect(machinesFor(0.5, BalanceMode.increaseSpeed, 1.05), 1);
    });

    test('department figures agree with the New Mills chain', () {
      final s = _spin(const SpinPlanInputs(
        rows: [SpinRow(count: 40, frames: 10)],
        simplexEffPct: 88,
        speeds: {Dept.comber: 475},
      ));
      final m = _mills(NewMillsInputs(
        rows: [NewMillsRow(count: 40, bagsRequired: s.totalBags)],
        decimalMachines: true,
      ));
      for (final d in [
        Dept.simplex,
        Dept.finisher,
        Dept.comber,
        Dept.lapFormer,
        Dept.breaker,
      ]) {
        final load = m.rows[0].loads[d]!;
        final flyers = d == Dept.simplex ? 144 : 1;
        expect(s.dept(d).requiredBags, closeTo(load.requiredBags, 1e-9));
        expect(s.dept(d).machinesNeeded,
            closeTo(load.machinesRequired * flyers, 1e-9));
      }
      // Cards and blow room apply their 88 % efficiency here.
      final cards = s.dept(Dept.cards);
      expect(cards.requiredBags, closeTo(m.cardBags, 1e-9));
      expect(cards.machinesNeeded,
          closeTo(s.cardOutputKgPerDay / (100 * 0.88 * 24), 1e-9));
      expect(s.dept(Dept.blowRoom).machinesNeeded,
          closeTo(s.blowRoomFeedKgPerDay / (1000 * 0.88 * 24), 1e-9));
    });

    test('increasing speed runs a department above 100 % and still OK', () {
      final base = _spin(const SpinPlanInputs(rows: _spinRows));
      final needed = base.dept(Dept.cards).machinesNeeded;
      final s = _spin(const SpinPlanInputs(
          rows: _spinRows,
          mode: BalanceMode.increaseSpeed,
          maxSpeedIncreasePct: 100));
      final cards = s.dept(Dept.cards);
      expect(cards.machinesInPlan, needed.floor());
      expect(cards.runSpeedPct, greaterThan(100));
      expect(cards.ok, isTrue);
    });

    test('drawing never exceeds 450 / 500 m/min', () {
      final s = _spin(const SpinPlanInputs(
        rows: _spinRows,
        mode: BalanceMode.increaseSpeed,
        maxSpeedIncreasePct: 100,
        speeds: {Dept.finisher: 900},
        available: {Dept.finisher: 2, Dept.breaker: 2},
      ));
      expect(s.dept(Dept.finisher).setSpeed, 450);
      expect(s.dept(Dept.finisher).balancedSpeed, lessThanOrEqualTo(450 + 1e-9));
      expect(s.dept(Dept.breaker).balancedSpeed, lessThanOrEqualTo(500 + 1e-9));
      expect(s.dept(Dept.finisher).ok, isFalse);
      expect(s.warnings, isNotEmpty);
    });

    test('carded only: comber and lap former idle and OK', () {
      final s = _spin(const SpinPlanInputs(
          rows: [SpinRow(count: 30, quality: Quality.carded, frames: 5)]));
      expect(s.dept(Dept.comber).machinesInPlan, 0);
      expect(s.dept(Dept.comber).runSpeedPct, isNull);
      expect(s.dept(Dept.lapFormer).ok, isTrue);
      expect(s.averageCombedCount, isNull);
    });
  });

  group('invalid input gives a reason, never NaN or Infinity', () {
    test('New Mills', () {
      for (final bad in const [
        NewMillsInputs(rows: []),
        NewMillsInputs(rows: [NewMillsRow()]),
        NewMillsInputs(rows: [NewMillsRow(count: 40, bagsRequired: -1)]),
        NewMillsInputs(rows: [NewMillsRow(count: double.nan, bagsRequired: 1)]),
        NewMillsInputs(rows: [
          NewMillsRow(
              count: 0.1, application: Application.hosiery, bagsRequired: 1)
        ]),
        NewMillsInputs(rows: _seedRows, bagWeightLbs: 0),
        NewMillsInputs(rows: _seedRows, workingHours: 25),
        NewMillsInputs(rows: _seedRows, wasteMarginPct: 100),
        NewMillsInputs(rows: _seedRows, noilPct: -1),
        NewMillsInputs(rows: _seedRows, spindlesPerFrame: 0),
      ]) {
        final o = calculateNewMills(bad);
        expect(o.value, isNull);
        expect(o.error, isNotEmpty);
      }
    });

    test('Spin Plan', () {
      for (final bad in const [
        SpinPlanInputs(rows: []),
        SpinPlanInputs(rows: [SpinRow(count: 40)]),
        SpinPlanInputs(rows: [SpinRow(count: 40, frames: -2)]),
        SpinPlanInputs(rows: [SpinRow(count: 40, frames: 1, blend: 4)]),
        SpinPlanInputs(rows: _spinRows, cardEffPct: 89),
        SpinPlanInputs(rows: _spinRows, drawingEffPct: 0),
        SpinPlanInputs(rows: _spinRows, cardWastePct: 100),
        SpinPlanInputs(rows: _spinRows, speeds: {Dept.cards: 0}),
        SpinPlanInputs(rows: _spinRows, available: {Dept.cards: -1}),
        SpinPlanInputs(rows: _spinRows, maxSpeedIncreasePct: double.nan),
      ]) {
        final o = calculateSpinPlan(bad);
        expect(o.value, isNull);
        expect(o.error, isNotEmpty);
      }
    });
  });
}
