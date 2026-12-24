import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_service.dart';
import 'photo_storage_service.dart';
import 'supabase_config.dart';

class CloudSyncResult {
  final DateTime updatedAt;
  final int photosSynced;
  final int photosFailed;

  const CloudSyncResult({
    required this.updatedAt,
    this.photosSynced = 0,
    this.photosFailed = 0,
  });
}

class CloudBackupData {
  final Map<String, dynamic> shopData;
  final Map<String, dynamic> lendingData;
  final DateTime updatedAt;

  const CloudBackupData({
    required this.shopData,
    required this.lendingData,
    required this.updatedAt,
  });
}

class SyncService {
  static final SyncService instance = SyncService._();
  SyncService._();

  static const String table = 'user_backups';

  SupabaseClient get _sb => SupabaseConfig.client;

  void _requireAuth() {
    if (!SupabaseConfig.isReady) {
      throw Exception('Supabase ready nahi hai. Net check karein.');
    }
    if (!AuthService.instance.isLoggedIn) {
      throw Exception('Pehle Google se login karein.');
    }
  }

  Future<DateTime?> fetchLastCloudBackupTime() async {
    final uid = AuthService.instance.currentUserId;
    if (!SupabaseConfig.isReady || uid == null) return null;

    final row = await _sb
        .from(table)
        .select('updated_at')
        .eq('user_id', uid)
        .maybeSingle();
    if (row == null || row['updated_at'] == null) return null;
    return DateTime.tryParse(row['updated_at'].toString())?.toLocal();
  }

  Future<CloudSyncResult> uploadBackup({
    required Map<String, dynamic> shopData,
    required Map<String, dynamic> lendingData,
    required Iterable<String> photoNames,
  }) async {
    _requireAuth();
    final uid = AuthService.instance.currentUserId!;
    final nowUtc = DateTime.now().toUtc();

    await _sb.from(table).upsert(
      {
        'user_id': uid,
        'shop_data': shopData,
        'lending_data': lendingData,
        'updated_at': nowUtc.toIso8601String(),
      },
      onConflict: 'user_id',
    );

    final photos = await PhotoStorageService.instance.uploadPhotos(photoNames);
    return CloudSyncResult(
      updatedAt: nowUtc.toLocal(),
      photosSynced: photos.synced,
      photosFailed: photos.failed,
    );
  }

  Future<CloudBackupData?> downloadBackup() async {
    _requireAuth();
    final uid = AuthService.instance.currentUserId!;

    final row = await _sb
        .from(table)
        .select('shop_data, lending_data, updated_at')
        .eq('user_id', uid)
        .maybeSingle();
    if (row == null) return null;

    final rawShop = row['shop_data'];
    final rawLending = row['lending_data'];
    final updated =
        DateTime.tryParse((row['updated_at'] ?? '').toString())?.toLocal() ??
            DateTime.now();

    return CloudBackupData(
      shopData: rawShop is Map
          ? Map<String, dynamic>.from(rawShop)
          : <String, dynamic>{},
      lendingData: rawLending is Map
          ? Map<String, dynamic>.from(rawLending)
          : <String, dynamic>{},
      updatedAt: updated,
    );
  }

  Future<PhotoSyncCounts> downloadMissingPhotos(Iterable<String> names) {
    return PhotoStorageService.instance.downloadMissingPhotos(names);
  }
}