import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../app/theme.dart';
import '../../core/calc/department_chain.dart';
import '../../core/calc/new_mills_plan.dart';
import '../../core/saved_inputs.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/input_card.dart';
import '../widgets/result_tile.dart';
import '../widgets/styled_text_field.dart';
import '../widgets/styled_dropdown.dart';
import '../widgets/pdf_report_helpers.dart';
import '../widgets/responsive_layout.dart';

const _qualities = ['Combed', 'Carded'];
const _applications = ['Warp', 'Hosiery'];

/// Setup dropdowns: save key to (label, options). The first option is the default.
const _choices = <String, (String, List<String>)>{
  'compact': ('Compact / Non-Compact (informational)', ['Compact', 'Non-Compact']),
  'cardFeed': ('Card Feed Width', ['Wider (100 kg/hr)', 'Narrow (55 kg/hr)']),
  'flyer': ('Flyer', ['New faster (1200 rpm)', 'Old (900 rpm)']),
  'combers': ('Combers', ['New (475–500 nips/min)', 'Old (350 nips/min)']),
  'lapFormer': ('Lap Former', ['New (150 m/min)', 'Old (100 m/min)']),
  'winders': ('Winders', ['New (1400 m/min)', 'Old (1000 m/min)']),
  'match': (
    'Match actual bags to required by',
    ['Reducing speed (whole machines)', 'Decimal machines (full speed)'],
  ),
  'blend': ('Blend', ['Single blend', 'Two blends']),
};

const _textDefaults = <String, String>{
  'millName': '',
  'totalSpindles': '',
  'spindles': '$defaultSpindlesPerFrame',
  'bagWeight': '100',
  'hours': '24',
  'waste': '5',
  'noil': '18',
};

class _CountRow {
  String quality, application, count, bags, ops;
  _CountRow([
    this.quality = 'Combed',
    this.application = 'Warp',
    this.count = '',
    this.bags = '',
    this.ops = '',
  ]);
}

/// One results card, shared by the screen and the PDF.
class _Section {
  final String title;
  final Map<String, String> tiles;
  final List<String> headers;
  final List<List<String>> rows;
  const _Section(this.title,
      {this.tiles = const {}, this.headers = const [], this.rows = const []});
}

String _f(double v, [int digits = 1]) => v.toStringAsFixed(digits);

String _signed(double v) =>
    v.abs() < 0.005 ? '+0.00' : '${v > 0 ? '+' : ''}${_f(v, 2)}';

class NewMillsPlanScreen extends StatefulWidget {
  const NewMillsPlanScreen({super.key});

  @override
  State<NewMillsPlanScreen> createState() => _NewMillsPlanScreenState();
}

class _NewMillsPlanScreenState extends State<NewMillsPlanScreen> {
  final _text = Map.of(_textDefaults);
  final _choice = {for (final e in _choices.entries) e.key: e.value.$2.first};
  var _rows = [
    _CountRow('Combed', 'Warp', '40', '100'),
    _CountRow('Carded', 'Warp', '30', '100'),
  ];

  @override
  void initState() {
    super.initState();
    final saved = SavedInputs.read('new_mills');
    for (final key in _text.keys.toList()) {
      _text[key] = savedText(saved[key], _text[key]!);
    }
    for (final e in _choices.entries) {
      _choice[e.key] = savedChoice(saved[e.key], e.value.$2, _choice[e.key]!);
    }
    if (saved['rows'] case final List<dynamic> rows) {
      _rows = [
        for (final r in rows.whereType<Map<String, dynamic>>())
          _CountRow(
            savedChoice(r['quality'], _qualities, 'Combed'),
            savedChoice(r['application'], _applications, 'Warp'),
            savedText(r['count'], ''),
            savedText(r['bags'], ''),
            savedText(r['ops'], ''),
          ),
      ];
    }
  }

  Map<String, dynamic> _inputsToSave() => {
        ..._text,
        ..._choice,
        'rows': [
          for (final r in _rows)
            {
              'quality': r.quality,
              'application': r.application,
              'count': r.count,
              'bags': r.bags,
              'ops': r.ops,
            },
        ],
      };

  bool _first(String key) => _choice[key] == _choices[key]!.$2.first;

