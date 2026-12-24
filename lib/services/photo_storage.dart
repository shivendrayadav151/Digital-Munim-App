// Bill aur Girvi photos ka Supabase Storage upload / download
class PhotoStorageService {
  static const String bucketName = 'munim-photos';

  // Step 3 mein implement karenge:
  // - uploadShopBillPhoto(String businessId, String localPath)
  // - uploadGirviPhoto(String userId, String localPath)
  // - downloadToLocalCache(String remotePath)

  Future<String?> uploadPlaceholder(String localPath) async => null;
}