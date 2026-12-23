import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'pending_learning_attempt_store.dart';

/// Replays locally saved attempts when the signed-in user has connectivity.
/// The same request UUID is reused, so server-side idempotency prevents double
/// scoring if a response was lost before the local queue was cleared.
class LearningSyncService with WidgetsBindingObserver {
  LearningSyncService(this._client);

  final SupabaseClient _client;
  StreamSubscription<List<ConnectivityResult>>? _connectivity;
  StreamSubscription<AuthState>? _auth;
  bool _started = false;
  bool _syncing = false;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _connectivity = Connectivity().onConnectivityChanged.listen((results) {
      if (!results.contains(ConnectivityResult.none)) {
        unawaited(syncPendingAttempts());
      }
    });
    _auth = _client.auth.onAuthStateChange.listen((_) {
      unawaited(syncPendingAttempts());
    });
    await syncPendingAttempts();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(syncPendingAttempts());
    }
  }

  Future<void> syncPendingAttempts() async {
    if (_syncing || _client.auth.currentUser == null) return;
    _syncing = true;
    try {
      final connection = await Connectivity().checkConnectivity();
      if (connection.contains(ConnectivityResult.none)) return;
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return;
      final pending = await PendingLearningAttemptStore.listForUser(userId);
      for (final attempt in pending) {
        try {
          await _client.rpc('submit_learning_attempt_idempotent', params: {
            'p_lesson_id': attempt.lessonId,
            'p_answers': attempt.answers,
            'p_request_id': attempt.requestId,
          });
          await PendingLearningAttemptStore.clear(
            userId: userId,
            lessonId: attempt.lessonId,
          );
        } catch (_) {
          // Keep this item and continue; the next reconnect/resume retries it.
        }
      }
    } catch (_) {
      // Network availability is only a hint. Failed requests remain queued.
    } finally {
      _syncing = false;
    }
  }

  Future<void> dispose() async {
    if (!_started) return;
    _started = false;
    WidgetsBinding.instance.removeObserver(this);
    await _connectivity?.cancel();
    await _auth?.cancel();
  }
}
