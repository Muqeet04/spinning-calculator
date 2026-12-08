/// plan.md section 10, Spin Plan (auto-balance), simplified: one machine type
/// per department, no per-cell overrides, no per-blend sub-rows.
library;

import 'dart:math' as math;

import 'department_chain.dart';

class SpinRow {
  final double? count;
  final Quality quality;
  final Application application;
  final int blend; // 1, 2 or 3
  final int? frames;
  final int? spindlesPerFrame;

  /// Null = prefilled from the reference table.
  final double? ops;

  const SpinRow({
    this.count,
    this.quality = Quality.combed,
    this.application = Application.warp,
    this.blend = 1,
    this.frames,
    this.spindlesPerFrame = defaultSpindlesPerFrame,
    this.ops,
  });
}

class SpinPlanInputs {
  final List<SpinRow> rows;
  final double bagWeightLbs;
  final double workingHours;
  final double blowRoomWastePct;
  final double cardWastePct;
  final BalanceMode mode;
  final double maxSpeedIncreasePct;
  final double blowRoomEffPct; // max 88
  final double cardEffPct; // max 88
  final double drawingEffPct;
  final double simplexEffPct;
  final double cardRatedKgPerHr; // wider cards
  final double noilPct;
  final bool newWinders, newFlyers, newCombers, newLapFormer, wideCards;

  /// Missing key = the system decides. Units: blowRoom lines; cards, breaker,
  /// finisher, comber, lapFormer machines; simplex FLYERS; ring and winder
  /// SPINDLES.
  final Map<Dept, int> available;

  /// Custom machine speed; missing key = standard. kg/hr for blowRoom and
  /// cards, m/min for drawing, lap former and winder, nips/min for comber,
  /// rpm for simplex. Ignored for ring (OPS sets ring output).
  final Map<Dept, double> speeds;

  const SpinPlanInputs({
    required this.rows,
    this.bagWeightLbs = 100,
    this.workingHours = 24,
    this.blowRoomWastePct = defaultWastePct,
    this.cardWastePct = defaultWastePct,
    this.mode = BalanceMode.reduceSpeed,
    this.maxSpeedIncreasePct = defaultMaxSpeedIncreasePct,
    this.blowRoomEffPct = 88,
    this.cardEffPct = 88,
    this.drawingEffPct = 85,
    this.simplexEffPct = 85,
    this.cardRatedKgPerHr = wideCardKgPerHr,
    this.noilPct = defaultNoilPct,
    this.newWinders = true,
    this.newFlyers = true,
    this.newCombers = true,
    this.newLapFormer = true,
    this.wideCards = true,
    this.available = const {},
    this.speeds = const {},
  });
}

class SpinRowResult {
  final SpinRow input;
  final double ops;
  final int totalSpindles;
  final double bagsPerDay;
  final double winderSpindles;
  final Map<Dept, double> requiredBags; // backward flow
  const SpinRowResult({
    required this.input,
    required this.ops,
    required this.totalSpindles,
    required this.bagsPerDay,
    required this.winderSpindles,
    required this.requiredBags,
  });
}

class DeptPlan {
  final Dept dept;
  final String unit; // what the three machine figures count
  final double requiredBags;
  final double machinesNeeded; // at set speed
  final int? available;
  final double machinesInPlan;
  final double? efficiencyPct; // null for ring, and winder with mixed quality
  final double? setSpeed; // null for ring
  final String speedUnit;

  /// Share of set speed, in percent; null when nothing runs. For breaker,
  /// finisher and simplex it is the busiest blend's.
  final double? runSpeedPct;
  final double actualBags;

  const DeptPlan({
    required this.dept,
    required this.unit,
    required this.requiredBags,
    required this.machinesNeeded,
    required this.available,
    required this.machinesInPlan,
    required this.efficiencyPct,
    required this.setSpeed,
    required this.speedUnit,
    required this.runSpeedPct,
    required this.actualBags,
  });

  String get label => deptLabels[dept]!;
  double? get balancedSpeed => setSpeed == null || runSpeedPct == null
      ? null
      : setSpeed! * runSpeedPct! / 100;
  double get diff => actualBags - requiredBags;
  bool get ok => diff > -1e-6;
}

class SpinPlan {
  final List<SpinRowResult> rows;
  final double combedBags, cardedBags, totalBags;
  final int totalFrames, totalSpindles;
  final double winderSpindlesNeeded;
  final double averageCount;
  final double? averageCombedCount, averageCardedCount;
  final Map<int, double> blendBags; // keys 1, 2, 3
  final double cardOutputKgPerDay, cardFeedKgPerDay, blowRoomFeedKgPerDay;
  final double combinedWastePct;

