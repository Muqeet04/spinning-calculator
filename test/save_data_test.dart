// "Save data" must bring every input back after the screen is rebuilt.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spin_logic/core/saved_inputs.dart';
import 'package:spin_logic/ui/screens/blow_room_waste_screen.dart';
import 'package:spin_logic/ui/screens/count_conversion_screen.dart';
import 'package:spin_logic/ui/screens/humidity_screen.dart';
import 'package:spin_logic/ui/screens/pressure_conversion_screen.dart';
import 'package:spin_logic/ui/screens/production_screen.dart';
import 'package:spin_logic/ui/screens/profit_loss_screen.dart';
import 'package:spin_logic/ui/screens/ring_doff_screen.dart';
import 'package:spin_logic/ui/screens/target_feasibility_screen.dart';
import 'package:spin_logic/ui/widgets/styled_dropdown.dart';
import 'package:spin_logic/ui/widgets/styled_text_field.dart';

const screens = <String, Widget>{
  'production': ProductionScreen(),
  'count_conversion': CountConversionScreen(),
  'blow_room_waste': BlowRoomWasteScreen(),
  'profit_loss': ProfitLossScreen(),
  'pressure_conversion': PressureConversionScreen(),
  'humidity': HumidityScreen(),
  'target_feasibility': TargetFeasibilityScreen(),
  'ring_doff': RingDoffScreen(),
};

Future<void> mount(WidgetTester tester, Widget screen,
    {Size size = const Size(2400, 2400)}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  // Drop the old State so initState runs again.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> saveAndReopen(WidgetTester tester, Widget screen) async {
  await tap(tester, find.text('Save data'));
  expect(find.textContaining('Inputs saved'), findsOneWidget);
  await mount(tester, screen);
}

Finder field(String label, [int index = 0]) => find.descendant(
    of: find
        .byWidgetPredicate((w) => w is StyledTextField && w.label == label)
        .at(index),
    matching: find.byType(EditableText));

Finder tableFields(int table) => find.descendant(
    of: find.byType(DataTable).at(table), matching: find.byType(EditableText));

String textOf(WidgetTester tester, Finder f) =>
    tester.widget<EditableText>(f).controller.text;

Future<void> type(WidgetTester tester, Finder f, String text) async {
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pumpAndSettle();
}

Finder dropdown(String label, [int index = 0]) =>
    find.widgetWithText(StyledDropdown<String>, label).at(index);

String? choiceOf(WidgetTester tester, String label, [int index = 0]) =>
    tester.widget<StyledDropdown<String>>(dropdown(label, index)).value;

