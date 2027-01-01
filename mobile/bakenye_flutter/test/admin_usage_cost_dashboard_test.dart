import 'package:flutter_test/flutter_test.dart';
import '../lib/services/usage_cost_calculations.dart';

void main() {
  group('Usage dashboard calculations', () {
    test('annual projection uses twelve recurring monthly totals', () {
      final monthly = UsageCostCalculations.monthlyRecurring(25, 4);
      expect(monthly, 29);
      expect(UsageCostCalculations.annualRecurring(monthly), 348);
    });

    test('registered stores do not add one-time fees again', () {
      expect(UsageCostCalculations.pendingOneTimeFees(
        playRegistered: true, playFee: 25,
        microsoftStoreRegistered: false, microsoftStoreFee: 0,
      ), 0);
      expect(UsageCostCalculations.pendingOneTimeFees(
        playRegistered: false, playFee: 25,
        microsoftStoreRegistered: false, microsoftStoreFee: 0,
      ), 25);
    });

    test('monthly and annual budget warnings respect the threshold', () {
      expect(UsageCostCalculations.overBudgetThreshold(40, 50, 80), isTrue);
      expect(UsageCostCalculations.overBudgetThreshold(39.99, 50, 80), isFalse);
      expect(UsageCostCalculations.overBudgetThreshold(10, 0, 80), isFalse);
    });
  });
}
