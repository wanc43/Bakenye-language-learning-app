import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/services/content_category_style.dart';

void main() {
  group('Bakenye content category identity', () {
    test('maps each published content type to its own visual category', () {
      expect(
        BakenyeCategoryStyle.forType('pronunciation_published').category,
        BakenyeContentCategory.learn,
      );
      expect(
        BakenyeCategoryStyle.forType('archive_published').category,
        BakenyeContentCategory.archive,
      );
      expect(
        BakenyeCategoryStyle.forType('video_published').category,
        BakenyeContentCategory.videos,
      );
      expect(
        BakenyeCategoryStyle.forType('admin_media_published').category,
        BakenyeContentCategory.media,
      );
      expect(
        BakenyeCategoryStyle.forType('music_published').category,
        BakenyeContentCategory.music,
      );
      expect(
        BakenyeCategoryStyle.forType('direct_message').category,
        BakenyeContentCategory.community,
      );
    });

    test('uses stable category accents with theme-aware surfaces', () {
      final learn = BakenyeCategoryStyle.forType('pronunciation_published');
      final news = BakenyeCategoryStyle.forType('news_published');

      expect(learn.accent, isNot(news.accent));
      expect(learn.surface(Brightness.light), isNot(learn.surface(Brightness.dark)));
      expect(learn.foreground(Brightness.light), isNot(learn.foreground(Brightness.dark)));
    });

    test('groups related notifications and counts unread items', () {
      final groups = groupBakenyeNotifications([
        {'notification_type': 'video_published', 'is_read': false},
        {'notification_type': 'archive_published', 'is_read': true},
        {'notification_type': 'video_published', 'is_read': true},
        {'notification_type': 'direct_message', 'is_read': false},
      ]);

      expect(groups.length, 3);
      expect(groups[0].style.category, BakenyeContentCategory.videos);
      expect(groups[0].items.length, 2);
      expect(groups[0].unreadCount, 1);
      expect(groups[1].style.category, BakenyeContentCategory.archive);
      expect(groups[2].style.category, BakenyeContentCategory.community);
      expect(groups[2].unreadCount, 1);
    });

    test('unknown notification types use the neutral updates identity', () {
      expect(
        BakenyeCategoryStyle.forType('unrecognized_event').category,
        BakenyeContentCategory.system,
      );
    });
  });
}