Future<void> select(WidgetTester tester, String label, String choice,
    [int index = 0]) async {
  await tap(
      tester,
      find.descendant(
          of: dropdown(label, index),
          matching: find.byType(DropdownButtonFormField<String>)));
  await tester.tap(find.text(choice).last);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SavedInputs.init();
  });

  testWidgets('production', (tester) async {
    const screen = ProductionScreen();
    await mount(tester, screen);
    await type(tester, field('Count (Ne)'), '33');
    await select(tester, 'Department', 'Carding');
    await type(tester, field('No. of cards'), '3');
    await type(tester, field('Efficiency (%)'), '77');
    await saveAndReopen(tester, screen);
    expect(choiceOf(tester, 'Department'), 'Carding');
    expect(textOf(tester, field('No. of cards')), '3');
    expect(textOf(tester, field('Efficiency (%)')), '77');
    await select(tester, 'Department', 'Ring frame (spinning)');
    expect(textOf(tester, field('Count (Ne)')), '33');
  });

  testWidgets('count conversion', (tester) async {
    const screen = CountConversionScreen();
    // Value, Length and Weight, in that order.
    Finder input(int i) => find.byType(EditableText).at(i);
    await mount(tester, screen);
    await type(tester, input(0), '40');
    await select(tester, 'From Unit', 'Nm');
    await select(
        tester, 'What do you want to find?', 'Weight from count and length');
    await select(tester, 'Common sample length', 'Lea (120 yd)');
    await type(tester, input(1), '55');
    await select(tester, 'Unit', 'cm');
    await type(tester, input(2), '2.5');
    await select(tester, 'Unit', 'mg', 1);
    await saveAndReopen(tester, screen);
    expect(textOf(tester, input(0)), '40');
    expect(textOf(tester, input(1)), '55');
    expect(textOf(tester, input(2)), '2.5');
    expect(choiceOf(tester, 'From Unit'), 'Nm');
    expect(choiceOf(tester, 'What do you want to find?'),
        'Weight from count and length');
    expect(choiceOf(tester, 'Common sample length'), 'Lea (120 yd)');
    expect(choiceOf(tester, 'Unit'), 'cm');
    expect(choiceOf(tester, 'Unit', 1), 'mg');
  });

  testWidgets('blow room waste', (tester) async {
    const screen = BlowRoomWasteScreen();
    const labels = [
      'Blend1 %age Wt.',
      'Blend2 %age Wt.',
      'Roving %',
      'Sweeping %',
      'Hard waste %',
      'AC fan %',
      'Wt. loss %',
      'Mixing fed (kg)',
      'Material fed (kg)',
    ];
    await mount(tester, screen);
    for (var i = 0; i < labels.length; i++) {
      await type(tester, field(labels[i]), '$i.5');
    }
    await type(tester, field('Total waste (kg)'), '11.5');
    await type(tester, field('Total waste (kg)', 1), '12.5');
    await tap(tester, find.byIcon(Icons.delete).first); // USA
    await tap(tester, find.text('Add cotton'));
    for (var i = 0; i < 5; i++) {
      await type(tester, tableFields(0).at(i), '2$i.5'); // PAK row
    }
    await saveAndReopen(tester, screen);
    for (var i = 0; i < labels.length; i++) {
      expect(textOf(tester, field(labels[i])), '$i.5', reason: labels[i]);
    }
    expect(textOf(tester, field('Total waste (kg)')), '11.5');
    expect(textOf(tester, field('Total waste (kg)', 1)), '12.5');
    expect(find.text('USA'), findsNothing);
    expect(find.text('New Cotton'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      expect(textOf(tester, tableFields(0).at(i)), '2$i.5');
    }
  });

  testWidgets('profit and loss, including cotton and count rows',
      (tester) async {
    const screen = ProfitLossScreen();
    const header = {
      '1 maund = how many kg': ('40.5', '40.5000'),
      'Noil price /kg': ('12.345', '12.345'),
      'Working days per month': ('25', '25'),
      'Export packing rate /lb': ('2', '2.00'),
      'Local packing rate /lb': ('3.5', '3.50'),
      'Shifts per day': ('2', '2'),
      'Spindle cost /spindle/shift': ('16.25', '16.25'),
    };
    Finder rowDropdown(int i) => find.byType(DropdownButton<String>).at(i);
    String? rowChoice(int i) =>
        tester.widget<DropdownButton<String>>(rowDropdown(i)).value;

    await mount(tester, screen);
    for (final entry in header.entries) {
      await type(tester, field(entry.key), entry.value.$1);
    }
    await tap(tester, find.byIcon(Icons.delete).first); // Pak
    await tap(tester, find.text('Add cotton'));
    for (final (i, text) in ['Egypt', '9.5', '81', '71', '100'].indexed) {
      await type(tester, tableFields(0).at(25 + i), text); // new last row
    }
    await tap(tester, find.text('Add count'));
    // Third count row: four fields per row.
    for (final (i, text) in ['20/1', '7.5', '4', '1200'].indexed) {
      await type(tester, tableFields(1).at(8 + i), text);
    }
    await tap(tester, rowDropdown(0));
    await tester.tap(find.text('Carded').last);
    await tester.pumpAndSettle();
    await tap(tester, rowDropdown(1));
    await tester.tap(find.text('Local').last);
    await tester.pumpAndSettle();
    await type(tester, tableFields(2).at(2), '321');

    await saveAndReopen(tester, screen);
    for (final entry in header.entries) {
      expect(textOf(tester, field(entry.key)), entry.value.$2,
          reason: entry.key);
    }
    expect(textOf(tester, tableFields(0).first), 'Usa');
    // Six cottons again (one removed, one added); the new one is last.
    for (final (i, text)
        in ['Egypt', '9.50', '81.00', '71.00', '100.00'].indexed) {
      expect(textOf(tester, tableFields(0).at(25 + i)), text);
    }
    for (final (i, text) in ['20/1', '7.50', '4', '1200'].indexed) {
      expect(textOf(tester, tableFields(1).at(8 + i)), text);
    }
    expect(rowChoice(0), 'Carded');
    expect(rowChoice(1), 'Local');
    expect(textOf(tester, tableFields(2).at(2)), '321.00');
  });

  testWidgets('pressure conversion', (tester) async {
    const screen = PressureConversionScreen();
    await mount(tester, screen);
    await type(tester, field('Value'), '14.5');
    await select(tester, 'Unit', 'PSI');
    await saveAndReopen(tester, screen);
    expect(textOf(tester, field('Value')), '14.5');
    expect(choiceOf(tester, 'Unit'), 'PSI');
  });

  testWidgets('humidity', (tester) async {
    const screen = HumidityScreen();
    const values = {
      'Dry bulb temperature (°F)': '90.5',
      'Wet bulb temperature (°F)': '80',
      'Atmospheric pressure (hPa)': '1000',
    };
    await mount(tester, screen);
    for (final entry in values.entries) {
      await type(tester, field(entry.key), entry.value);
    }
    await select(tester, 'Psychrometer type', 'Natural draft (A=0.0008)');
    await saveAndReopen(tester, screen);
    for (final entry in values.entries) {
      expect(textOf(tester, field(entry.key)), entry.value);
    }
    expect(choiceOf(tester, 'Psychrometer type'), 'Natural draft (A=0.0008)');
  });

  testWidgets('target feasibility', (tester) async {
    const screen = TargetFeasibilityScreen();
    const labels = [
      'Target count (Ne)',
      'Fibre length (mm)',
      'Length uniformity (%)',
      'Micronaire (µg/in)',
      'Fibre strength (g/tex)',
      'Short fibre (%)',
      'Maturity index',
      'Twist multiplier (TM)',
    ];
    await mount(tester, screen);
    for (var i = 0; i < labels.length; i++) {
      await type(tester, field(labels[i]), '${i + 1}.5');
    }
    await select(tester, 'Spinning route', 'Carded ring');
    await saveAndReopen(tester, screen);
    for (var i = 0; i < labels.length; i++) {
      expect(textOf(tester, field(labels[i])), '${i + 1}.5',
          reason: labels[i]);
    }
    expect(choiceOf(tester, 'Spinning route'), 'Carded ring');
  });

  testWidgets('ring doff', (tester) async {
    const screen = RingDoffScreen();
    const styled = {
      'Yarn count (Ne)': '36',
      'Ring cup diameter (mm)': '40',
      'Frame spindles': '1200',
      'Shift length (hours)': '12',
    };
    const manual = {
      'Spindle speed (RPM)': '18000',
      'TPI': '20.5',
      'Ring bobbin weight (g)': '50',
      'Roving package weight (g)': '1600',
    };
    Finder manualField(String label) => find.descendant(
        of: find.widgetWithText(TextField, label),
        matching: find.byType(EditableText));

    await mount(tester, screen);
    await select(tester, 'Calculation mode', 'Manual parameters');
    for (final entry in styled.entries) {
      await type(tester, field(entry.key), entry.value);
    }
    for (final entry in manual.entries) {
      await type(tester, manualField(entry.key), entry.value);
    }
    await saveAndReopen(tester, screen);
    expect(choiceOf(tester, 'Calculation mode'), 'Manual parameters');
    for (final entry in styled.entries) {
      expect(textOf(tester, field(entry.key)), entry.value);
    }
    for (final entry in manual.entries) {
      expect(textOf(tester, manualField(entry.key)), entry.value);
    }
  });

  testWidgets('a failed write says so', (tester) async {
    await mount(tester, const BlowRoomWasteScreen());
    // NaN parses as a double but cannot be written as JSON.
    await type(tester, field('Roving %'), 'NaN');
    await tap(tester, find.text('Save data'));
    expect(find.textContaining('Could not save'), findsOneWidget);
    expect(find.textContaining('Inputs saved'), findsNothing);
  });

  testWidgets('phone menu saves', (tester) async {
    await mount(tester, const PressureConversionScreen(),
        size: const Size(390, 844));
    await type(tester, field('Value'), '7');
    await tap(tester, find.byTooltip('Actions'));
    await tester.tap(find.text('Save data'));
    await tester.pumpAndSettle();
    expect(SavedInputs.read('pressure_conversion')['value'], '7');
  });

  const wrongTypes = '{"department":5,"efficiency":7,"unit":"nope",'
      '"value":[],"findMode":"nope","sampleLength":3,"lengthUnit":"nope",'
      '"weightUnit":{},"calcMode":"nope","yarnCount":false,'
      '"psychrometerType":"nope","spinningRoute":"nope","targetNe":"x",'
      '"blend1Wt":"x","workingDays":1.5,"cottons":[1,null,{"name":2}],'
      '"counts":[{"blend":"nope","channel":4,"frames":"x"},"y"]}';
  for (final corrupt in <Object>['not json {', '[1]', 42, wrongTypes]) {
    testWidgets('corrupt stored value does not crash: $corrupt',
        (tester) async {
      SharedPreferences.setMockInitialValues(
          {for (final key in screens.keys) key: corrupt});
      await SavedInputs.init();
      for (final screen in screens.entries) {
        await mount(tester, screen.value);
        expect(tester.takeException(), isNull, reason: screen.key);
      }
    });
  }
}