  /// Unparseable text becomes NaN (or 0) so the calc reports the error.
  Outcome<NewMillsPlan> _calculate() {
    double number(String key) => double.tryParse(_text[key]!) ?? double.nan;
    return calculateNewMills(NewMillsInputs(
      rows: [
        for (final r in _rows)
          NewMillsRow(
            quality: Quality.values[_qualities.indexOf(r.quality)],
            application: Application.values[_applications.indexOf(r.application)],
            count: double.tryParse(r.count),
            bagsRequired: double.tryParse(r.bags),
            manualOps:
                r.ops.isEmpty ? null : double.tryParse(r.ops) ?? double.nan,
          ),
      ],
      spindlesPerFrame: int.tryParse(_text['spindles']!) ?? 0,
      wideCards: _first('cardFeed'),
      newFlyers: _first('flyer'),
      newCombers: _first('combers'),
      newLapFormer: _first('lapFormer'),
      newWinders: _first('winders'),
      bagWeightLbs: number('bagWeight'),
      workingHours: number('hours'),
      decimalMachines: !_first('match'),
      twoBlends: !_first('blend'),
      wasteMarginPct: number('waste'),
      noilPct: number('noil'),
    ));
  }

  // ------------------------------- Results ---------------------------------

  /// Sections 1 to 9. A null plan gives "-" everywhere.
  List<_Section> _sections(NewMillsPlan? p) {
    final decimals = _first('match') ? 0 : 2;
    String mc(double v) => _f(v, decimals);
    String tile(String Function(NewMillsPlan p) value) =>
        p == null ? '-' : value(p);
    String name(NewMillsRowResult r) =>
        '${_qualities[r.input.quality.index]} ${_countLabel(r.input.count!)}s '
        '(${_applications[r.input.application.index]})';
    double sum(Iterable<double> values) => values.fold(0, (a, b) => a + b);
    List<List<String>> orDash(List<String> headers, List<List<String>> rows) =>
        rows.isEmpty ? [List.filled(headers.length, '-')] : rows;
    final results = p?.rows ?? const <NewMillsRowResult>[];

    const ringHeaders = [
      'Count', 'Req.Bags', 'OPS source', 'A.Count', 'T.M', 'TPI',
      'Spindle Speed', 'Eff', 'OPS', 'Bags/Frame', 'Frames Req.',
      'Ring Spindles Req.', 'Actual Bags (Ring)', 'W.Speed', 'A.Cone Eff',
      'Lbs/Spindle', 'Winder Spindles Req.', 'Actual Bags (Winder)',
      'Frames Used', 'Winder Spindles Used', 'Run OPS', 'Run Spindle Speed',
      'Run W.Speed', //
    ];
    final ringRows = [
      for (final r in results)
        [
          name(r),
          _f(r.input.bagsRequired!),
          r.input.manualOps == null ? 'Calculated' : 'Manual',
          _f(r.aCount),
          _f(r.tm, 2),
          _f(r.tpi, 3),
          _f(r.spindleSpeed, 0),
          _f(r.ringEfficiency, 2),
          _f(r.ops, 3),
          _f(r.bagsPerFrame, 3),
          _f(r.framesRequired, 2),
          _f(r.ringSpindlesRequired, 0),
          _f(r.actualRingBags),
          _f(r.winderSpeed, 0),
          _f(r.winderEfficiency, 2),
          _f(r.lbsPerWinderSpindle, 3),
          _f(r.winderSpindlesRequired, 2),
          _f(r.actualWinderBags),
          mc(r.framesUsed),
          mc(r.winderSpindlesUsed),
          _f(r.runOps, 3),
          _f(r.runSpindleSpeed, 0),
          _f(r.runWinderSpeed),
        ],
    ];

    const simplexHeaders = [
      'Count', 'H.Roving', 'TPI', 'Eff', 'Flyer Speed', 'Spindles/Mc',
      'Req.Roving Bags', 'Bags/Mc/Day', 'Mc at set speed', 'Machines',
      'Flyers', 'Actual Bags', 'Run Flyer Speed', //
    ];
    final simplex = [for (final r in results) r.loads[Dept.simplex]!];
    final simplexRows = [
      for (final r in results)
        if (r.loads[Dept.simplex] case final l?)
          [
            name(r),
            _f(rovingHank[r.input.quality]!, 2),
            _f(rovingTpi[r.input.quality]!, 2),
            _f(simplexEfficiency[r.input.quality]!, 2),
            _f(l.setSpeed, 0),
            '$simplexSpindlesPerMachine',
            _f(l.requiredBags),
            _f(l.bagsPerMachine, 2),
            _f(l.machinesRequired, 2),
            mc(l.machinesUsed),
            _f(r.simplexFlyers, 0),
            _f(l.actualBags),
            _f(l.runSpeed),
          ],
      if (p != null)
        [
          'Total', '', '', '', '', '',
          _f(sum(simplex.map((l) => l.requiredBags))),
          '', '',
          mc(sum(simplex.map((l) => l.machinesUsed))),
          _f(sum(results.map((r) => r.simplexFlyers)), 0),
          _f(sum(simplex.map((l) => l.actualBags))),
          '', //
        ],
    ];

    _Section drawing(String title, Dept dept, double maxSpeed) {
      final headers = [
        'Count', 'Req.Bags', 'Gr/Yd', 'Eff',
        'Del.Speed m/min (max ${_f(maxSpeed, 0)})', 'Bags/Mc/Day',
        'Mc at set speed', 'Machines', 'Actual Bags', 'Run Del.Speed', //
      ];
      final loads = [for (final r in results) r.loads[dept]!];
      final machines = tile((_) => mc(sum(loads.map((l) => l.machinesUsed))));
      return _Section(
        title,
        tiles: {'$title machines': machines},
        headers: headers,
        rows: orDash(headers, [
          for (final r in results)
            if (r.loads[dept] case final l?)
              [
                name(r),
                _f(l.requiredBags),
                _f(sliverGrainsPerYd[r.input.quality]!, 0),
                _f(drawingEfficiency, 2),
                _f(l.setSpeed, 0),
                _f(l.bagsPerMachine, 2),
                _f(l.machinesRequired, 2),
                mc(l.machinesUsed),
                _f(l.actualBags),
                _f(l.runSpeed),
              ],
          if (p != null)
            [
              'Total',
              _f(sum(loads.map((l) => l.requiredBags))),
              '', '', '', '', '',
              machines,
              _f(sum(loads.map((l) => l.actualBags))),
              '', //
            ],
        ]),
      );
    }

    const combHeaders = [
      'Count', 'Req.Comber Bags', 'Lap Grains/Yd', 'Nips/Min', 'Feed mm/nip',
      'Noil%', 'Eff', 'Comber Bags/Mc/Day', 'Comber Mc', 'Actual Comber Bags',
      'Run Nips/Min', 'Req.Lap Bags', 'Lap Speed', 'Lap Eff',
      'Lap Bags/Mc/Day', 'Lap Mc', 'Actual Lap Bags', 'Run Lap Speed', //
    ];
    final combed = [
      for (final r in results)
        if (r.input.quality == Quality.combed) r,
    ];
    double combSum(Dept d, double Function(DeptLoad l) value) =>
        sum(combed.map((r) => value(r.loads[d]!)));
    final combers = tile((_) => mc(combSum(Dept.comber, (l) => l.machinesUsed)));
    final lappers =
        tile((_) => mc(combSum(Dept.lapFormer, (l) => l.machinesUsed)));
    final combRows = [
      for (final r in combed)
        if ((r.loads[Dept.comber], r.loads[Dept.lapFormer])
            case (final c?, final l?))
          [
            name(r),
            _f(c.requiredBags),
            _f(lapGrains, 0),
            _f(c.setSpeed, 0),
            _f(combFeedMm),
            _text['noil']!,
            _f(combEfficiency, 2),
            _f(c.bagsPerMachine, 2),
            mc(c.machinesUsed),
            _f(c.actualBags),
            _f(c.runSpeed),
            _f(l.requiredBags),
            _f(l.setSpeed, 0),
            _f(lapEfficiency, 2),
            _f(l.bagsPerMachine, 2),
            mc(l.machinesUsed),
            _f(l.actualBags),
            _f(l.runSpeed),
          ],
      if (combed.isNotEmpty)
        [
          'Total',
          _f(combSum(Dept.comber, (l) => l.requiredBags)),
          '', '', '', '', '', '',
          combers,
          _f(combSum(Dept.comber, (l) => l.actualBags)),
          '',
          _f(combSum(Dept.lapFormer, (l) => l.requiredBags)),
          '', '', '',
          lappers,
          _f(combSum(Dept.lapFormer, (l) => l.actualBags)),
          '', //
        ],
    ];

    String summaryMachines(SummaryLine line) {
      final v = line.machines;
      if (v == null) return '-';
      if (line.label == 'Ring spindles') return _f(v, 0);
      if (line.label.startsWith('Blow room')) return _f(v, 0);
      if (line.label.startsWith('Simplex')) {
        return '${mc(v / simplexSpindlesPerMachine)} (${_f(v, 0)} flyers)';
      }
      return mc(v);
    }

    const summaryHeaders = [
      'Department', 'Required (machines)', 'Required Bags', 'Actual Bags',
      'Difference', //
    ];

    return [
      _Section('1. Bags Required', tiles: {
        'Combed Bags Total': tile((p) => _f(p.combedBags)),
        'Carded Bags Total': tile((p) => _f(p.cardedBags)),
        'Total Bags Required': tile((p) => _f(p.totalBags)),
      }),
      _Section('2. Ring & Autocone',
          tiles: {
            'Total Bags Planned': tile((p) => _f(p.totalBags)),
            'Total Frames Required': tile((p) => _f(p.framesRequired, 2)),
            'Total Frames Used': tile((p) => mc(p.framesUsed)),
            'Total Ring Spindles Req.':
                tile((p) => _f(p.ringSpindlesRequired, 0)),
            'Total Winder Spindles Req.':
                tile((p) => _f(p.winderSpindlesRequired, 0)),
            'Actual Bags (Ring)': tile((p) => _f(p.actualRingBags)),
            'Actual Bags (Winder)': tile((p) => _f(p.actualWinderBags)),
          },
          headers: ringHeaders,
          rows: orDash(ringHeaders, ringRows)),
      _Section('3. Simplex',
          tiles: {
            'Req. Roving Bags':
                tile((_) => _f(sum(simplex.map((l) => l.requiredBags)))),
            'Simplex machines & flyers required': tile((_) =>
                '${mc(sum(simplex.map((l) => l.machinesUsed)))} '
                '(${_f(sum(results.map((r) => r.simplexFlyers)), 0)} flyers)'),
          },
          headers: simplexHeaders,
          rows: orDash(simplexHeaders, simplexRows)),
      drawing('4. Finisher drawing', Dept.finisher, finisherMaxSpeed),
      _Section('5. Comber & Lap former (combed counts)',
          tiles: {'Combers required': combers, 'Lap formers required': lappers},
          headers: combHeaders,
          rows: orDash(combHeaders, combRows)),
      drawing('6. Breaker drawing', Dept.breaker, breakerMaxSpeed),
      _Section('7. Blow room line design', tiles: {
        'Required kg/hr (net)': tile((p) => _f(p.cardKgPerHr)),
        'Blow room lines': tile((p) => '${p.blowRoomLines}'),
        'Beating points': tile((p) => _f(p.beatingPoints)),
        'Card kg required/day': tile((p) => _f(p.cardKgPerDay)),
        'Blow room kg required/day': tile((p) => _f(p.blowRoomKgPerDay)),
        'Foreign particle separators':
            tile((p) => '${p.foreignParticleSeparators}'),
        'Run throughput per line (kg/hr)':
            tile((p) => _f(p.blowRoomThroughputKgPerHr / p.blowRoomLines)),
      }),
      _Section('8. Carding', tiles: {
        'Capacity/card (kg/hr)': tile((p) => _f(p.cardCapacityKgPerHr, 0)),
        'Card bags/day': tile((p) => _f(p.cardBags)),
        'Cards at full capacity': tile((p) => _f(p.cardsRequired, 2)),
        'Cards required': tile((p) => mc(p.cardsUsed)),
        'Run output per card (kg/hr)':
            tile((p) => _f(p.runOutputPerCardKgPerHr)),
      }),
      _Section('9. Summary table',
          headers: summaryHeaders,
          rows: orDash(summaryHeaders, [
            for (final line in p?.summary ?? const <SummaryLine>[])
              [
                line.label,
                summaryMachines(line),
                _f(line.requiredBags),
                _f(line.actualBags),
                _signed(line.difference),
              ],
          ])),
    ];
  }

