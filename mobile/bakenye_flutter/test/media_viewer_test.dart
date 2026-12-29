import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bakenye/pages/media_viewer_page.dart';

void main() {
  testWidgets('unsupported media shows a clear fallback', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: MediaViewerPage(url: 'https://example.com/file', type: 'unknown', title: 'Recording'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Recording'), findsOneWidget);
    expect(find.textContaining('Media could not be opened'), findsOneWidget);
  });
}
