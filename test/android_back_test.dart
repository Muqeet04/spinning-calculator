// handlePopRoute is a test-only hook that simulates the Android back button.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spin_logic/app/router.dart';
import 'package:spin_logic/app/theme.dart';

Future<void> openHome(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    child: MaterialApp.router(
        theme: SpinLogicTheme.lightTheme, routerConfig: router),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Android back on a module returns home, not out of the app',
      (tester) async {
    await openHome(tester);
    await tester.tap(find.text('Production Calculation'));
    await tester.pumpAndSettle();
    expect(find.text('Department'), findsOneWidget);

    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Production Calculation'), findsOneWidget);
    expect(find.text('Department'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('Android back on home is left to the system (exits the app)',
      (tester) async {
    await openHome(tester);
    expect(await tester.binding.handlePopRoute(), isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
