/// Shared by the New Mills Plan and the Spin Plan (plan.md sections 9 and 10).
/// Efficiencies here are fractions (0.85); planner inputs named `...Pct` are percent.
library;

import 'dart:math' as math;

enum Quality { combed, carded }

enum Application { warp, hosiery }

enum Dept { blowRoom, cards, breaker, lapFormer, comber, finisher, simplex, ring, winder }

const deptLabels = <Dept, String>{
  Dept.blowRoom: 'Blow room lines',
  Dept.cards: 'Cards',
  Dept.breaker: 'Breaker drawing',
  Dept.lapFormer: 'Lap former',
  Dept.comber: 'Comber',
  Dept.finisher: 'Finisher drawing',
  Dept.simplex: 'Simplex',
  Dept.ring: 'Ring frames',
  Dept.winder: 'Autocone winders',
};

/// A planner result: exactly one of [value] and [error] is non-null.
class Outcome<T> {
  final T? value;
  final String? error;
  const Outcome.ok(T this.value) : error = null;
  const Outcome.invalid(String this.error) : value = null;
  bool get isValid => error == null;
}

// ===========================================================================
// PLACEHOLDER REFERENCE DATA: replace with the mill's real numbers.
// [plan]   = seed value from plan.md (takes precedence)
// [json]   = copied from assets/data/production_reference.json
// [chosen] = in neither source; invented placeholder
// ===========================================================================

/// Twist multiplier by nominal count. [json] except where marked [plan].
const twistMultipliers = <(Quality, Application), Map<int, double>>{
  (Quality.combed, Application.warp): {
    20: 4.11, 24: 4.00, 30: 3.85, 34: 3.76, 40: 3.60 /* [plan] */, 50: 3.60,
    60: 3.60, 70: 3.60, 80: 3.60,
  },
  (Quality.combed, Application.hosiery): {
    20: 3.80, 24: 3.70, 30: 3.60, 34: 3.55, 40: 3.50, 50: 3.45, 60: 3.45,
    70: 3.45, 80: 3.45,
  },
  (Quality.carded, Application.warp): {
    20: 4.30, 24: 4.15, 30: 3.85 /* [plan] */, 34: 3.90, 40: 3.80, 50: 3.75,
    60: 3.75,
  },
  (Quality.carded, Application.hosiery): {
    20: 4.00, 24: 3.90, 30: 3.75, 34: 3.65, 40: 3.55, 50: 3.50, 60: 3.50,
  },
};

/// Ring spindle rpm by count. [json]; 30 and 40 agree with [plan].
const spindleSpeeds = <int, double>{
  20: 15500, 24: 17500, 30: 19500, 34: 20500, 40: 23000, 50: 22000, 60: 21000,
  70: 19500, 80: 18000,
};

/// Ounces/spindle/8 h shift. [json]; the 40s values agree with [plan].
const opsReference = <Quality, Map<int, double>>{
  Quality.combed: {
    20: 11.50, 24: 10.20, 30: 8.50, 34: 7.60, 40: 6.02, 50: 4.50, 60: 3.40,
    70: 2.60, 80: 2.00,
  },
  Quality.carded: {
    20: 12.50, 24: 11.00, 30: 9.20, 34: 8.20, 40: 7.35, 50: 5.50, 60: 4.20,
  },
};

// [plan] seeds, given for 40s combed / 30s carded and applied to every count.
const ringEfficiency = {Quality.combed: 0.95, Quality.carded: 0.94};
const winderEfficiency = {Quality.combed: 0.68, Quality.carded: 0.66};
const rovingHank = {Quality.combed: 0.95, Quality.carded: 0.75};
const rovingTpi = {Quality.combed: 1.3, Quality.carded: 1.05};
const simplexEfficiency = {Quality.combed: 0.88, Quality.carded: 0.86};
const sliverGrainsPerYd = {Quality.combed: 60.0, Quality.carded: 70.0};

// [plan]
const drawingEfficiency = 0.85;
const finisherMaxSpeed = 450.0; // m/min, also the standard speed
const breakerMaxSpeed = 500.0; // m/min, also the standard speed
const newFlyerRpm = 1200.0;
const simplexSpindlesPerMachine = 144;
const lapGrains = 1000.0;
const combFeedMm = 5.2;
const defaultNoilPct = 18.0;
const combEfficiency = 0.88;
const lapEfficiency = 0.6;
const newLapSpeed = 150.0;
const oldLapSpeed = 100.0;
const newWinderSpeed = 1400.0;
const oldWinderSpeed = 1000.0;
const wideCardKgPerHr = 100.0;
const narrowCardKgPerHr = 55.0;
const blowRoomLineKgPerHr = 1000.0;

// [chosen]
const oldFlyerRpm = 900.0;
const oldCombNips = 350.0; // old combers also assume the 5.2 mm feed
const defaultSpindlesPerFrame = 1824; // plan.md's ring-doff default
const defaultWastePct = 5.0;
const defaultMaxSpeedIncreasePct = 5.0;
// ===================== END PLACEHOLDER REFERENCE DATA ======================

/// Linear interpolation; holds the end value outside the table.
double interpolate(Map<int, double> table, double x) {
  final keys = table.keys.toList()..sort();
  if (x <= keys.first) return table[keys.first]!;
  for (var i = 1; i < keys.length; i++) {
    if (x <= keys[i]) {
      final a = keys[i - 1], b = keys[i];
      return table[a]! + (table[b]! - table[a]!) * (x - a) / (b - a);
    }
  }
  return table[keys.last]!;
}

bool inTable(Map<int, double> table, double x) =>
    x >= table.keys.reduce(math.min) && x <= table.keys.reduce(math.max);

