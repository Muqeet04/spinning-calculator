import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app/router.dart';
import 'app/theme.dart';
import 'core/saved_inputs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await SavedInputs.init();
  } catch (e) {
    debugPrint('Saved inputs unavailable: $e');
  }
  runApp(const ProviderScope(child: MMSpinningCalculatorApp()));
}

class MMSpinningCalculatorApp extends StatelessWidget {
  const MMSpinningCalculatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'MM spinning calculator',
      theme: SpinLogicTheme.lightTheme,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
    );
  }
}
