// Regressions: text must not be rewritten while typing, and deleting a row
// must remove that row's fields.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spin_logic/app/router.dart';
import 'package:spin_logic/ui/screens/blow_room_waste_screen.dart';
import 'package:spin_logic/ui/screens/profit_loss_screen.dart';
import 'package:spin_logic/ui/widgets/styled_text_field.dart';

Future<void> mount(WidgetTester tester, Widget screen) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(2400, 2400);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pumpAndSettle();
}

Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate(
        (w) => w is StyledTextField && w.label == label),
    matching: find.byType(EditableText));

Finder tableFields([int table = 0]) => find.descendant(
    of: find.byType(DataTable).at(table), matching: find.byType(EditableText));

String textOf(WidgetTester tester, Finder f) =>
    tester.widget<EditableText>(f).controller.text;

Future<void> type(WidgetTester tester, Finder f, String text) async {
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pumpAndSettle();
  expect(textOf(tester, f), text);
}

void main() {
  testWidgets('profit/loss header fields keep exactly what was typed',
      (tester) async {
    await mount(tester, const ProfitLossScreen());
    for (final label in [
      '1 maund = how many kg',
      'Noil price /kg',
      'Working days per month',
      'Export packing rate /lb',
      'Local packing rate /lb',
      'Shifts per day',
      'Spindle cost /spindle/shift',
    ]) {
      await type(tester, field(label), '5');
      await type(tester, field(label), '');
    }
  });

  testWidgets('blow room table and card feed keep text and focus',
      (tester) async {
    await mount(tester, const BlowRoomWasteScreen());
    await type(tester, tableFields().first, '1');
    await type(tester, tableFields().first, '12.');
    final feed = field('Material fed (kg)');
    await type(tester, feed, '5');
    expect(tester.widget<EditableText>(feed).focusNode.hasFocus, isTrue);

    final copy = find.text('Use blow room output as feed');
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(textOf(tester, feed), '920.0');
  });

  testWidgets('deleting a profit/loss cotton removes that cotton',
      (tester) async {
    await mount(tester, const ProfitLossScreen());
    await tester.ensureVisible(find.byIcon(Icons.delete).first);
    await tester.tap(find.byIcon(Icons.delete).first);
    await tester.pumpAndSettle();
    expect(textOf(tester, tableFields().first), 'Usa');
  });

  testWidgets('deleting a profit/loss count updates both count tables',
      (tester) async {
    await mount(tester, const ProfitLossScreen());
    final saleOfSecond = tableFields(2).at(1);
    await type(tester, saleOfSecond, '321');
    // Six cotton rows come first, so index 6 is the first count row.
    final delete = find.byIcon(Icons.delete).at(6);
    await tester.ensureVisible(delete);
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(textOf(tester, tableFields(1).first), '30/1 Carded');
    expect(textOf(tester, tableFields(2).first), '321');
  });

  testWidgets('deleting a blow room cotton removes that row\'s values',
      (tester) async {
    await mount(tester, const BlowRoomWasteScreen());
    // Row 1 yield is 92.0, row 2 yield is 90.0.
    await tester.ensureVisible(find.byIcon(Icons.delete).first);
    await tester.tap(find.byIcon(Icons.delete).first);
    await tester.pumpAndSettle();
    expect(textOf(tester, tableFields().at(1)), '90.0');
  });

  testWidgets('hidden planners are not offered and old links go home',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    for (final link in ['/spin-plan', '/new-mills-plan', '/nope']) {
      router.go(link);
      await tester.pumpAndSettle();
      expect(find.text('Count Conversion'), findsOneWidget, reason: link);
    }
    expect(find.text('New Mills Plan'), findsNothing);
    expect(find.text('Spin Plan (auto-balance)'), findsNothing);
    expect(find.text('Save data'), findsNothing);
  });
}
