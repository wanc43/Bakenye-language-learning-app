/// Validates the two supported audio source forms used by listening practice.
class ListeningAudioSource {
  const ListeningAudioSource._();

  static String storagePath(Map<String, dynamic> entry) =>
      (entry['storage_path'] as String? ?? '').trim();

  static String directUrl(Map<String, dynamic> entry) =>
      (entry['audio_url'] as String? ?? '').trim();

  static bool isPlayable(Map<String, dynamic> entry) =>
      storagePath(entry).isNotEmpty || directUrl(entry).startsWith('https://');
}