  /// A count without a trailing ".0".
  static String _countLabel(double v) =>
      v == v.roundToDouble() ? _f(v, 0) : v.toString();

  // --------------------------------- PDF -----------------------------------

  Future<List<pw.Widget>> _buildPdfReport(pw.Context context) async {
    final outcome = _calculate();
    String raw(String key) => _text[key]!.isEmpty ? '-' : _text[key]!;
    pw.Widget note(String text) => pw.Text(PdfReportHelpers.printableText(text),
        style: const pw.TextStyle(fontSize: 9));

    // Wide tables are split so A4 stays readable; column 1 repeats.
    List<pw.Widget> table(_Section s) => [
          for (var start = 1; start < s.headers.length; start += 7)
            ...() {
              final end = (start + 7).clamp(0, s.headers.length);
              return [
                pw.SizedBox(height: 6),
                PdfReportHelpers.dataTable(
                  headers: [s.headers.first, ...s.headers.sublist(start, end)],
                  rows: [
                    for (final row in s.rows)
                      [row.first, ...row.sublist(start, end)],
                  ],
                ),
              ];
            }(),
        ];

    return [
      PdfReportHelpers.sectionTitle('0. Mill Setup'),
      PdfReportHelpers.keyValGrid({
        'Mill Name': raw('millName'),
        'No. of spindles (informational)': raw('totalSpindles'),
        'Spindles/Frame (Ring)': raw('spindles'),
        for (final e in _choices.entries) e.value.$1: _choice[e.key]!,
        'Bag weight (lbs)': raw('bagWeight'),
        'Working hours/day': raw('hours'),
        'Waste margin %': raw('waste'),
        'Noil %': raw('noil'),
      }),
      if (outcome.error != null) note('Results unavailable: ${outcome.error}'),
      for (final w in outcome.value?.warnings ?? const <String>[])
        note('Warning: $w'),
      PdfReportHelpers.sectionTitle('Count inputs'),
      PdfReportHelpers.dataTable(
        headers: ['Quality', 'Application', 'Count', 'Bags Req.', 'Manual OPS'],
        rows: [
          for (final r in _rows)
            [
              r.quality,
              r.application,
              r.count.isEmpty ? '-' : r.count,
              r.bags.isEmpty ? '-' : r.bags,
              r.ops.isEmpty ? '-' : r.ops,
            ],
        ],
      ),
      for (final s in _sections(outcome.value)) ...[
        PdfReportHelpers.sectionTitle(s.title),
        if (s.tiles.isNotEmpty) PdfReportHelpers.keyValGrid(s.tiles),
        if (s.headers.isNotEmpty) ...table(s),
      ],
    ];
  }

