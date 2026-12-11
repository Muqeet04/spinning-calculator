import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';
import '../widgets/page_scaffold.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static const _modules = [
    (
      Icons.factory_outlined,
      'Production Calculation',
      'Carding, draw frame, comber, simplex, ring frame, winding',
      '/production',
    ),
    (
      Icons.swap_horiz,
      'Count Conversion',
      'Ne, Nm, Tex, Denier — convert between yarn count systems',
      '/count-conversion',
    ),
    (
      Icons.cleaning_services_outlined,
      'Blow Room & Card Waste',
      'Waste %, lap/sliver output, combined process loss',
      '/blow-room-waste',
    ),
    (
      Icons.payments_outlined,
      'Profit/Loss Calculations',
      'Cotton blend table, spindle-cost & per-count cost',
      '/profit-loss',
    ),
    (
      Icons.speed,
      'Pressure Conversion',
      'Bar, PSI, kg/cm², kPa, mmHg, atm conversions',
      '/pressure-conversion',
    ),
    (
      Icons.water_drop_outlined,
      'Relative Humidity Calculator',
      'Dry & wet bulb to RH% psychrometer reading',
      '/humidity',
    ),
    (
      Icons.flag_outlined,
      'Target Count Feasibility',
      'Screen a cotton lot against a target Ne count',
      '/target-feasibility',
    ),
    (
      Icons.autorenew,
      'Ring Doff & Roving Consumption',
      'Doff time, roving packages, OPS from yarn count',
      '/ring-doff',
    ),
    (
      Icons.warehouse_outlined,
      'New Mills Plan',
      'Bags required to blow room lines, cards & simplex machines',
      '/new-mills-plan',
    ),
    (
      Icons.balance,
      'Spin Plan (auto-balance)',
      'Auto-balance every department from ring frame',
      '/spin-plan',
    ),
  ];

  // Indexes into _modules, grouped by what the engineer is trying to do.
  static const _groups = [
    ('Plan the mill', [8, 9]),
    ('Produce', [0, 2, 7]),
    ('Cost and check', [3, 6]),
    ('Convert', [1, 4, 5]),
  ];

  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'MM spinning calculator',
    subtitle:
        'Complete 10-module engineering, plant balancing, and costing suite for spinning mills.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final columns = constraints.maxWidth > 800 * scale.clamp(1, 1.5)
                ? 2
                : 1;
            final width = (constraints.maxWidth - 18 * (columns - 1)) / columns;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (name, indexes) in _groups) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Semantics(
                      header: true,
                      child: Text(
                        name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 18,
                    runSpacing: 18,
                    children: [
                      for (final i in indexes)
                        SizedBox(
                          width: width,
                          child: _buildModuleCard(context, _modules[i]),
                        ),
                    ],
                  ),
                  const SizedBox(height: 28),
                ],
              ],
            );
          },
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: _cardDecoration(),
          child: const Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Icon(Icons.check_circle, color: SpinColors.successGreen, size: 18),
              Text(
                'Works offline, inputs stay on this device',
                style: TextStyle(
                  color: SpinColors.successGreen,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '© MM spinning calculator • Designed & engineered by Muqeet Mahmood',
                textAlign: TextAlign.center,
                style: TextStyle(color: SpinColors.textSecondary, fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  BoxDecoration _cardDecoration() => BoxDecoration(
    color: SpinColors.cardWhite,
    borderRadius: BorderRadius.circular(14),
    border: Border.all(color: SpinColors.borderLight),
  );

  Widget _buildModuleCard(
    BuildContext context,
    (IconData, String, String, String) module,
  ) => Material(
    color: SpinColors.cardWhite,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: SpinColors.borderLight),
    ),
    child: InkWell(
      onTap: () => context.go(module.$4),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 112),
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: SpinColors.coolGreyBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(module.$1, color: SpinColors.royalBlue, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    module.$2,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    module.$3,
                    style: const TextStyle(
                      color: SpinColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.chevron_right,
              color: SpinColors.textSecondary,
              size: 20,
            ),
          ],
        ),
      ),
    ),
  );
}
