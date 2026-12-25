import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../lib/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('theme choice toggles and survives an app restart', (tester) async {
    await tester.pumpWidget(const BakenyeApp());
    await tester.pumpAndSettle();

    expect(find.byTooltip('Switch to dark theme'), findsOneWidget);

    await tester.tap(find.byTooltip('Switch to dark theme'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Switch to light theme'), findsOneWidget);

    // Recreate the app to verify the selected theme is restored from storage.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const BakenyeApp());
    await tester.pumpAndSettle();

    expect(find.byTooltip('Switch to light theme'), findsOneWidget);
  });
}
