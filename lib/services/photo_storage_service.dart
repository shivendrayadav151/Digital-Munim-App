import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_service.dart';
import 'supabase_config.dart';

class PhotoSyncCounts {
  final int synced;
  final int failed;
  const PhotoSyncCounts({this.synced = 0, this.failed = 0});
}

class PhotoStorageService {
  static final PhotoStorageService instance = PhotoStorageService._();
  PhotoStorageService._();

  static const String bucket = 'munim-photos';

  SupabaseClient get _sb => SupabaseConfig.client;

  Future<Directory> _localDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/lending_photos');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Local bill / girvi photos ko user ke private folder mein upload karta hai.
  Future<PhotoSyncCounts> uploadPhotos(Iterable<String> names) async {
    final uid = AuthService.instance.currentUserId;
    if (!SupabaseConfig.isReady || uid == null) {
      return const PhotoSyncCounts();
    }

    final unique = names.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
    if (unique.isEmpty) return const PhotoSyncCounts();

    final remoteExisting = <String>{};
    try {
      final objects = await _sb.storage.from(bucket).list(
            path: uid,
            searchOptions: const SearchOptions(limit: 1000),
          );
      for (final obj in objects) {
        remoteExisting.add(obj.name);
      }
    } catch (_) {
      // Listing fail ho to upsert: true se direct upload try karenge
    }

    final dir = await _localDir();
    var uploaded = 0;
    var failed = 0;

    for (final name in unique) {
      if (remoteExisting.contains(name)) continue;
      final file = File('${dir.path}/$name');
      if (!await file.exists()) continue;

      final mime = name.toLowerCase().endsWith('.png')
          ? 'image/png'
          : 'image/jpeg';
      try {
        await _sb.storage.from(bucket).upload(
              '$uid/$name',
              file,
              fileOptions: FileOptions(contentType: mime, upsert: true),
            );
        uploaded++;
      } catch (_) {
        failed++;
      }
    }
    return PhotoSyncCounts(synced: uploaded, failed: failed);
  }

  /// Jo photos phone mein nahi hain, unhe private bucket se download karta hai.
  Future<PhotoSyncCounts> downloadMissingPhotos(Iterable<String> names) async {
    final uid = AuthService.instance.currentUserId;
    if (!SupabaseConfig.isReady || uid == null) {
      return const PhotoSyncCounts();
    }

    final unique = names.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
    if (unique.isEmpty) return const PhotoSyncCounts();

    final dir = await _localDir();
    var downloaded = 0;
    var failed = 0;

    for (final name in unique) {
      final file = File('${dir.path}/$name');
      if (await file.exists()) continue;

      try {
        final bytes = await _sb.storage.from(bucket).download('$uid/$name');
        await file.writeAsBytes(bytes);
        downloaded++;
      } catch (_) {
        failed++;
      }
    }
    return PhotoSyncCounts(synced: downloaded, failed: failed);
  }
}