// ------------------------------- Backward flow -----------------------------

typedef ChainStep = ({
  Dept dept,
  bool combedOnly,
  double Function(Map<Dept, double> bags, bool combed, double noilPct) bags,
});

/// The department chain, ring backwards. Order matters: each step reads
/// bags already produced by an earlier one.
final List<ChainStep> departmentChain = [
  (dept: Dept.winder, combedOnly: false, bags: (b, c, n) => b[Dept.ring]!),
  (dept: Dept.simplex, combedOnly: false, bags: (b, c, n) => b[Dept.ring]! * 1.03),
  (dept: Dept.finisher, combedOnly: false, bags: (b, c, n) => b[Dept.simplex]! * 1.01),
  (dept: Dept.comber, combedOnly: true, bags: (b, c, n) => b[Dept.finisher]! * 1.01),
  (
    dept: Dept.lapFormer,
    combedOnly: true,
    bags: (b, c, n) => b[Dept.comber]! / 0.84 * n / 100 + b[Dept.comber]!,
  ),
  (
    dept: Dept.breaker,
    combedOnly: false,
    bags: (b, c, n) => b[c ? Dept.lapFormer : Dept.finisher]! * 1.01,
  ),
  (dept: Dept.cards, combedOnly: false, bags: (b, c, n) => b[Dept.breaker]! * 1.01),
];

/// Required bags/day per department. Carded has no comber or lap former entry.
Map<Dept, double> backwardFlow(double ringBags, Quality quality,
    {double noilPct = defaultNoilPct}) {
  final combed = quality == Quality.combed;
  final bags = <Dept, double>{Dept.ring: ringBags};
  for (final step in departmentChain) {
    if (step.combedOnly && !combed) continue;
    bags[step.dept] = step.bags(bags, combed, noilPct);
  }
  return bags;
}

// ----------------------------- Machine formulas ----------------------------
// The "/100" of plan.md's per-machine formulas is the 100 lb bag, so it follows
// [bagLbs]; otherwise capacity and required bags would be in different units.
// The 24 h day is literal in plan.md and does NOT follow working hours.

const _minutesPerDay = 60 * 24;

double actualCount(double count, Application application) =>
    application == Application.warp ? count + 0.5 : count - 0.2;

/// OPS for an 8 h shift.
double ringOps(
        {required double rpm,
        required double efficiency,
        required double tpi,
        required double count}) =>
    rpm * 60 * 8 * efficiency / (tpi * 36 * count * 840) * 16;

double ringBagsPerFrame(
        {required double ops,
        required int spindlesPerFrame,
        required double hours,
        required double bagLbs}) =>
    spindlesPerFrame * (ops / 16) * (hours / 8) / bagLbs;

double winderLbsPerSpindle(
        {required double speed,
        required double hours,
        required double efficiency,
        required double count}) =>
    speed * 1.0936 * (hours * 60) * efficiency / (count * 840);

double simplexBagsPerMachine(
        {required double flyerRpm,
        required double tpi,
        required double efficiency,
        required double hank,
        required double bagLbs}) =>
    flyerRpm / tpi / 36 / 840 * _minutesPerDay * efficiency / hank *
    simplexSpindlesPerMachine / bagLbs;

double drawingBagsPerMachine(
        {required double grainsPerYd,
        required double speed,
        required double efficiency,
        required double bagLbs}) =>
    _minutesPerDay * 1.0936 / 840 / (8.33 / grainsPerYd) / bagLbs * speed * efficiency;

double comberBagsPerMachine(
        {required double nips, required double noilPct, required double bagLbs}) =>
    _minutesPerDay * combEfficiency * combFeedMm / 1000 / 1.05 * lapGrains / 7000 *
    nips * 8 / bagLbs * (100 - noilPct) / 100;

double lapBagsPerMachine({required double speed, required double bagLbs}) =>
    _minutesPerDay * 1.0936 * lapGrains / 7000 * lapEfficiency * speed / bagLbs;

// --------------------------------- Balancing -------------------------------

enum BalanceMode { reduceSpeed, increaseSpeed, decimalMachines }

/// ROUNDUP that ignores floating-point dust.
double roundUp(double x) => x <= 0 ? 0 : math.max(1, (x - 1e-9).ceilToDouble());

/// Machines to install for [needed] machines' worth of work at set speed.
/// Increase mode drops to the lower whole number only if [maxFactor] covers it.
double machinesFor(double needed, BalanceMode mode, [double maxFactor = 1]) {
  if (mode == BalanceMode.decimalMachines) return needed;
  if (mode == BalanceMode.increaseSpeed) {
    final fewer = (needed + 1e-9).floorToDouble();
    if (fewer >= 1 && needed / fewer <= maxFactor + 1e-9) return fewer;
  }
  return roundUp(needed);
}

// -------------------------------- Validation -------------------------------

/// Null when [v] is a usable positive number, else the reason. The bounds keep
/// every later product and quotient finite.
String? checkPositive(String name, num? v) => v == null
    ? '$name is missing.'
    : (v.isFinite && v >= 1e-6 && v <= 1e9)
        ? null
        : '$name must be a positive number.';

/// Null when 0 <= v < 100.
String? checkPct(String name, double v) =>
    (v >= 0 && v < 100) ? null : '$name must be from 0 to below 100.';

String? firstError(Iterable<String?> checks) {
  for (final c in checks) {
    if (c != null) return c;
  }
  return null;
}

const non24HourWarning =
    'Simplex, drawing, comber and lap former capacities assume 24 h/day '
    '(literal in plan.md). Below 24 working hours these machines are understated.';
