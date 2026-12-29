import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bakenye/pages/community_page.dart';
import 'package:bakenye/pages/social_hub_page.dart';
import 'package:bakenye/pages/members_page.dart';

void main() {
  testWidgets('guest sees adult-only community safety information and no social hub entry',
      (WidgetTester tester) async {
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
    expect(find.text('Members'), findsNothing);
  });
  testWidgets('member profile shows public details but respects online-status privacy',
      (WidgetTester tester) async {
    final member = <String, dynamic>{
      'display_name': 'Amina Bakenye',
      'username': 'amina_b',
      'bio': 'Learning and preserving Lukenye.',
      'interests': ['Language', 'Culture'],
      'location_label': 'Lira',
      'show_online_status': false,
      'last_seen_at': DateTime.now().toUtc().toIso8601String(),
      'avatar_path': null,
    };

    await tester.pumpWidget(MaterialApp(
      home: MemberProfilePage(
        member: member,
        onMessage: () async {},
        onBlock: () async {},
        onReport: () async {},
      ),
    ));

    expect(find.text('Amina Bakenye'), findsOneWidget);
    expect(find.text('@amina_b'), findsOneWidget);
    expect(find.text('Learning and preserving Lukenye.'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('Online now'), findsNothing);
  });

  testWidgets('member profile shows online indicator only when opted in',
      (WidgetTester tester) async {
    final member = <String, dynamic>{
      'display_name': 'Test Member',
      'username': 'test_member',
      'bio': '',
      'interests': <String>[],
      'location_label': '',
      'show_online_status': true,
      'last_seen_at': DateTime.now().toUtc().toIso8601String(),
      'avatar_path': null,
    };

    await tester.pumpWidget(MaterialApp(
      home: MemberProfilePage(
        member: member,
        onMessage: () async {},
        onBlock: () async {},
        onReport: () async {},
      ),
    ));

    expect(find.text('Online now'), findsOneWidget);
  });

}
