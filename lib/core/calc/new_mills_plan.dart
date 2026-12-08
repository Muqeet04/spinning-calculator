/// plan.md section 9, New Mills Plan.
library;

import 'dart:math' as math;

import 'department_chain.dart';

class NewMillsRow {
  final Quality quality;
  final Application application;
  final double? count;
  final double? bagsRequired;

  /// Null = OPS is calculated.
  final double? manualOps;

  const NewMillsRow({
    this.quality = Quality.combed,
    this.application = Application.warp,
    this.count,
    this.bagsRequired,
    this.manualOps,
  });
}

class NewMillsInputs {
  final List<NewMillsRow> rows;
  final int spindlesPerFrame;
  final bool wideCards;
  final bool newFlyers;
  final bool newCombers;
  final bool newLapFormer;
  final bool newWinders;
  final double bagWeightLbs;
  final double workingHours;

  /// false = "Reducing speed (whole machines)".
  final bool decimalMachines;
  final bool twoBlends;
  final double wasteMarginPct;
  final double noilPct;

  const NewMillsInputs({
    required this.rows,
    this.spindlesPerFrame = defaultSpindlesPerFrame,
    this.wideCards = true,
    this.newFlyers = true,
    this.newCombers = true,
    this.newLapFormer = true,
    this.newWinders = true,
    this.bagWeightLbs = 100,
    this.workingHours = 24,
    this.decimalMachines = false,
    this.twoBlends = false,
    this.wasteMarginPct = defaultWastePct,
    this.noilPct = defaultNoilPct,
  });
}

/// One department's work for one count row.
class DeptLoad {
  final double requiredBags;
  final double bagsPerMachine;

  /// At set speed, with decimals.
  final double machinesRequired;
  final double machinesUsed;

  /// rpm for simplex, nips/min for comber, otherwise m/min.
  final double setSpeed;
  final double runSpeed;
  final double actualBags;

  const DeptLoad({
    required this.requiredBags,
    required this.bagsPerMachine,
    required this.machinesRequired,
    required this.machinesUsed,
    required this.setSpeed,
    required this.runSpeed,
    required this.actualBags,
  });
}

class NewMillsRowResult {
  final NewMillsRow input;
  final double aCount, tm, tpi, spindleSpeed, ringEfficiency, ops, bagsPerFrame;
  final double framesRequired, ringSpindlesRequired, actualRingBags;
  final double framesUsed, runOps, runSpindleSpeed;
  final double winderSpeed, winderEfficiency, lbsPerWinderSpindle;
  final double winderSpindlesRequired, winderSpindlesUsed, actualWinderBags;
  final double runWinderSpeed;

  /// simplex, finisher, comber, lapFormer, breaker (carded: no comber/lap).
  final Map<Dept, DeptLoad> loads;
  final double cardBags;

  const NewMillsRowResult({
    required this.input,
    required this.aCount,
    required this.tm,
    required this.tpi,
    required this.spindleSpeed,
    required this.ringEfficiency,
    required this.ops,
    required this.bagsPerFrame,
    required this.framesRequired,
    required this.ringSpindlesRequired,
    required this.actualRingBags,
    required this.framesUsed,
    required this.runOps,
    required this.runSpindleSpeed,
    required this.winderSpeed,
    required this.winderEfficiency,
    required this.lbsPerWinderSpindle,
    required this.winderSpindlesRequired,
    required this.winderSpindlesUsed,
    required this.actualWinderBags,
    required this.runWinderSpeed,
    required this.loads,
    required this.cardBags,
  });

  double get simplexFlyers =>
      loads[Dept.simplex]!.machinesUsed * simplexSpindlesPerMachine;
}

class SummaryLine {
  final String label;
  final double? machines;
  final double requiredBags;
  final double actualBags;
  const SummaryLine(this.label, this.machines, this.requiredBags, this.actualBags);
  double get difference => actualBags - requiredBags;
}

class NewMillsPlan {
  final List<NewMillsRowResult> rows;
  final double combedBags, cardedBags, totalBags;
  final double framesRequired, framesUsed, ringSpindlesRequired;
  final double winderSpindlesRequired, actualRingBags, actualWinderBags;

  final double cardBags, cardKgPerHr, cardKgPerDay;
  final double blowRoomKgPerDay, blowRoomThroughputKgPerHr;
  final int blowRoomLines;
  final double beatingPoints;
  final int foreignParticleSeparators;

  final double cardCapacityKgPerHr, cardsRequired, cardsUsed, runOutputPerCardKgPerHr;

  final List<SummaryLine> summary;
  final List<String> warnings;

  const NewMillsPlan({
    required this.rows,
    required this.combedBags,
    required this.cardedBags,
    required this.totalBags,
    required this.framesRequired,
    required this.framesUsed,
    required this.ringSpindlesRequired,
    required this.winderSpindlesRequired,
    required this.actualRingBags,
    required this.actualWinderBags,
    required this.cardBags,
    required this.cardKgPerHr,
    required this.cardKgPerDay,
    required this.blowRoomKgPerDay,
    required this.blowRoomThroughputKgPerHr,
    required this.blowRoomLines,
    required this.beatingPoints,
    required this.foreignParticleSeparators,
    required this.cardCapacityKgPerHr,
    required this.cardsRequired,
    required this.cardsUsed,
    required this.runOutputPerCardKgPerHr,
    required this.summary,
    required this.warnings,
  });
}

