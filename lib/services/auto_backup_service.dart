import 'dart:async';
import 'package:flutter/foundation.dart';
import 'auth_service.dart';
import 'sync_service.dart';

class AutoBackupPayload {
  final Map<String, dynamic> shopData;
  final Map<String, dynamic> lendingData;
  final List<String> photoNames;

  const AutoBackupPayload({
    required this.shopData,
    required this.lendingData,
    required this.photoNames,
  });
}

class AutoBackupService {
  static final AutoBackupService instance = AutoBackupService._();
  AutoBackupService._();

  static const Duration debounceDelay = Duration(seconds: 15);

  AutoBackupPayload Function()? _payloadBuilder;
  Timer? _timer;
  bool _dirty = false;
  bool _syncing = false;
  bool _baselineLoaded = false;
  int _changeRev = 0;
  DateTime? _lastKnownCloudAt;

  /// Values: 'idle' | 'pending' | 'syncing' | 'synced' | 'conflict' | 'error'
  final ValueNotifier<String> status = ValueNotifier<String>('idle');
  final ValueNotifier<bool> conflictDetected = ValueNotifier<bool>(false);

  void attach(AutoBackupPayload Function() payloadBuilder) {
    _payloadBuilder = payloadBuilder;
    if (AuthService.instance.isLoggedIn) {
      unawaited(refreshBaseline());
    }
  }

  Future<void> refreshBaseline() async {
    if (!AuthService.instance.isLoggedIn) return;
    try {
      _lastKnownCloudAt = await SyncService.instance.fetchLastCloudBackupTime();
      _baselineLoaded = true;
      conflictDetected.value = false;
      if (!_dirty) status.value = 'idle';
    } catch (e) {
      debugPrint('AutoBackup baseline skip (offline?): $e');
    }
  }

  void markSyncedAt(DateTime cloudTime) {
    _timer?.cancel();
    _lastKnownCloudAt = cloudTime;
    _baselineLoaded = true;
    _dirty = false;
    conflictDetected.value = false;
    status.value = 'synced';
  }

  void reset() {
    _timer?.cancel();
    _dirty = false;
    _baselineLoaded = false;
    _lastKnownCloudAt = null;
    conflictDetected.value = false;
    status.value = 'idle';
  }

  void markDirty() {
    if (_payloadBuilder == null || !AuthService.instance.isLoggedIn) return;
    _dirty = true;
    _changeRev++;
    if (status.value != 'syncing') {
      status.value = 'pending';
    }
    _scheduleUpload();
  }

  void _scheduleUpload() {
    _timer?.cancel();
    _timer = Timer(debounceDelay, () {
      unawaited(flushIfDirty());
    });
  }

  Future<void> flushIfDirty() async {
    _timer?.cancel();
    if (!_dirty || _syncing) return;
    if (_payloadBuilder == null || !AuthService.instance.isLoggedIn) return;

    final payload = _payloadBuilder!();
    if (payload.shopData.isEmpty && payload.lendingData.isEmpty) return;

    _syncing = true;
    status.value = 'syncing';
    final revAtStart = _changeRev;

    try {
      if (!_baselineLoaded) {
        final remote = await SyncService.instance.fetchLastCloudBackupTime();
        _baselineLoaded = true;
        _lastKnownCloudAt = remote;
        if (remote != null) {
          conflictDetected.value = true;
          status.value = 'conflict';
          debugPrint(
            'AutoBackup paused: cloud backup pehle se maujood hai, ek baar manual sync/restore karein.',
          );
          return;
        }
      } else if (_lastKnownCloudAt != null) {
        final remote = await SyncService.instance.fetchLastCloudBackupTime();
        if (remote != null &&
            remote.toUtc().isAfter(
                  _lastKnownCloudAt!.toUtc().add(const Duration(seconds: 5)),
                )) {
          conflictDetected.value = true;
          status.value = 'conflict';
          debugPrint(
            'AutoBackup paused: cloud par naya backup mila (doosre phone se update?).',
          );
          return;
        }
      }

      final res = await SyncService.instance.uploadBackup(
        shopData: payload.shopData,
        lendingData: payload.lendingData,
        photoNames: payload.photoNames,
      );

      _lastKnownCloudAt = res.updatedAt;
      _baselineLoaded = true;
      conflictDetected.value = false;
      status.value = 'synced';
      debugPrint(
        'AutoBackup OK @ ${res.updatedAt} (+${res.photosSynced} photos, ${res.photosFailed} fail)',
      );

      if (_changeRev == revAtStart) {
        _dirty = false;
      } else {
        _scheduleUpload();
      }
    } catch (e) {
      status.value = 'error';
      debugPrint('AutoBackup fail (retry hoga): $e');
    } finally {
      _syncing = false;
    }
  }
}
