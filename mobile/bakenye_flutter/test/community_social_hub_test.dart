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

  test('safety report reasons retain safeguarding categories', () {
    expect(memberSafetyReportReasons, contains('self_harm'));
    expect(memberSafetyReportReasons, contains('underage_safety'));
  });

  test('online presence rejects future timestamps and stale timestamps', () {
    final now = DateTime.utc(2027, 1, 1, 12);
    expect(
      isMemberOnline(
        showOnlineStatus: true,
        lastSeenAt: now.add(const Duration(minutes: 1)).toIso8601String(),
        now: now,
      ),
      isFalse,
    );
    expect(
      isMemberOnline(
        showOnlineStatus: true,
        lastSeenAt: now.subtract(const Duration(minutes: 3)).toIso8601String(),
        now: now,
      ),
      isFalse,
    );
    expect(
      isMemberOnline(
        showOnlineStatus: false,
        lastSeenAt: now.toIso8601String(),
        now: now,
      ),
      isFalse,
    );
    expect(
      isMemberOnline(
        showOnlineStatus: true,
        lastSeenAt: now.subtract(const Duration(seconds: 30)).toIso8601String(),
        now: now,
      ),
      isTrue,
    );
  });

  test('group-message notifications route to Groups, not Messages', () {
    expect(socialNotificationTabForType('group_message'), 2);
    expect(socialNotificationTabForType('direct_message'), 1);
    expect(socialNotificationTabForType('message_request'), 1);
  });

  test('non-social notifications retain their exact app destinations', () {
    expect(socialNotificationDestinationForType('lesson_published'), 1);
    expect(socialNotificationDestinationForType('news_published'), 5);
    expect(socialNotificationDestinationForType('music_published'), 6);
  });

}