Outcome<NewMillsPlan> calculateNewMills(NewMillsInputs i) {
  final error = firstError([
    if (i.rows.isEmpty) 'Add at least one count.',
    checkPositive('Spindles/frame', i.spindlesPerFrame),
    checkPositive('Bag weight', i.bagWeightLbs),
    checkPositive('Working hours', i.workingHours),
    if (i.workingHours > 24) 'Working hours cannot exceed 24.',
    checkPct('Waste margin %', i.wasteMarginPct),
    checkPct('Noil %', i.noilPct),
    for (final (n, r) in i.rows.indexed) ...[
      checkPositive('Row ${n + 1}: count', r.count),
      checkPositive('Row ${n + 1}: bags required', r.bagsRequired),
      if (r.manualOps != null) checkPositive('Row ${n + 1}: OPS', r.manualOps),
      if (r.count != null && r.count! <= 0.2) 'Row ${n + 1}: count must be above 0.2.',
    ],
  ]);
  if (error != null) return Outcome.invalid(error);

  final mode = i.decimalMachines ? BalanceMode.decimalMachines : BalanceMode.reduceSpeed;
  final warnings = <String>[];
  final rows = <NewMillsRowResult>[];

  for (final (n, r) in i.rows.indexed) {
    final count = r.count!, bags = r.bagsRequired!, q = r.quality;
    final tmTable = twistMultipliers[(q, r.application)]!;
    if (!inTable(tmTable, count) || !inTable(spindleSpeeds, count)) {
      warnings.add('Row ${n + 1}: count is outside the reference table; '
          'the nearest TM and spindle speed are used.');
    }

    final aCount = actualCount(count, r.application);
    final tm = interpolate(tmTable, count);
    final tpi = tm * math.sqrt(aCount);
    final eff = ringEfficiency[q]!;
    final tableRpm = interpolate(spindleSpeeds, count);
    final calcOps = ringOps(rpm: tableRpm, efficiency: eff, tpi: tpi, count: aCount);
    final ops = r.manualOps ?? calcOps;
    // A manual OPS implies its own spindle speed.
    final rpm = tableRpm * ops / calcOps;

    final perFrame = ringBagsPerFrame(
        ops: ops,
        spindlesPerFrame: i.spindlesPerFrame,
        hours: i.workingHours,
        bagLbs: i.bagWeightLbs);
    final frames = bags / perFrame;
    final framesUsed = machinesFor(frames, mode);
    final ringRun = frames / framesUsed;

    final wSpeed = i.newWinders ? newWinderSpeed : oldWinderSpeed;
    final wEff = winderEfficiency[q]!;
    final lbs = winderLbsPerSpindle(
        speed: wSpeed, hours: i.workingHours, efficiency: wEff, count: aCount);
    final winders = bags * i.bagWeightLbs / lbs;
    final windersUsed = machinesFor(winders, mode);

    final flow = backwardFlow(bags, q, noilPct: i.noilPct);
    DeptLoad load(Dept d, double perMachine, double speed) {
      final needed = flow[d]! / perMachine;
      final used = machinesFor(needed, mode);
      final run = needed / used;
      return DeptLoad(
        requiredBags: flow[d]!,
        bagsPerMachine: perMachine,
        machinesRequired: needed,
        machinesUsed: used,
        setSpeed: speed,
        runSpeed: speed * run,
        actualBags: used * perMachine * run,
      );
    }

    DeptLoad drawing(Dept d, double speed) => load(
        d,
        drawingBagsPerMachine(hours: i.workingHours, 
            grainsPerYd: sliverGrainsPerYd[q]!,
            speed: speed,
            efficiency: drawingEfficiency,
            bagLbs: i.bagWeightLbs),
        speed);

    final flyer = i.newFlyers ? newFlyerRpm : oldFlyerRpm;
    final nips = !i.newCombers ? oldCombNips : (count <= 36 ? 500.0 : 475.0);
    final lapSpeed = i.newLapFormer ? newLapSpeed : oldLapSpeed;

    rows.add(NewMillsRowResult(
      input: r,
      aCount: aCount,
      tm: tm,
      tpi: tpi,
      spindleSpeed: rpm,
      ringEfficiency: eff,
      ops: ops,
      bagsPerFrame: perFrame,
      framesRequired: frames,
      ringSpindlesRequired: frames * i.spindlesPerFrame,
      actualRingBags: framesUsed * perFrame * ringRun,
      framesUsed: framesUsed,
      runOps: ops * ringRun,
      runSpindleSpeed: rpm * ringRun,
      winderSpeed: wSpeed,
      winderEfficiency: wEff,
      lbsPerWinderSpindle: lbs,
      winderSpindlesRequired: winders,
      winderSpindlesUsed: windersUsed,
      actualWinderBags: bags,
      runWinderSpeed: wSpeed * winders / windersUsed,
      loads: {
        Dept.simplex: load(
            Dept.simplex,
            simplexBagsPerMachine(hours: i.workingHours, 
                flyerRpm: flyer,
                tpi: rovingTpi[q]!,
                efficiency: simplexEfficiency[q]!,
                hank: rovingHank[q]!,
                bagLbs: i.bagWeightLbs),
            flyer),
        Dept.finisher: drawing(Dept.finisher, finisherMaxSpeed),
        if (q == Quality.combed) ...{
          Dept.comber: load(
              Dept.comber,
              comberBagsPerMachine(hours: i.workingHours, 
                  nips: nips, noilPct: i.noilPct, bagLbs: i.bagWeightLbs),
              nips),
          Dept.lapFormer: load(
              Dept.lapFormer,
              lapBagsPerMachine(hours: i.workingHours, speed: lapSpeed, bagLbs: i.bagWeightLbs),
              lapSpeed),
        },
        Dept.breaker: drawing(Dept.breaker, breakerMaxSpeed),
      },
      cardBags: flow[Dept.cards]!,
    ));
  }

  double sum(double Function(NewMillsRowResult) f) =>
      rows.fold(0, (a, r) => a + f(r));
  double bagsOf(Quality q) =>
      sum((r) => r.input.quality == q ? r.input.bagsRequired! : 0);

  final totalBags = sum((r) => r.input.bagsRequired!);
  final cardBags = sum((r) => r.cardBags);
  final cardKgDay = cardBags * i.bagWeightLbs * 0.4536;
  final cardKgHr = cardKgDay / i.workingHours;
  final keep = 1 - i.wasteMarginPct / 100;
  final throughput = cardKgHr / keep;
  final lines = math.max(
      i.twoBlends ? 2 : 1, roundUp(throughput / blowRoomLineKgPerHr).toInt());
  final capacity = i.wideCards ? wideCardKgPerHr : narrowCardKgPerHr;
  final cards = cardKgHr / capacity;
  final cardsUsed = machinesFor(cards, mode);
  final blowRoomBags = cardBags / keep;

  SummaryLine dept(Dept d, String label, [double scale = 1]) {
    var machines = 0.0, required = 0.0, actual = 0.0;
    for (final r in rows) {
      final l = r.loads[d];
      if (l == null) continue;
      machines += l.machinesUsed;
      required += l.requiredBags;
      actual += l.actualBags;
    }
    return SummaryLine(label, machines * scale, required, actual);
  }

  final framesUsed = sum((r) => r.framesUsed);
  final ringSpindles = sum((r) => r.ringSpindlesRequired);
  final winderSpindles = sum((r) => r.winderSpindlesRequired);
  final actualRing = sum((r) => r.actualRingBags);
  final actualWinder = sum((r) => r.actualWinderBags);

  return Outcome.ok(NewMillsPlan(
    rows: List.unmodifiable(rows),
    combedBags: bagsOf(Quality.combed),
    cardedBags: bagsOf(Quality.carded),
    totalBags: totalBags,
    framesRequired: sum((r) => r.framesRequired),
    framesUsed: framesUsed,
    ringSpindlesRequired: ringSpindles,
    winderSpindlesRequired: winderSpindles,
    actualRingBags: actualRing,
    actualWinderBags: actualWinder,
    cardBags: cardBags,
    cardKgPerHr: cardKgHr,
    cardKgPerDay: cardKgDay,
    blowRoomKgPerDay: cardKgDay / keep,
    blowRoomThroughputKgPerHr: throughput,
    blowRoomLines: lines,
    beatingPoints: lines * 2.5,
    foreignParticleSeparators: lines,
    cardCapacityKgPerHr: capacity,
    cardsRequired: cards,
    cardsUsed: cardsUsed,
    runOutputPerCardKgPerHr: cardKgHr / cardsUsed,
    summary: [
      SummaryLine('Total bags', null, totalBags, actualWinder),
      SummaryLine('Ring frames', framesUsed, totalBags, actualRing),
      SummaryLine('Ring spindles', ringSpindles, totalBags, actualRing),
      SummaryLine('Autocone spindles', sum((r) => r.winderSpindlesUsed),
          totalBags, actualWinder),
      dept(Dept.simplex, 'Simplex (flyers)', simplexSpindlesPerMachine.toDouble()),
      dept(Dept.finisher, 'Finisher drawing'),
      dept(Dept.comber, 'Comber'),
      dept(Dept.lapFormer, 'Lap former'),
      dept(Dept.breaker, 'Breaker drawing'),
      SummaryLine('Cards', cardsUsed, cardBags, cardBags),
      SummaryLine('Blow room lines (${lines * 2.5} beating points)',
          lines.toDouble(), blowRoomBags, blowRoomBags),
    ],
    warnings: List.unmodifiable(warnings),
  ));
}
