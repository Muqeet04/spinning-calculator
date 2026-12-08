import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spin_logic/core/saved_inputs.dart';
import 'package:spin_logic/ui/screens/new_mills_plan_screen.dart';
import 'package:spin_logic/ui/widgets/result_tile.dart';
import 'package:spin_logic/ui/widgets/styled_dropdown.dart';
import 'package:spin_logic/ui/widgets/styled_text_field.dart';

Future<void> mount(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(2400, 2400);
  addTearDown(tester.view.reset);
  // Drop the old State so initState runs again.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(const MaterialApp(home: NewMillsPlanScreen()));
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder field(String label, [int index = 0]) => find.descendant(
    of: find
        .byWidgetPredicate((w) => w is StyledTextField && w.label == label)
        .at(index),
    matching: find.byType(EditableText));

String textOf(WidgetTester tester, String label, [int index = 0]) =>
    tester.widget<EditableText>(field(label, index)).controller.text;

Future<void> type(WidgetTester tester, String label, String text,
    [int index = 0]) async {
  await tester.ensureVisible(field(label, index));
  await tester.enterText(field(label, index), text);
  await tester.pumpAndSettle();
}

Finder dropdown(String label, [int index = 0]) =>
    find.widgetWithText(StyledDropdown<String>, label).at(index);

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

String tile(WidgetTester tester, String label) => tester
    .widget<ResultTile>(find
        .byWidgetPredicate((w) => w is ResultTile && w.label == label)
        .first)
    .value!;

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SavedInputs.init();
  });

  testWidgets('seed values come from the calculation', (tester) async {
    await mount(tester);
    for (final value in [
      '22.910', '21.262', '5.981', '7.178', '58.63', '89.86', '51.65',
      '60.26', '27.94', '202.47', '57.39', '66.96', //
    ]) {
      expect(find.text(value), findsWidgets, reason: value);
    }
    expect(tile(tester, 'Total Bags Required'), '200.0');
    expect(tile(tester, 'Total Frames Used'), '10');
    expect(
        tile(tester, 'Simplex machines & flyers required'), '4 (576 flyers)');
  });

  testWidgets('changing inputs changes results', (tester) async {
    await mount(tester);
    final frames = tile(tester, 'Total Frames Required');
    final cards = tile(tester, 'Cards required');
    await type(tester, 'Bags Req.', '300');
    expect(tile(tester, 'Total Bags Required'), '400.0');
    expect(tile(tester, 'Total Frames Required'), isNot(frames));
    expect(tile(tester, 'Cards required'), isNot(cards));

    final wide = tile(tester, 'Cards required');
    await select(tester, 'Card Feed Width', 'Narrow (55 kg/hr)');
    expect(tile(tester, 'Cards required'), isNot(wide));
  });

  testWidgets('rows can be added and the chosen one deleted', (tester) async {
    await mount(tester);
    await tap(tester, find.text('Add count'));
    expect(find.text('Count 3'), findsOneWidget);
    expect(find.text('Row 3: count is missing.'), findsWidgets);

    await type(tester, 'Count (Ne)', '20', 2);
    await type(tester, 'Bags Req.', '50', 2);
    expect(tile(tester, 'Total Bags Required'), '250.0');

    await tap(tester, find.byTooltip('Delete count 1'));
    expect(textOf(tester, 'Count (Ne)'), '30');
    expect(textOf(tester, 'Count (Ne)', 1), '20');
    expect(tile(tester, 'Total Bags Required'), '150.0');

    await tap(tester, find.byTooltip('Delete count 2'));
    await tap(tester, find.byTooltip('Delete count 1'));
    expect(find.text('Add at least one count.'), findsWidgets);
    expect(tile(tester, 'Total Bags Required'), '-');
  });

  testWidgets('invalid input shows dashes and the error', (tester) async {
    await mount(tester);
    for (final (label, bad) in [
      ('Bag weight (lbs)', ''),
      ('Working hours/day', '0'),
      ('Spindles/Frame (Ring)', '.'),
      ('Waste margin %', '100'),
      ('Count (Ne)', '0'),
    ]) {
      await mount(tester);
      await type(tester, label, bad);
      expect(tile(tester, 'Total Bags Required'), '-', reason: label);
      expect(tile(tester, 'Cards required'), '-', reason: label);
      expect(find.textContaining('NaN'), findsNothing, reason: label);
      expect(find.textContaining('Infinity'), findsNothing, reason: label);
      expect(find.textContaining(RegExp(r'(must|missing|cannot)')),
          findsWidgets,
          reason: label);
    }
  });

  testWidgets('save data restores inputs and rows', (tester) async {
    await mount(tester);
    await type(tester, 'Mill Name', 'QA Mill');
    await type(tester, 'No. of spindles (informational)', '25000');
    await type(tester, 'Spindles/Frame (Ring)', '1200');
    await type(tester, 'Bag weight (lbs)', '110');
    await type(tester, 'Working hours/day', '20');
    await type(tester, 'Noil %', '16');
    await type(tester, 'Waste margin %', '7');
    await select(tester, 'Card Feed Width', 'Narrow (55 kg/hr)');
    await select(tester, 'Blend', 'Two blends');
    await select(tester, 'Application', 'Hosiery', 1);
    await type(tester, 'Manual OPS (blank = calculated)', '6.5', 1);
    await tap(tester, find.text('Add count'));
    await select(tester, 'Quality', 'Carded', 2);
    await type(tester, 'Count (Ne)', '20', 2);
    await type(tester, 'Bags Req.', '50', 2);
    final frames = tile(tester, 'Total Frames Required');

    await tap(tester, find.text('Save data'));
    await mount(tester);

    expect(textOf(tester, 'Mill Name'), 'QA Mill');
    expect(textOf(tester, 'No. of spindles (informational)'), '25000');
    expect(textOf(tester, 'Spindles/Frame (Ring)'), '1200');
    expect(textOf(tester, 'Noil %'), '16');
    expect(textOf(tester, 'Waste margin %'), '7');
    expect(textOf(tester, 'Manual OPS (blank = calculated)', 1), '6.5');
    expect(textOf(tester, 'Count (Ne)', 2), '20');
    expect(textOf(tester, 'Bags Req.', 2), '50');
    expect(
        tester.widget<StyledDropdown<String>>(dropdown('Quality', 2)).value,
        'Carded');
    expect(tile(tester, 'Total Frames Required'), frames);
  });

  testWidgets('malformed saved data is ignored', (tester) async {
    SharedPreferences.setMockInitialValues(
        {'new_mills': '{"spindles":5,"cardFeed":"?","rows":[1,{"count":2}]}'});
    await SavedInputs.init();
    await mount(tester);
    expect(textOf(tester, 'Spindles/Frame (Ring)'), '1824');
    expect(find.text('Count 1'), findsOneWidget);
    expect(find.text('Count 2'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
