import 'package:flutter_test/flutter_test.dart';
import 'package:bakenye/services/listening_audio_source.dart';

void main() {
  group('ListeningAudioSource', () {
    test('accepts a private Storage path without a direct URL', () {
      expect(
        ListeningAudioSource.isPlayable({'storage_path': 'approved/word.mp3'}),
        isTrue,
      );
    });

    test('accepts a valid HTTPS direct URL', () {
      expect(
        ListeningAudioSource.isPlayable({'audio_url': 'https://cdn.example/audio.mp3'}),
        isTrue,
      );
    });

    test('rejects missing and non-HTTPS sources', () {
      expect(ListeningAudioSource.isPlayable({}), isFalse);
      expect(
        ListeningAudioSource.isPlayable({'audio_url': 'http://example/audio.mp3'}),
        isFalse,
      );
    });

    test('trims source values before validation', () {
      expect(
        ListeningAudioSource.isPlayable({'storage_path': '  approved/word.mp3  '}),
        isTrue,
      );
    });
  });
}