  /// Blow room first, winder last.
  final List<DeptPlan> departments;
  final List<String> warnings;

  const SpinPlan({
    required this.rows,
    required this.combedBags,
    required this.cardedBags,
    required this.totalBags,
    required this.totalFrames,
    required this.totalSpindles,
    required this.winderSpindlesNeeded,
    required this.averageCount,
    required this.averageCombedCount,
    required this.averageCardedCount,
    required this.blendBags,
    required this.cardOutputKgPerDay,
    required this.cardFeedKgPerDay,
    required this.blowRoomFeedKgPerDay,
    required this.combinedWastePct,
    required this.departments,
    required this.warnings,
  });

  DeptPlan dept(Dept d) => departments.firstWhere((p) => p.dept == d);
}

/// [load] is (required bags, machines needed at set speed), one entry per group
/// that needs its own machines. [available] is in machines.
({double needed, double inPlan, double? run, double actual}) _balance(
  List<(double, double)> load, {
  required BalanceMode mode,
  required double maxFactor,
  required double? available,
}) {
  final needed = load.fold(0.0, (a, g) => a + g.$2);
  final List<double> machines;
  if (available == null) {
    machines = [for (final g in load) machinesFor(g.$2, mode, maxFactor)];
  } else if (load.length == 1) {
    machines = [available];
  } else {
    // Whole machines: one each (if enough), the rest in proportion to need,
    // then the remainder (at most one per group) to the busiest.
    final base = available >= load.length ? 1.0 : 0.0;
    final spare = available - base * load.length;
    machines = [
      for (final g in load) base + (spare * g.$2 / needed).floorToDouble()
    ];
    double pressure(int k) =>
        machines[k] == 0 ? double.infinity : load[k].$2 / machines[k];
    for (var left = available - machines.fold(0.0, (a, m) => a + m);
        left >= 1;
        left--) {
      var best = 0;
      for (var k = 1; k < load.length; k++) {
        final a = pressure(k), b = pressure(best);
        if (a > b || (a == b && load[k].$2 > load[best].$2)) best = k;
      }
      machines[best]++;
    }
  }

  double? run;
  var actual = 0.0;
  for (final (k, (bags, need)) in load.indexed) {
    if (need <= 0 || machines[k] <= 0) continue;
    final speed = math.min(need / machines[k], maxFactor);
    run = math.max(run ?? 0, speed);
    actual += bags * math.min(1, machines[k] * speed / need);
  }
  return (
    needed: needed,
    inPlan: available ?? machines.fold(0.0, (a, m) => a + m),
    run: run,
    actual: actual,
  );
}

