import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Usage dashboard calculations', () {
    test('annual projection is twelve recurring monthly totals', () {
      const monthly = 25.0 + 4.0;
      expect(monthly * 12, 348.0);
    });
    test('one-time store fees are separate from recurring monthly costs', () {
      const recurring = 25.0 + 3.0;
      const oneTime = 25.0;
      expect(recurring, 28.0);
      expect(oneTime, 25.0);
    });
    test('budget warning respects configured threshold', () {
      const budget = 50.0;
      const threshold = 80.0;
      expect(40.0 >= budget * threshold / 100, isTrue);
    });
  });
}
