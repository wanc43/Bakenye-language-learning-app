import 'package:flutter_test/flutter_test.dart';
import 'package:bakenye/widgets/voice_note_widgets.dart';

void main() {
  test('caps voice notes at two minutes', () {
    expect(voiceNoteMaximumDuration, const Duration(minutes: 2));
  });

  group('formatVoiceDuration', () {
    test('formats minutes and seconds with leading zeroes', () {
      expect(formatVoiceDuration(const Duration(seconds: 5)), '00:05');
      expect(formatVoiceDuration(const Duration(seconds: 65)), '01:05');
      expect(formatVoiceDuration(const Duration(minutes: 2)), '02:00');
    });

    test('does not display fractional seconds', () {
      expect(
        formatVoiceDuration(const Duration(milliseconds: 1999)),
        '00:01',
      );
    });
  });
}