Outcome<SpinPlan> calculateSpinPlan(SpinPlanInputs i) {
  String? eff(String name, double v, double max) =>
      (v > 0 && v <= max) ? checkPositive(name, v) : '$name must be above 0 and at most $max.';
  final error = firstError([
    if (i.rows.isEmpty) 'Add at least one count.',
    checkPositive('Bag weight', i.bagWeightLbs),
    checkPositive('Working hours', i.workingHours),
    if (i.workingHours > 24) 'Working hours cannot exceed 24.',
    checkPct('Blow room waste %', i.blowRoomWastePct),
    checkPct('Card waste %', i.cardWastePct),
    checkPct('Noil %', i.noilPct),
    if (!(i.maxSpeedIncreasePct >= 0 && i.maxSpeedIncreasePct <= 100))
      'Max speed increase % must be from 0 to 100.',
    eff('Blow room efficiency %', i.blowRoomEffPct, 88),
    eff('Card efficiency %', i.cardEffPct, 88),
    eff('Drawing efficiency %', i.drawingEffPct, 100),
    eff('Simplex efficiency %', i.simplexEffPct, 100),
    checkPositive('Card rated production', i.cardRatedKgPerHr),
    for (final e in i.speeds.entries)
      checkPositive('${deptLabels[e.key]} speed', e.value),
    for (final e in i.available.entries)
      if (e.value < 0 || e.value > 1e9) '${deptLabels[e.key]}: available cannot be ${e.value}.',
    for (final (n, r) in i.rows.indexed) ...[
      checkPositive('Row ${n + 1}: count', r.count),
      checkPositive('Row ${n + 1}: frames', r.frames),
      checkPositive('Row ${n + 1}: spindles/frame', r.spindlesPerFrame),
      if (r.ops != null) checkPositive('Row ${n + 1}: OPS', r.ops),
      if (r.count != null && r.count! <= 0.2) 'Row ${n + 1}: count must be above 0.2.',
      if (r.blend < 1 || r.blend > 3) 'Row ${n + 1}: blend must be 1, 2 or 3.',
    ],
  ]);
  if (error != null) return Outcome.invalid(error);

  final warnings = <String>[];
  double speedOf(Dept d, double standard) => i.speeds[d] ?? standard;
  double drawingSpeed(Dept d, double cap) {
    final s = speedOf(d, cap);
    if (s > cap) warnings.add('${deptLabels[d]} speed is limited to $cap m/min.');
    return math.min(s, cap);
  }

  final speed = <Dept, double>{
    Dept.blowRoom: speedOf(Dept.blowRoom, blowRoomLineKgPerHr),
    Dept.cards: speedOf(
        Dept.cards, i.wideCards ? i.cardRatedKgPerHr : narrowCardKgPerHr),
    Dept.breaker: drawingSpeed(Dept.breaker, breakerMaxSpeed),
    Dept.lapFormer:
        speedOf(Dept.lapFormer, i.newLapFormer ? newLapSpeed : oldLapSpeed),
    Dept.comber: speedOf(Dept.comber, i.newCombers ? 500 : oldCombNips),
    Dept.finisher: drawingSpeed(Dept.finisher, finisherMaxSpeed),
    Dept.simplex: speedOf(Dept.simplex, i.newFlyers ? newFlyerRpm : oldFlyerRpm),
    Dept.winder:
        speedOf(Dept.winder, i.newWinders ? newWinderSpeed : oldWinderSpeed),
  };

  final rows = <SpinRowResult>[];
  for (final (n, r) in i.rows.indexed) {
    final table = opsReference[r.quality]!;
    if (r.ops == null && !inTable(table, r.count!)) {
      warnings.add('Row ${n + 1}: count is outside the OPS table; '
          'the nearest OPS is used.');
    }
    final ops = r.ops ?? interpolate(table, r.count!);
    final bags = r.frames! *
        ringBagsPerFrame(
            ops: ops,
            spindlesPerFrame: r.spindlesPerFrame!,
            hours: i.workingHours,
            bagLbs: i.bagWeightLbs);
    final lbsPerSpindle = winderLbsPerSpindle(
        speed: speed[Dept.winder]!,
        hours: i.workingHours,
        efficiency: winderEfficiency[r.quality]!,
        count: actualCount(r.count!, r.application));
    rows.add(SpinRowResult(
      input: r,
      ops: ops,
      totalSpindles: r.frames! * r.spindlesPerFrame!,
      bagsPerDay: bags,
      winderSpindles: bags * i.bagWeightLbs / lbsPerSpindle,
      requiredBags: backwardFlow(bags, r.quality, noilPct: i.noilPct),
    ));
  }

  double sum(double Function(SpinRowResult) f, [Quality? q]) => rows.fold(
      0, (a, r) => a + (q == null || r.input.quality == q ? f(r) : 0));
  final totalBags = sum((r) => r.bagsPerDay);
  // Production-weighted: total bags / sum(bags / count).
  double? average([Quality? q]) {
    final bags = sum((r) => r.bagsPerDay, q);
    return bags == 0 ? null : bags / sum((r) => r.bagsPerDay / r.input.count!, q);
  }

  final bagKg = i.bagWeightLbs * 0.4536;
  final cardBags = sum((r) => r.requiredBags[Dept.cards]!);
  final cardFeedBags = cardBags / (1 - i.cardWastePct / 100);
  final blowRoomBags = cardFeedBags / (1 - i.blowRoomWastePct / 100);
  final totalSpindles = rows.fold(0, (a, r) => a + r.totalSpindles);
  final increase = 1 + i.maxSpeedIncreasePct / 100;

  /// Bags/machine/day for one row.
  double capacity(Dept d, Quality q) {
    final s = speed[d]!;
    return switch (d) {
      Dept.breaker || Dept.finisher => drawingBagsPerMachine(hours: i.workingHours, 
          grainsPerYd: sliverGrainsPerYd[q]!,
          speed: s,
          efficiency: i.drawingEffPct / 100,
          bagLbs: i.bagWeightLbs),
      Dept.simplex => simplexBagsPerMachine(hours: i.workingHours, 
          flyerRpm: s,
          tpi: rovingTpi[q]!,
          efficiency: i.simplexEffPct / 100,
          hank: rovingHank[q]!,
          bagLbs: i.bagWeightLbs),
      Dept.comber => comberBagsPerMachine(hours: i.workingHours, 
          nips: s, noilPct: i.noilPct, bagLbs: i.bagWeightLbs),
      Dept.lapFormer => lapBagsPerMachine(hours: i.workingHours, speed: s, bagLbs: i.bagWeightLbs),
      Dept.cards => s * (i.cardEffPct / 100) * i.workingHours / bagKg,
      Dept.blowRoom => s * (i.blowRoomEffPct / 100) * i.workingHours / bagKg,
      Dept.ring || Dept.winder => throw StateError('planned in spindles'),
    };
  }

  DeptPlan plan(Dept d) {
    // Breaker, finisher and simplex: whole machines, planned per blend.
    final perBlend =
        d == Dept.breaker || d == Dept.finisher || d == Dept.simplex;
    var mode = i.mode;
    if (perBlend && mode == BalanceMode.decimalMachines) {
      mode = BalanceMode.reduceSpeed;
    }
    final maxFactor = switch (d) {
      Dept.breaker => math.min(increase, breakerMaxSpeed / speed[d]!),
      Dept.finisher => math.min(increase, finisherMaxSpeed / speed[d]!),
      _ => increase,
    };
    // Machine figures are shown in flyers for simplex.
    final scale = d == Dept.simplex ? simplexSpindlesPerMachine : 1;
    final avail = i.available[d];

    final double required;
    final List<(double, double)> load;
    switch (d) {
      case Dept.ring:
        required = totalBags;
        load = [(totalBags, totalSpindles.toDouble())];
      case Dept.winder:
        required = totalBags;
        load = [(totalBags, sum((r) => r.winderSpindles))];
      case Dept.blowRoom:
        required = blowRoomBags;
        load = [(required, required / capacity(d, Quality.combed))];
      default:
        required = sum((r) => r.requiredBags[d] ?? 0);
        double needed(int? blend) => sum((r) =>
            r.requiredBags[d] == null || (blend != null && r.input.blend != blend)
                ? 0
                : r.requiredBags[d]! / capacity(d, r.input.quality));
        load = perBlend
            ? [
                for (final b in {for (final r in rows) r.input.blend})
                  (
                    sum((r) => r.input.blend == b ? r.requiredBags[d]! : 0),
                    needed(b)
                  ),
              ]
            : [(required, needed(null))];
    }

    // Ring spindles are the ones entered, unless fewer/more are available.
    final b = _balance(
      load,
      mode: d == Dept.ring ? BalanceMode.decimalMachines : mode,
      maxFactor: maxFactor,
      available: avail == null ? null : (avail ~/ scale).toDouble(),
    );
    final winderEffs = {for (final r in rows) winderEfficiency[r.input.quality]!};

    return DeptPlan(
      dept: d,
      unit: switch (d) {
        Dept.blowRoom => 'lines',
        Dept.simplex => 'flyers',
        Dept.ring || Dept.winder => 'spindles',
        _ => 'machines',
      },
      requiredBags: required,
      machinesNeeded: b.needed * scale,
      available: avail,
      machinesInPlan: b.inPlan * scale,
      efficiencyPct: switch (d) {
        Dept.blowRoom => i.blowRoomEffPct,
        Dept.cards => i.cardEffPct,
        Dept.breaker || Dept.finisher => i.drawingEffPct,
        Dept.simplex => i.simplexEffPct,
        Dept.comber => combEfficiency * 100,
        Dept.lapFormer => lapEfficiency * 100,
        Dept.winder => winderEffs.length == 1 ? winderEffs.first * 100 : null,
        Dept.ring => null,
      },
      setSpeed: speed[d],
      speedUnit: switch (d) {
        Dept.blowRoom || Dept.cards => 'kg/hr',
        Dept.simplex => 'rpm',
        Dept.comber => 'nips/min',
        Dept.ring => '',
        _ => 'm/min',
      },
      runSpeedPct: b.run == null ? null : b.run! * 100,
      actualBags: b.actual,
    );
  }

  return Outcome.ok(SpinPlan(
    rows: List.unmodifiable(rows),
    combedBags: sum((r) => r.bagsPerDay, Quality.combed),
    cardedBags: sum((r) => r.bagsPerDay, Quality.carded),
    totalBags: totalBags,
    totalFrames: rows.fold(0, (a, r) => a + r.input.frames!),
    totalSpindles: totalSpindles,
    winderSpindlesNeeded: sum((r) => r.winderSpindles),
    averageCount: average()!,
    averageCombedCount: average(Quality.combed),
    averageCardedCount: average(Quality.carded),
    blendBags: {
      for (final b in [1, 2, 3])
        b: sum((r) => r.input.blend == b ? r.bagsPerDay : 0),
    },
    cardOutputKgPerDay: cardBags * bagKg,
    cardFeedKgPerDay: cardFeedBags * bagKg,
    blowRoomFeedKgPerDay: blowRoomBags * bagKg,
    combinedWastePct:
        (1 - (1 - i.cardWastePct / 100) * (1 - i.blowRoomWastePct / 100)) * 100,
    departments: [for (final d in Dept.values) plan(d)],
    warnings: List.unmodifiable(warnings),
  ));
}
