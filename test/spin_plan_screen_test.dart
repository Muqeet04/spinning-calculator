import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spin_logic/core/saved_inputs.dart';
import 'package:spin_logic/ui/screens/spin_plan_screen.dart';
import 'package:spin_logic/ui/widgets/result_tile.dart';
import 'package:spin_logic/ui/widgets/styled_dropdown.dart';
import 'package:spin_logic/ui/widgets/styled_text_field.dart';

Future<void> mount(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(2400, 2400);
  addTearDown(tester.view.reset);
  // Drop the old State so initState runs again.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(const MaterialApp(home: SpinPlanScreen()));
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

String? tile(WidgetTester tester, String label) => tester
    .widget<ResultTile>(
        find.byWidgetPredicate((w) => w is ResultTile && w.label == label))
    .value;

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SavedInputs.init();
  });

  testWidgets('ring frames and spindles drive the plan', (tester) async {
    await mount(tester);
    expect(textOf(tester, field('O.P.S')), '6.02');
    expect(tile(tester, 'Total bags/day'), '205.9');
    final card = tile(tester, 'Card output kg/day');

    await type(tester, field('Frames'), '20');
    expect(tile(tester, 'Total bags/day'), '411.8');
    expect(tile(tester, 'Card output kg/day'), isNot(card));

    await type(tester, field('Spindles/Frame'), '912');
    expect(tile(tester, 'Total bags/day'), '205.9');
    expect(tile(tester, 'Card output kg/day'), card);
  });

  testWidgets('OPS follows the reference until edited', (tester) async {
    await mount(tester);
    await select(tester, 'Quality', 'Carded');
    expect(textOf(tester, field('O.P.S')), '7.35');
    await type(tester, field('O.P.S'), '5');
    await type(tester, field('Count (Ne)'), '30');
    expect(textOf(tester, field('O.P.S')), '5');
  });

  testWidgets('add and delete the right row', (tester) async {
    await mount(tester);
    await tap(tester, find.text('Add count'));
    await type(tester, field('Count (Ne)', 1), '30');
    await type(tester, field('Frames', 1), '5');
    await tap(tester, find.byTooltip('Delete count').first);
    expect(textOf(tester, field('Count (Ne)')), '30');
    expect(textOf(tester, field('Frames')), '5');
    expect(tile(tester, 'Total ring frames'), '5');

    await tap(tester, find.byTooltip('Delete count'));
    expect(find.text('Add at least one count.'), findsWidgets);
    expect(tile(tester, 'Total bags/day'), '-');
    expect(tester.takeException(), isNull);
  });

  testWidgets('limited machines show a shortfall', (tester) async {
    await mount(tester);
    expect(find.text('Shortfall'), findsNothing);
    await type(tester, field('Cards'), '1');
    expect(find.text('Shortfall'), findsOneWidget);
    await type(tester, field('Cards'), '');
    expect(find.text('Shortfall'), findsNothing);
  });

  testWidgets('invalid input shows the error, never NaN', (tester) async {
    await mount(tester);
    for (final (label, value, error) in [
      ('Bag weight lbs', '', 'Bag weight must be a positive number.'),
      ('Frames', '', 'Row 1: frames is missing.'),
      ('Cards', '2.5', 'Cards must be a whole number or blank.'),
      ('Cards speed (kg/hr)', '.', 'Cards speed must be a positive number.'),
    ]) {
      await mount(tester);
      await type(tester, field(label), value);
      expect(find.text(error), findsWidgets, reason: label);
      expect(tile(tester, 'Total bags/day'), '-');
      expect(find.textContaining('NaN'), findsNothing);
      expect(find.textContaining('Infinity'), findsNothing);
    }
  });

  testWidgets('save and restore every kind of input', (tester) async {
    await mount(tester);
    await type(tester, field('Mill Name'), 'QA Mill');
    await type(tester, field('Noil %'), '17');
    await select(tester, 'Balance by', 'Decimal machines');
    await type(tester, field('Cards'), '1');
    await type(tester, field('Combers speed (nips/min)'), '450');
    await select(tester, 'Cards type', 'Narrow (55 kg/hr)');
    await tap(tester, find.text('Add count'));
    await type(tester, field('Count (Ne)', 1), '30');
    await select(tester, 'Quality', 'Carded', 1);
    await select(tester, 'Application', 'Hosiery', 1);
    await select(tester, 'Blend', 'Blend 3', 1);
    await type(tester, field('Frames', 1), '4');
    await type(tester, field('Spindles/Frame', 1), '1200');
    await type(tester, field('O.P.S', 1), '8.8');
    final total = tile(tester, 'Total bags/day');

    await tap(tester, find.text('Save data'));
    await mount(tester);

    expect(textOf(tester, field('Mill Name')), 'QA Mill');
    expect(textOf(tester, field('Noil %')), '17');
    expect(choiceOf(tester, 'Balance by'), 'Decimal machines');
    expect(textOf(tester, field('Cards')), '1');
    expect(textOf(tester, field('Combers speed (nips/min)')), '450');
    expect(choiceOf(tester, 'Cards type'), 'Narrow');
    expect(textOf(tester, field('Count (Ne)', 1)), '30');
    expect(choiceOf(tester, 'Quality', 1), 'Carded');
    expect(choiceOf(tester, 'Application', 1), 'Hosiery');
    expect(choiceOf(tester, 'Blend', 1), '3');
    expect(textOf(tester, field('Frames', 1)), '4');
    expect(textOf(tester, field('Spindles/Frame', 1)), '1200');
    expect(textOf(tester, field('O.P.S', 1)), '8.8');
    expect(tile(tester, 'Total bags/day'), total);
  });

  testWidgets('damaged saved data is ignored', (tester) async {
    await SavedInputs.write('spin_plan', {
      'bag': 5,
      'balance': 'nope',
      'rows': [1, {'quality': 'x', 'blend': 9, 'count': 40}],
    });
    await mount(tester);
    expect(textOf(tester, field('Bag weight lbs')), '100');
    expect(choiceOf(tester, 'Balance by'), 'Reducing speed');
    expect(choiceOf(tester, 'Blend'), '1');
    expect(tester.takeException(), isNull);
  });
}
