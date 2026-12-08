import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../app/theme.dart';
import '../../core/calc/department_chain.dart';
import '../../core/calc/spin_plan.dart';
import '../../core/saved_inputs.dart';
import '../widgets/input_card.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/pdf_report_helpers.dart';
import '../widgets/responsive_layout.dart';
import '../widgets/result_tile.dart';
import '../widgets/styled_dropdown.dart';
import '../widgets/styled_text_field.dart';

const _saveKey = 'spin_plan';

// (key, label, default)
const _setup = [
  ('bag', 'Bag weight lbs', '100'),
  ('hours', 'Working hours/day', '24'),
  ('blowWaste', 'Blow room waste %', '$defaultWastePct'),
  ('cardWaste', 'Card waste %', '$defaultWastePct'),
  ('maxSpeed', 'Max speed increase allowed %', '$defaultMaxSpeedIncreasePct'),
  ('blowEff', 'Blow room efficiency % (max 88)', '88'),
  ('cardEff', 'Card efficiency % (max 88)', '88'),
  ('drawEff', 'Drawing efficiency %', '85'),
  ('simplexEff', 'Simplex efficiency %', '85'),
  ('cardRate', 'Card rated production kg/hr (wider cards)', '$wideCardKgPerHr'),
  ('noil', 'Noil %', '$defaultNoilPct'),
];

// (department, label of the "available" field, unit of the speed field)
const _fleet = [
  (Dept.winder, 'Autocone spindles', 'm/min'),
  (Dept.ring, 'Ring spindles', null),
  (Dept.simplex, 'Simplex flyers', 'rpm'),
  (Dept.finisher, 'Drawing finisher', 'm/min'),
  (Dept.comber, 'Combers', 'nips/min'),
  (Dept.lapFormer, 'Lap former', 'm/min'),
  (Dept.breaker, 'Breakers', 'm/min'),
  (Dept.cards, 'Cards', 'kg/hr'),
  (Dept.blowRoom, 'Blow room lines', 'kg/hr'),
];

// Dropdowns: key -> value -> shown text. The first value is the default.
const _choices = <String, Map<String, String>>{
  'balance': {
    'Reducing speed': 'Reducing speed',
    'Increasing speed': 'Increasing speed',
    'Decimal machines': 'Decimal machines',
  },
  'type_winder': {'New': 'New (1400 m/min)', 'Old': 'Old (1000 m/min)'},
  'type_simplex': {'New': 'New flyer', 'Old': 'Old flyer'},
  'type_comber': {'New': 'New (500 nips/min)', 'Old': 'Old (350 nips/min)'},
  'type_lapFormer': {'New': 'New (150 m/min)', 'Old': 'Old (100 m/min)'},
  'type_cards': {'Wider': 'Wider', 'Narrow': 'Narrow (55 kg/hr)'},
};

const _balanceModes = {
  'Reducing speed': BalanceMode.reduceSpeed,
  'Increasing speed': BalanceMode.increaseSpeed,
  'Decimal machines': BalanceMode.decimalMachines,
};

const _planHeaders = [
  'Department',
  'Required bags/day',
  'Machines needed @ set speed',
  'Available',
  'Machines in plan',
  'Efficiency %',
  'Set speed',
  'Production balanced at speed',
  'Run speed (% of set)',
  'Actual bags/day',
  'Diff',
  'Status',
];

String _fmt(double? v, [int digits = 1]) =>
    v == null || !v.isFinite ? '-' : v.toStringAsFixed(digits);

String _whole(double v) => _fmt(v, v == v.roundToDouble() ? 0 : 2);

String _orDash(String s) => s.trim().isEmpty ? '-' : s;

/// Blank or unreadable becomes NaN so that the calc rejects it.
double _number(String s) => double.tryParse(s) ?? double.nan;

class _Row {
  _Row([Map<dynamic, dynamic> saved = const {}])
      : count = TextEditingController(text: savedText(saved['count'], '40')),
        frames = TextEditingController(text: savedText(saved['frames'], '')),
        spindles = TextEditingController(
            text: savedText(saved['spindles'], '$defaultSpindlesPerFrame')),
        ops = TextEditingController(text: savedText(saved['ops'], '')),
        quality = savedChoice(
            saved['quality'], const ['Combed', 'Carded'], 'Combed'),
        application = savedChoice(
            saved['application'], const ['Warp', 'Hosiery'], 'Warp'),
        blend = savedChoice(saved['blend'], const ['1', '2', '3'], '1') {
    opsEdited = ops.text.isNotEmpty;
    prefillOps();
  }

