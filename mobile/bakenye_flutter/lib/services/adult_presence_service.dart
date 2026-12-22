import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdultPresenceService {
  AdultPresenceService._();
  static final AdultPresenceService instance = AdultPresenceService._();

  final ValueNotifier<Set<String>> onlineUserIds = ValueNotifier<Set<String>>({});
  RealtimeChannel? _channel;
  SupabaseClient get _db => Supabase.instance.client;

  Future<void> refresh() async {
    await stop();
    final user = _db.auth.currentUser;
    if (user == null) return;
    try {
      final allowed = await _db.rpc('can_use_adult_presence') as bool? ?? false;
      if (!allowed || _db.auth.currentUser?.id != user.id) return;
      final channel = _db.channel(
        'bakenye:presence:adults',
        opts: RealtimeChannelConfig(private: true, key: user.id),
      );
      _channel = channel;
      channel.onPresenceSync((_) {
        final next = <String>{};
        final state = channel.presenceState();
        for (final client in state) {
          for (final presence in client.presences) {
            final id = presence.payload['user_id']?.toString();
            if (id != null && id.isNotEmpty) next.add(id);
          }
        }
        onlineUserIds.value = next;
      }).subscribe((status, error) async {
        if (status == RealtimeSubscribeStatus.subscribed &&
            _db.auth.currentUser?.id == user.id) {
          final canTrack = await _db.rpc('can_track_adult_presence') as bool? ?? false;
          if (canTrack && _db.auth.currentUser?.id == user.id) {
            await channel.track({
              'user_id': user.id,
              'online_at': DateTime.now().toUtc().toIso8601String(),
            });
          }
        }
      });
    } catch (_) {
      onlineUserIds.value = {};
    }
  }

  Future<void> stop() async {
    final channel = _channel;
    _channel = null;
    onlineUserIds.value = {};
    if (channel != null) {
      try {
        await channel.untrack();
      } catch (_) {}
      await _db.removeChannel(channel);
    }
  }
}