  // -------------------------------- Screen ---------------------------------

  Widget _field(String key, String label, {bool isNumber = true}) =>
      StyledTextField(
        label: label,
        initialValue: _text[key],
        isNumber: isNumber,
        onChanged: (v) => setState(() => _text[key] = v),
      );

  Widget _select(String label, String value, List<String> options,
          ValueChanged<String> onChanged) =>
      StyledDropdown<String>(
        label: label,
        value: value,
        items: [
          for (final o in options) DropdownMenuItem(value: o, child: Text(o)),
        ],
        onChanged: (v) {
          if (v != null) setState(() => onChanged(v));
        },
      );

  Widget _setupSelect(String key) => _select(_choices[key]!.$1, _choice[key]!,
      _choices[key]!.$2, (v) => _choice[key] = v);

  Widget _line(List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: ResponsiveRow(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, child) in children.indexed) ...[
              if (i > 0) const SizedBox(width: 16),
              Expanded(child: child),
            ],
          ],
        ),
      );

  Widget _countRow(int index, _CountRow row) => Column(
        key: ObjectKey(row),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Count ${index + 1}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              IconButton(
                tooltip: 'Delete count ${index + 1}',
                icon: const Icon(Icons.delete, color: SpinColors.errorRed),
                onPressed: () => setState(() => _rows.remove(row)),
              ),
            ],
          ),
          _line([
            _select('Quality', row.quality, _qualities, (v) => row.quality = v),
            _select('Application', row.application, _applications,
                (v) => row.application = v),
          ]),
          _line([
            StyledTextField(
              label: 'Count (Ne)',
              initialValue: row.count,
              isNumber: true,
              onChanged: (v) => setState(() => row.count = v),
            ),
            StyledTextField(
              label: 'Bags Req.',
              initialValue: row.bags,
              isNumber: true,
              onChanged: (v) => setState(() => row.bags = v),
            ),
            StyledTextField(
              label: 'Manual OPS (blank = calculated)',
              initialValue: row.ops,
              isNumber: true,
              onChanged: (v) => setState(() => row.ops = v),
            ),
          ]),
          const Divider(),
        ],
      );

  List<Widget> _messages(Outcome<NewMillsPlan> outcome) => [
        if (outcome.error != null)
          Text(outcome.error!,
              style: const TextStyle(
                  color: SpinColors.errorRed, fontWeight: FontWeight.w600)),
        for (final w in outcome.value?.warnings ?? const <String>[])
          Text('Warning: $w'),
        const SizedBox(height: 12),
      ];

  Widget _results(_Section s) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s.headers.isNotEmpty)
            ResponsiveTable(
              child: DataTable(
                dataRowMaxHeight: double.infinity,
                columns: [
                  for (final h in s.headers) DataColumn(label: Text(h)),
                ],
                rows: [
                  for (final row in s.rows)
                    DataRow(cells: [for (final c in row) DataCell(Text(c))]),
                ],
              ),
            ),
          if (s.tiles.isNotEmpty) ...[
            const SizedBox(height: 12),
            ResponsiveResults(children: [
              for (final e in s.tiles.entries)
                ResultTile(label: e.key, value: e.value),
            ]),
          ],
        ],
      );

  @override
  Widget build(BuildContext context) {
    final outcome = _calculate();
    final sections = _sections(outcome.value);

    Widget card(_Section s, [List<Widget> before = const []]) => Padding(
          padding: const EdgeInsets.only(top: 16),
          child: InputCard(
            title: s.title,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [...before, _results(s)],
            ),
          ),
        );

    return PageScaffold(
      title: 'New mills plan',
      subtitle:
          'From required bags to machines and speeds across all spinning departments',
      onGeneratePdfReport: _buildPdfReport,
      saveKey: 'new_mills',
      inputsToSave: _inputsToSave,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InputCard(
            title: '0. Mill Setup',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _line([_field('millName', 'Mill Name', isNumber: false)]),
                _line([
                  _field('totalSpindles', 'No. of spindles (informational)'),
                  _field('spindles', 'Spindles/Frame (Ring)'),
                ]),
                _line([_setupSelect('compact'), _setupSelect('cardFeed')]),
                _line([_setupSelect('flyer'), _setupSelect('combers')]),
                _line([_setupSelect('lapFormer'), _setupSelect('winders')]),
                _line([
                  _field('bagWeight', 'Bag weight (lbs)'),
                  _field('hours', 'Working hours/day'),
                ]),
                _setupSelect('match'),
              ],
            ),
          ),
          card(sections[0], [
            for (final (i, row) in _rows.indexed) _countRow(i, row),
            Align(
              alignment: Alignment.centerLeft,
              child: ElevatedButton.icon(
                onPressed: () => setState(() => _rows.add(_CountRow())),
                icon: const Icon(Icons.add),
                label: const Text('Add count'),
              ),
            ),
            const SizedBox(height: 12),
            ..._messages(outcome),
          ]),
          card(sections[1]),
          card(sections[2]),
          card(sections[3]),
          card(sections[4], [_field('noil', 'Noil %')]),
          card(sections[5]),
          card(sections[6], [
            _line([_setupSelect('blend'), _field('waste', 'Waste margin %')]),
          ]),
          card(sections[7]),
          card(sections[8], _messages(outcome)),
        ],
      ),
    );
  }
}