  final TextEditingController count, frames, spindles, ops;
  String quality, application, blend;
  late bool opsEdited;

  Quality get _quality =>
      quality == 'Combed' ? Quality.combed : Quality.carded;

  /// Shows the reference OPS until the user types their own.
  void prefillOps() {
    if (opsEdited) return;
    final c = double.tryParse(count.text);
    ops.text = c == null || c <= 0
        ? ''
        : interpolate(opsReference[_quality]!, c).toStringAsFixed(2);
  }

  SpinRow toInput() => SpinRow(
        count: double.tryParse(count.text),
        quality: _quality,
        application:
            application == 'Warp' ? Application.warp : Application.hosiery,
        blend: int.parse(blend),
        frames: int.tryParse(frames.text),
        spindlesPerFrame: int.tryParse(spindles.text),
        ops: opsEdited ? _number(ops.text) : null,
      );

  Map<String, String> toSaved() => {
        'count': count.text,
        'quality': quality,
        'application': application,
        'blend': blend,
        'frames': frames.text,
        'spindles': spindles.text,
        'ops': opsEdited ? ops.text : '',
      };

  void dispose() {
    for (final c in [count, frames, spindles, ops]) {
      c.dispose();
    }
  }
}

class SpinPlanScreen extends StatefulWidget {
  const SpinPlanScreen({super.key});

  @override
  State<SpinPlanScreen> createState() => _SpinPlanScreenState();
}

class _SpinPlanScreenState extends State<SpinPlanScreen> {
  final _text = <String, TextEditingController>{};
  final _choice = <String, String>{};
  final _rows = <_Row>[];

