import 'dart:collection';

import 'package:flutter/material.dart';

enum BakenyeContentCategory {
  learn,
  explore,
  community,
  news,
  videos,
  music,
  archive,
  media,
  system,
}

class BakenyeCategoryStyle {
  const BakenyeCategoryStyle({
    required this.category,
    required this.label,
    required this.icon,
    required this.accent,
  });

  final BakenyeContentCategory category;
  final String label;
  final IconData icon;
  final Color accent;

  Color surface(Brightness brightness) =>
      accent.withValues(alpha: brightness == Brightness.dark ? .22 : .10);

  Color foreground(Brightness brightness) =>
      brightness == Brightness.dark ? Color.lerp(accent, Colors.white, .28)! : accent;

  static const Map<BakenyeContentCategory, BakenyeCategoryStyle> _styles = {
    BakenyeContentCategory.learn: BakenyeCategoryStyle(
      category: BakenyeContentCategory.learn,
      label: 'Learn',
      icon: Icons.school_rounded,
      accent: Color(0xFF16877F),
    ),
    BakenyeContentCategory.explore: BakenyeCategoryStyle(
      category: BakenyeContentCategory.explore,
      label: 'Explore',
      icon: Icons.explore_rounded,
      accent: Color(0xFF4F875E),
    ),
    BakenyeContentCategory.community: BakenyeCategoryStyle(
      category: BakenyeContentCategory.community,
      label: 'Community',
      icon: Icons.groups_rounded,
      accent: Color(0xFF4778B5),
    ),
    BakenyeContentCategory.news: BakenyeCategoryStyle(
      category: BakenyeContentCategory.news,
      label: 'News',
      icon: Icons.newspaper_rounded,
      accent: Color(0xFFB7791F),
    ),
    BakenyeContentCategory.videos: BakenyeCategoryStyle(
      category: BakenyeContentCategory.videos,
      label: 'Videos',
      icon: Icons.play_circle_fill_rounded,
      accent: Color(0xFFC45B4A),
    ),
    BakenyeContentCategory.music: BakenyeCategoryStyle(
      category: BakenyeContentCategory.music,
      label: 'Music',
      icon: Icons.library_music_rounded,
      accent: Color(0xFF8056A8),
    ),
    BakenyeContentCategory.archive: BakenyeCategoryStyle(
      category: BakenyeContentCategory.archive,
      label: 'Heritage & archive',
      icon: Icons.auto_stories_rounded,
      accent: Color(0xFF527C89),
    ),
    BakenyeContentCategory.media: BakenyeCategoryStyle(
      category: BakenyeContentCategory.media,
      label: 'Published media',
      icon: Icons.perm_media_rounded,
      accent: Color(0xFF63758B),
    ),
    BakenyeContentCategory.system: BakenyeCategoryStyle(
      category: BakenyeContentCategory.system,
      label: 'Updates',
      icon: Icons.notifications_rounded,
      accent: Color(0xFF687486),
    ),
  };

  static BakenyeCategoryStyle forType(String rawType) {
    final type = rawType.toLowerCase();
    final category = type.contains('admin_media')
        ? BakenyeContentCategory.media
        : type.contains('pronunciation') ||
                type.contains('lesson') ||
                type.contains('course') ||
                type.contains('exercise') ||
                type.contains('learning')
            ? BakenyeContentCategory.learn
            : type.contains('archive') ||
                    type.contains('document') ||
                    type.contains('cultural') ||
                    type.contains('heritage')
                ? BakenyeContentCategory.archive
                : type.contains('message') ||
                        type.contains('group') ||
                        type.contains('community') ||
                        type.contains('post') ||
                        type.contains('comment')
                    ? BakenyeContentCategory.community
                    : type.contains('news') || type.contains('announcement')
                        ? BakenyeContentCategory.news
                        : type.contains('video') || type.contains('clip')
                            ? BakenyeContentCategory.videos
                            : type.contains('music') || type.contains('audio')
                                ? BakenyeContentCategory.music
                                : BakenyeContentCategory.system;
    return _styles[category]!;
  }

  static BakenyeCategoryStyle forCategory(BakenyeContentCategory category) =>
      _styles[category]!;
}

class BakenyeNotificationGroup {
  const BakenyeNotificationGroup({
    required this.style,
    required this.items,
  });

  final BakenyeCategoryStyle style;
  final List<Map<String, dynamic>> items;

  int get unreadCount =>
      items.where((item) => item['is_read'] != true).length;
}

List<BakenyeNotificationGroup> groupBakenyeNotifications(
  List<Map<String, dynamic>> notifications,
) {
  final grouped = LinkedHashMap<BakenyeContentCategory, List<Map<String, dynamic>>>();
  for (final notification in notifications) {
    final type = notification['notification_type']?.toString() ?? '';
    final category = BakenyeCategoryStyle.forType(type).category;
    grouped.putIfAbsent(category, () => []).add(notification);
  }
  return grouped.entries
      .map((entry) => BakenyeNotificationGroup(
            style: BakenyeCategoryStyle.forCategory(entry.key),
            items: List.unmodifiable(entry.value),
          ))
      .toList(growable: false);
}
