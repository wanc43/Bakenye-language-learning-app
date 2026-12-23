import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bakenye/services/learning_content_cache.dart';
import 'package:bakenye/services/pending_learning_attempt_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  test('published learning content is cached without expiring media tokens', () async {
    await LearningContentCache.save('lesson.demo', [
      {
        'id': 'lesson-1',
        'title': 'Greetings',
        'content': [
          {'type': 'paragraph', 'text': 'A greeting lesson.'},
          {
            'type': 'audio',
            'title': 'Speaker recording',
            'audio_url': 'https://example.test/audio.mp3?token=temporary-secret',
          },
        ],
      },
    ]);

    final cached = await LearningContentCache.read('lesson.demo');
    expect(cached, isNotNull);
    expect(cached!.single['title'], 'Greetings');
    final blocks = cached.single['content'] as List<dynamic>;
    expect(blocks.first['text'], 'A greeting lesson.');
    expect(blocks.last.containsKey('audio_url'), isFalse);
  });

  test('pending attempts can be enumerated and cleared per account', () async {
    await PendingLearningAttemptStore.save(
      userId: 'user-1',
      lessonId: 'lesson-1',
      requestId: 'request-1',
      answers: {'exercise-1': 'a'},
    );

    final queued = await PendingLearningAttemptStore.listForUser('user-1');
    expect(queued, hasLength(1));
    expect(queued.single.lessonId, 'lesson-1');
    expect(queued.single.requestId, 'request-1');
    expect(queued.single.answers, {'exercise-1': 'a'});
    expect(await PendingLearningAttemptStore.listForUser('other-user'), isEmpty);

    await PendingLearningAttemptStore.clear(userId: 'user-1', lessonId: 'lesson-1');
    expect(await PendingLearningAttemptStore.listForUser('user-1'), isEmpty);
  });
}
