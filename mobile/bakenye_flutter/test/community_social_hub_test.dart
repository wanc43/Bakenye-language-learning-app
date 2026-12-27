import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bakenye/pages/community_page.dart';
import 'package:bakenye/pages/social_hub_page.dart';

void main() {
  testWidgets('guest sees adult-only community safety information and no social hub entry',
      (WidgetTester tester) async {
    await tester.view.setPhysicalSize(const Size(1200, 900));
    await tester.view.setDevicePixelRatio(1);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(
      home: CommunityPage(supabaseConfigured: false),
    ));

    expect(find.textContaining('aged 18 and over'), findsOneWidget);
    final safetyCopy = find.textContaining('Member connections require consent');
    await tester.scrollUntilVisible(
      safetyCopy,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(safetyCopy, findsOneWidget);
    expect(find.text('Member social hub'), findsNothing);
    expect(find.textContaining('Members under 18'), findsNothing);
  });

  testWidgets('social hub blocks access until a member signs in',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: SocialHubPage(supabaseConfigured: false),
    ));

    expect(find.text('Sign in to access the adult community.'), findsOneWidget);
    expect(find.text('Discover'), findsNothing);
  });
}