  @override
  void initState() {
    super.initState();
    final saved = SavedInputs.read(_saveKey);
    void field(String key, [String fallback = '']) => _text[key] =
        TextEditingController(text: savedText(saved[key], fallback));
    field('millName');
    for (final (key, _, fallback) in _setup) {
      field(key, fallback);
    }
    for (final (dept, _, unit) in _fleet) {
      field('available_${dept.name}');
      if (unit != null) field('speed_${dept.name}');
    }
    for (final e in _choices.entries) {
      _choice[e.key] =
          savedChoice(saved[e.key], e.value.keys.toList(), e.value.keys.first);
    }
    final rows = saved['rows'];
    if (rows is List) {
      _rows.addAll(rows.whereType<Map>().map(_Row.new));
    } else {
      _rows.add(_Row(const {'frames': '10'}));
    }
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _inputsToSave() => {
        for (final e in _text.entries) e.key: e.value.text,
        ..._choice,
        'rows': [for (final r in _rows) r.toSaved()],
      };

  Outcome<SpinPlan> _calculate() {
    final available = <Dept, int>{};
    final speeds = <Dept, double>{};
    for (final (dept, label, unit) in _fleet) {
      final count = _text['available_${dept.name}']!.text;
      if (count.isNotEmpty) {
        final n = int.tryParse(count);
        // Never let an unreadable quantity fall back to "system decides".
        if (n == null) {
          return Outcome.invalid('$label must be a whole number or blank.');
        }
        available[dept] = n;
      }
      if (unit != null) {
        final speed = _text['speed_${dept.name}']!.text;
        if (speed.isNotEmpty) speeds[dept] = _number(speed);
      }
    }
    double v(String key) => _number(_text[key]!.text);
    return calculateSpinPlan(SpinPlanInputs(
      rows: [for (final r in _rows) r.toInput()],
      bagWeightLbs: v('bag'),
      workingHours: v('hours'),
      blowRoomWastePct: v('blowWaste'),
      cardWastePct: v('cardWaste'),
      mode: _balanceModes[_choice['balance']]!,
      maxSpeedIncreasePct: v('maxSpeed'),
      blowRoomEffPct: v('blowEff'),
      cardEffPct: v('cardEff'),
      drawingEffPct: v('drawEff'),
      simplexEffPct: v('simplexEff'),
      cardRatedKgPerHr: v('cardRate'),
      noilPct: v('noil'),
      newWinders: _choice['type_winder'] == 'New',
      newFlyers: _choice['type_simplex'] == 'New',
      newCombers: _choice['type_comber'] == 'New',
      newLapFormer: _choice['type_lapFormer'] == 'New',
      wideCards: _choice['type_cards'] == 'Wider',
      available: available,
      speeds: speeds,
    ));
  }

  // ------------------------- Result text (screen + PDF) ----------------------

  Map<String, String> _ringTotals(SpinPlan? p) => {
        'Combed bags/day': _fmt(p?.combedBags),
        'Carded bags/day': _fmt(p?.cardedBags),
        'Total bags/day': _fmt(p?.totalBags),
        'Total ring frames': p == null ? '-' : '${p.totalFrames}',
        'Total ring spindles': p == null ? '-' : '${p.totalSpindles}',
        'Winder spindles needed': _fmt(p?.winderSpindlesNeeded),
        'Average count Ne (all)': _fmt(p?.averageCount, 2),
        'Average count Ne (combed)': _fmt(p?.averageCombedCount, 2),
        'Average count Ne (carded)': _fmt(p?.averageCardedCount, 2),
        for (final b in [1, 2, 3])
          'Blend $b ring bags/day': _fmt(p?.blendBags[b]),
      };

  Map<String, String> _feedTotals(SpinPlan? p) => {
        'Card output kg/day': _fmt(p?.cardOutputKgPerDay, 0),
        'Card feed kg/day': _fmt(p?.cardFeedKgPerDay, 0),
        'Blow room feed kg/day': _fmt(p?.blowRoomFeedKgPerDay, 0),
        'Combined blow room + card waste %': _fmt(p?.combinedWastePct, 2),
      };

  List<List<String>> _planRows(SpinPlan? plan) {
    if (plan == null) {
      return [
        for (final d in Dept.values)
          [deptLabels[d]!, ...List.filled(_planHeaders.length - 1, '-')],
      ];
    }
    String speed(double? v, String unit) =>
        v == null ? '-' : '${_fmt(v)} $unit';
    return [
      for (final d in plan.departments)
        [
          d.unit == 'flyers' || d.unit == 'spindles'
              ? '${d.label} (${d.unit})'
              : d.label,
          _fmt(d.requiredBags),
          _fmt(d.machinesNeeded, 2),
          d.available?.toString() ?? (d.dept == Dept.ring ? '-' : 'auto'),
          _whole(d.machinesInPlan),
          _fmt(d.efficiencyPct),
          speed(d.setSpeed, d.speedUnit),
          speed(d.balancedSpeed, d.speedUnit),
          _fmt(d.runSpeedPct),
          _fmt(d.actualBags),
          // Avoid "-0.00" from floating-point dust.
          d.diff.abs() < 0.005
              ? '+0.00'
              : '${d.diff > 0 ? '+' : ''}${_fmt(d.diff, 2)}',
          d.ok ? 'OK' : 'Shortfall',
        ],
    ];
  }

  /// One column per count in [from, to), plus the plan totals.
  (List<String>, List<List<String>>) _countTable(
      SpinPlan plan, int from, int to) {
    final counts = plan.rows.sublist(from, to);
    String name(int i) {
      final r = plan.rows[i].input;
      final q = r.quality == Quality.combed ? 'Combed' : 'Carded';
      final a = r.application == Application.warp ? 'Warp' : 'Hosiery';
      final count = r.count!.toString().replaceFirst(RegExp(r'\.0$'), '');
      return 'Row ${i + 1}: ${count}s $q $a, blend ${r.blend}';
    }

    return (
      ['Parameter', for (var i = from; i < to; i++) name(i), 'Total'],
      [
        ['OPS', for (final r in counts) _fmt(r.ops, 2), '-'],
        [
          'Ring spindles',
          for (final r in counts) '${r.totalSpindles}',
          '${plan.totalSpindles}',
        ],
        [
          'Ring production bags/day',
          for (final r in counts) _fmt(r.bagsPerDay),
          _fmt(plan.totalBags),
        ],
        [
          'Winder spindles needed',
          for (final r in counts) _fmt(r.winderSpindles),
          _fmt(plan.winderSpindlesNeeded),
        ],
        for (final step in departmentChain)
          [
            '${deptLabels[step.dept]} required bags/day',
            for (final r in counts) _fmt(r.requiredBags[step.dept]),
            _fmt(plan.dept(step.dept).requiredBags),
          ],
      ],
    );
  }

  // ----------------------------------- PDF -----------------------------------

  Future<List<pw.Widget>> _buildPdfReport(pw.Context context) async {
    final result = _calculate();
    final plan = result.value;
    pw.Widget note(String s) => pw.Text(PdfReportHelpers.printableText(s),
        style: const pw.TextStyle(fontSize: 9));
    final planRows = _planRows(plan);
    return [
      PdfReportHelpers.sectionTitle('0. Plant Setup'),
      PdfReportHelpers.keyValGrid({
        'Mill Name': _orDash(_text['millName']!.text),
        'Balance by': _choice['balance']!,
        for (final (key, label, _) in _setup) label: _orDash(_text[key]!.text),
      }),
      PdfReportHelpers.sectionTitle('1. Ring Frames Count-wise'),
      PdfReportHelpers.dataTable(
        headers: [
          'Count',
          'Quality',
          'Application',
          'Blend',
          'Frames',
          'Spindles/Frame',
          'OPS',
          'Total spindles',
          'Bags/day',
        ],
        rows: [
          for (final (i, r) in _rows.indexed)
            [
              _orDash(r.count.text),
              r.quality,
              r.application,
              r.blend,
              _orDash(r.frames.text),
              _orDash(r.spindles.text),
              plan == null ? _orDash(r.ops.text) : _fmt(plan.rows[i].ops, 2),
              plan == null ? '-' : '${plan.rows[i].totalSpindles}',
              _fmt(plan?.rows[i].bagsPerDay),
            ],
        ],
      ),
      pw.SizedBox(height: 6),
      PdfReportHelpers.keyValGrid(_ringTotals(plan)),
      PdfReportHelpers.sectionTitle('2. Machines Available'),
      PdfReportHelpers.dataTable(
        headers: ['Machine', 'Available', 'Type', 'Speed'],
        rows: [
          for (final (dept, label, unit) in _fleet)
            [
              label,
              _text['available_${dept.name}']!.text.isEmpty
                  ? (dept == Dept.ring ? 'as entered' : 'auto')
                  : _text['available_${dept.name}']!.text,
              _choices['type_${dept.name}']?[_choice['type_${dept.name}']] ??
                  '-',
              unit == null
                  ? '-'
                  : _text['speed_${dept.name}']!.text.isEmpty
                      ? 'standard'
                      : '${_text['speed_${dept.name}']!.text} $unit',
            ],
        ],
      ),
      PdfReportHelpers.sectionTitle('3. Balanced Plan by Department'),
      if (!result.isValid) note('Results unavailable: ${result.error}'),
      for (final w in plan?.warnings ?? const <String>[]) note('Warning: $w'),
      PdfReportHelpers.keyValGrid(_feedTotals(plan)),
      pw.SizedBox(height: 6),
      // Two tables: twelve columns do not fit a portrait page.
      PdfReportHelpers.dataTable(
        headers: _planHeaders.sublist(0, 6),
        rows: [for (final r in planRows) r.sublist(0, 6)],
        flexWidths: [3, 2, 2, 1.6, 1.6, 1.6],
      ),
      pw.SizedBox(height: 6),
      PdfReportHelpers.dataTable(
        headers: [_planHeaders.first, ..._planHeaders.sublist(6)],
        rows: [
          for (final r in planRows) [r.first, ...r.sublist(6)],
        ],
        flexWidths: [3, 2, 2, 1.6, 1.6, 1.4, 1.8],
      ),
      PdfReportHelpers.sectionTitle('4. Count-wise Spin Plan'),
      if (plan == null)
        note('-')
      else
        for (var from = 0; from < plan.rows.length; from += 4) ...[
          () {
            final to =
                from + 4 < plan.rows.length ? from + 4 : plan.rows.length;
            final (headers, rows) = _countTable(plan, from, to);
            return PdfReportHelpers.dataTable(headers: headers, rows: rows);
          }(),
          pw.SizedBox(height: 6),
        ],
    ];
  }

  // ---------------------------------- Screen ---------------------------------

  Widget _field(String label, TextEditingController controller,
          {bool isNumber = true, ValueChanged<String>? onChanged}) =>
      StyledTextField(
        label: label,
        controller: controller,
        isNumber: isNumber,
        onChanged: (v) => setState(() => onChanged?.call(v)),
      );

  Widget _dropdown(String label, String value, Map<String, String> items,
          ValueChanged<String> onChanged) =>
      StyledDropdown<String>(
        label: label,
        value: value,
        items: [
          for (final e in items.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value)),
        ],
        onChanged: (v) {
          if (v != null) setState(() => onChanged(v));
        },
      );

  Widget _tiles(Map<String, String> values) => ResponsiveResults(
        children: [
          for (final e in values.entries)
            ResultTile(label: e.key, value: e.value),
        ],
      );

  Widget _table(List<String> headers, List<List<String>> rows) =>
      ResponsiveTable(
        child: DataTable(
          columns: [for (final h in headers) DataColumn(label: Text(h))],
          rows: [
            for (final row in rows)
              DataRow(cells: [
                for (final cell in row)
                  DataCell(Text(
                    cell,
                    style: switch (cell) {
                      'OK' => const TextStyle(
                          color: SpinColors.successGreen,
                          fontWeight: FontWeight.bold),
                      'Shortfall' => const TextStyle(
                          color: SpinColors.errorRed,
                          fontWeight: FontWeight.bold),
                      _ => null,
                    },
                  )),
              ]),
          ],
        ),
      );

  Widget _ringRow(int index, _Row row) => Padding(
        key: ObjectKey(row),
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Row ${index + 1}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                IconButton(
                  tooltip: 'Delete count',
                  icon: const Icon(Icons.delete, color: SpinColors.errorRed),
                  onPressed: () {
                    setState(() => _rows.remove(row));
                    // After the frame, once its fields are gone.
                    WidgetsBinding.instance
                        .addPostFrameCallback((_) => row.dispose());
                  },
                ),
              ],
            ),
            ResponsiveResults(
              minWidth: 170,
              children: [
                _field('Count (Ne)', row.count,
                    onChanged: (_) => row.prefillOps()),
                _dropdown('Quality', row.quality,
                    const {'Combed': 'Combed', 'Carded': 'Carded'}, (v) {
                  row.quality = v;
                  row.prefillOps();
                }),
                _dropdown(
                    'Application',
                    row.application,
                    const {'Warp': 'Warp', 'Hosiery': 'Hosiery'},
                    (v) => row.application = v),
                _dropdown(
                    'Blend',
                    row.blend,
                    const {'1': 'Blend 1', '2': 'Blend 2', '3': 'Blend 3'},
                    (v) => row.blend = v),
                _field('Frames', row.frames),
                _field('Spindles/Frame', row.spindles),
                _field('O.P.S', row.ops,
                    onChanged: (v) => row.opsEdited = v.isNotEmpty),
              ],
            ),
            const Divider(height: 24),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final result = _calculate();
    final plan = result.value;
    final error = result.isValid
        ? null
        : Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(result.error!,
                style: const TextStyle(color: SpinColors.errorRed)),
          );
    const gap = SizedBox(height: 16);
    return PageScaffold(
      title: 'Spin plan — auto-balance',
      subtitle: 'Balance every spinning department from ring frame backward',
      onGeneratePdfReport: _buildPdfReport,
      saveKey: _saveKey,
      inputsToSave: _inputsToSave,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InputCard(
            title: '0. Plant setup',
            child: ResponsiveResults(
              children: [
                _field('Mill Name', _text['millName']!, isNumber: false),
                _dropdown('Balance by', _choice['balance']!,
                    _choices['balance']!, (v) => _choice['balance'] = v),
                for (final (key, label, _) in _setup)
                  _field(label, _text[key]!),
              ],
            ),
          ),
          gap,
          InputCard(
            title: '1. Ring frames count-wise',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, row) in _rows.indexed) _ringRow(i, row),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() => _rows.add(_Row())),
                    icon: const Icon(Icons.add),
                    label: const Text('Add count'),
                  ),
                ),
                gap,
                if (error != null) error,
                _tiles(_ringTotals(plan)),
              ],
            ),
          ),
          gap,
          InputCard(
            title: '2. Machines available',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Blank quantity: the system decides. 0: none. '
                    'Blank speed: standard.'),
                for (final (dept, label, unit) in _fleet) ...[
                  gap,
                  ResponsiveResults(
                    children: [
                      _field(label, _text['available_${dept.name}']!),
                      if (_choices['type_${dept.name}'] case final types?)
                        _dropdown(
                            '$label type',
                            _choice['type_${dept.name}']!,
                            types,
                            (v) => _choice['type_${dept.name}'] = v),
                      if (unit != null)
                        _field('$label speed ($unit)',
                            _text['speed_${dept.name}']!),
                    ],
                  ),
                ],
              ],
            ),
          ),
          gap,
          InputCard(
            title: '3. Balanced plan by department',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null) error,
                for (final w in plan?.warnings ?? const <String>[])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text('Warning: $w'),
                  ),
                _tiles(_feedTotals(plan)),
                gap,
                _table(_planHeaders, _planRows(plan)),
              ],
            ),
          ),
          gap,
          InputCard(
            title: '4. Count-wise spin plan',
            child: plan == null
                ? const Text('-')
                : () {
                    final (headers, rows) =
                        _countTable(plan, 0, plan.rows.length);
                    return _table(headers, rows);
                  }(),
          ),
        ],
      ),
    );
  }
}
