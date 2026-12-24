import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_service.dart';

typedef JsonMap = Map<String, dynamic>;

/// Shared dukaan (multi-partner) ke 11 tables ka bidirectional live sync
/// aur `shops/{business_id}/...` bill photo storage helper.
class BusinessSyncService {
  BusinessSyncService._();
  static final BusinessSyncService instance = BusinessSyncService._();

  SupabaseClient get _sb => Supabase.instance.client;
  static const String _bucket = 'munim-photos';

  RealtimeChannel? _channel;
  String? _subscribedBusinessId;

  static const List<String> syncedTables = [
    'entries',
    'parties',
    'khata_txns',
    'menu_dishes',
    'stock_items',
    'staff',
    'staff_attendance',
    'recurring_expenses',
    'day_closes',
    'settles',
    'audit_logs',
  ];

  // ---------------------------------------------------------------------------
  // Realtime listener (dono phones par instant update ke liye)
  // ---------------------------------------------------------------------------
  void subscribe({
    required String businessId,
    required void Function(String table) onRemoteChange,
  }) {
    if (_subscribedBusinessId == businessId && _channel != null) return;
    unsubscribe();

    _subscribedBusinessId = businessId;
    var ch = _sb.channel('munim_sync_$businessId');

    for (final table in syncedTables) {
      ch = ch.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'business_id',
          value: businessId,
        ),
        callback: (_) => onRemoteChange(table),
      );
    }

    _channel = ch.subscribe();
  }

  Future<void> unsubscribe() async {
    final ch = _channel;
    _channel = null;
    _subscribedBusinessId = null;
    if (ch != null) {
      try {
        await _sb.removeChannel(ch);
      } catch (e) {
        debugPrint('Realtime unsubscribe error: $e');
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Photo Storage: shops/{business_id}/bills/...
  // ---------------------------------------------------------------------------
  bool isCloudPhotoPath(String path) => path.startsWith('shops/');

  Future<String?> uploadShopPhoto({
    required String businessId,
    required String entryId,
    required File file,
  }) async {
    try {
      if (!await file.exists()) return null;
      final ext = file.path.split('.').last.toLowerCase();
      final safeExt = (ext == 'png' || ext == 'webp') ? ext : 'jpg';
      final cloudPath = 'shops/$businessId/bills/$entryId.$safeExt';

      await _sb.storage.from(_bucket).upload(
            cloudPath,
            file,
            fileOptions: const FileOptions(upsert: true),
          );
      return cloudPath;
    } catch (e) {
      debugPrint('uploadShopPhoto error: $e');
      return null;
    }
  }

  Future<String?> getSignedPhotoUrl(String cloudPath) async {
    if (!isCloudPhotoPath(cloudPath)) return null;
    try {
      return await _sb.storage
          .from(_bucket)
          .createSignedUrl(cloudPath, 60 * 60);
    } catch (e) {
      debugPrint('getSignedPhotoUrl error: $e');
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Helper converters
  // ---------------------------------------------------------------------------
  String _nowIso() => DateTime.now().toUtc().toIso8601String();

  String _toUtcIso(dynamic v) {
    if (v == null) return _nowIso();
    if (v is DateTime) return v.toUtc().toIso8601String();
    final parsed = DateTime.tryParse(v.toString());
    return (parsed ?? DateTime.now()).toUtc().toIso8601String();
  }

  double _num(dynamic v) =>
      (v is num) ? v.toDouble() : (double.tryParse('$v') ?? 0);

  int _int(dynamic v) =>
      (v is num) ? v.toInt() : (int.tryParse('$v') ?? 0);

  String _auditId(JsonMap j) {
    final existing = (j['id'] ?? '').toString().trim();
    if (existing.isNotEmpty) return existing;
    final t = (j['time'] ?? '').toString();
    final u = (j['user'] ?? '').toString();
    return '${t}_${u.hashCode}';
  }

  List<JsonMap> _mapRows(
    dynamic rawList,
    JsonMap Function(JsonMap row) mapper,
  ) {
    if (rawList is! List) return <JsonMap>[];
    return rawList
        .map((e) => mapper(JsonMap.from(e as Map)))
        .toList();
  }

  // ---------------------------------------------------------------------------
  // PUSH: App model toJson() -> Supabase row
  // ---------------------------------------------------------------------------
  Future<void> upsertEntry(
    String businessId,
    JsonMap j, {
    bool isDeleted = false,
  }) async {
    await _sb.from('entries').upsert({
      'business_id': businessId,
      'id': j['id'],
      'type': j['type'],
      'amount': _num(j['amount']),
      'category': j['category'] ?? '',
      'note': j['note'] ?? '',
      'payment_mode': j['paymentMode'] ?? 'cash',
      'paid_by': j['paidBy'] ?? '',
      'created_by': j['createdBy'] ?? '',
      'created_by_user_id': AuthService.instance.currentUserId,
      'entry_date': _toUtcIso(j['date']),
      'item': j['item'] ?? '',
      'qty': _num(j['qty']),
      'ref': j['ref'] ?? '',
      'photo_path': j['photo'] ?? '',
      'updated_at': _nowIso(),
      'is_deleted': isDeleted,
    }, onConflict: 'business_id,id');
  }

  Future<void> upsertParty(
    String businessId,
    JsonMap j, {
    bool isDeleted = false,
  }) async {
    await _sb.from('parties').upsert({
      'business_id': businessId,
      'id': j['id'],
      'name': j['name'] ?? '',
      'is_customer': j['isCustomer'] == true,
      'phone': j['phone'] ?? '',
      'note': j['note'] ?? '',
      'updated_at': _nowIso(),
      'is_deleted': isDeleted,
    }, onConflict: 'business_id,id');
  }

  Future<void> upsertKhataTxn(
    String businessId,
    JsonMap j, {
    bool isDeleted = false,
  }) async {
    await _sb.from('khata_txns').upsert({
      'business_id': businessId,
      'id': j['id'],
      'party_id': j['partyId'] ?? '',
      'amount': _num(j['amount']),
      'given': j['given'] == true,
      'note': j['note'] ?? '',
      'txn_date': _toUtcIso(j['date']),
      'updated_at': _nowIso(),
      'is_deleted': isDeleted,
    }, onConflict: 'business_id,id');
  }

  Future<void> upsertMenuDish(
    String businessId,
    JsonMap j, {
    bool isDeleted = false,
  }) async {
    await _sb.from('menu_dishes').upsert({
      'business_id': businessId,
      'id': j['id'],
      'name': j['name'] ?? '',
      'price': _num(j['price']),
      'updated_at': _nowIso(),
      'is_deleted': isDeleted,
    }, onConflict: 'business_id,id');
  }

  Future<void> upsertStockItem(
    String businessId,
    JsonMap j, {
    bool isDeleted = false,
  }) async {
    await _sb.from('stock_items').upsert({
      'business_id': businessId,
      'id': j['id'],
      'name': j['name'] ?? '',
      'unit': j['unit'] ?? '',
      'qty': _num(j['qty']),
      'min_qty': _num(j['minQty']),
      'updated_at': _nowIso(),
      'is_deleted': isDeleted,
    }, onConflict: 'business_id,id');
  }

  Future<void> upsertStaff(
    String businessId,
    JsonMap j, {
    bool isDeleted = false,
  }) async {
    await _sb.from('staff').upsert({
      'business_id': businessId,
      'id': j['id'],
      'name': j['name'] ?? '',
      'salary': _num(j['salary']),
      'paid': j['paid'] ?? JsonMap(),
      'updated_at': _nowIso(),
      'is_deleted': isDeleted,
    }, onConflict: 'business_id,id');
  }

  Future<void> upsertAttendance(
    String businessId, {
    required String staffId,
    required String attDate,
    required int status,
    bool isDeleted = false,
  }) async {
    await _sb.from('staff_attendance').upsert({
      'business_id': businessId,
      'staff_id': staffId,
      'att_date': attDate,
      'status': status,
      'updated_at': _nowIso(),
      'is_deleted': isDeleted,
    }, onConflict: 'business_id,staff_id,att_date');
  }

  Future<void> upsertRecurring(
    String businessId,
    JsonMap j, {
    bool isDeleted = false,
  }) async {
    await _sb.from('recurring_expenses').upsert({
      'business_id': businessId,
      'id': j['id'],
      'category': j['category'] ?? '',
      'amount': _num(j['amount']),
      'day_of_month': _int(j['day']),
      'paid_by': j['paidBy'] ?? '',
      'mode': j['mode'] ?? 'cash',
      'note': j['note'] ?? '',
      'last_idx': _int(j['lastIdx']),
      'updated_at': _nowIso(),
      'is_deleted': isDeleted,
    }, onConflict: 'business_id,id');
  }

  Future<void> upsertDayClose(
    String businessId,
    JsonMap j, {
    bool isDeleted = false,
  }) async {
    await _sb.from('day_closes').upsert({
      'business_id': businessId,
      'id': j['id'],
      'close_date': _toUtcIso(j['date']),
      'app_cash': _num(j['appCash']),
      'actual_cash': _num(j['actualCash']),
      'note': j['note'] ?? '',
      'by_name': j['by'] ?? '',
      'updated_at': _nowIso(),
      'is_deleted': isDeleted,
    }, onConflict: 'business_id,id');
  }

  Future<void> upsertSettle(
    String businessId,
    JsonMap j, {
    bool isDeleted = false,
  }) async {
    await _sb.from('settles').upsert({
      'business_id': businessId,
      'id': j['id'],
      'settle_time': _toUtcIso(j['time']),
      'for_date': _toUtcIso(j['forDate']),
      'period': j['period'] ?? '',
      'by_name': j['by'] ?? '',
      'mode': j['mode'] ?? 'cash',
      'income': _num(j['income']),
      'expense': _num(j['expense']),
      'galla_before': _num(j['gallaBefore']),
      'galla_after': _num(j['gallaAfter']),
      'cash_after': _num(j['cashAfter']),
      'upi_after': _num(j['upiAfter']),
      'lines': j['lines'] ?? <dynamic>[],
      'updated_at': _nowIso(),
      'is_deleted': isDeleted,
    }, onConflict: 'business_id,id');
  }

  Future<void> upsertAuditLog(String businessId, JsonMap j) async {
    await _sb.from('audit_logs').upsert({
      'business_id': businessId,
      'id': _auditId(j),
      'log_time': _toUtcIso(j['time']),
      'user_name': j['user'] ?? '',
      'user_id': AuthService.instance.currentUserId,
      'text': j['text'] ?? '',
      'updated_at': _nowIso(),
    }, onConflict: 'business_id,id');
  }

  // ---------------------------------------------------------------------------
  // PULL: Supabase rows -> App model fromJson() format
  // ---------------------------------------------------------------------------
  Future<Map<String, List<JsonMap>>> pullAll(String businessId) async {
    final results = await Future.wait([
      _sb.from('entries').select().eq('business_id', businessId).eq('is_deleted', false),
      _sb.from('parties').select().eq('business_id', businessId).eq('is_deleted', false),
      _sb.from('khata_txns').select().eq('business_id', businessId).eq('is_deleted', false),
      _sb.from('menu_dishes').select().eq('business_id', businessId).eq('is_deleted', false),
      _sb.from('stock_items').select().eq('business_id', businessId).eq('is_deleted', false),
      _sb.from('staff').select().eq('business_id', businessId).eq('is_deleted', false),
      _sb.from('staff_attendance').select().eq('business_id', businessId).eq('is_deleted', false),
      _sb.from('recurring_expenses').select().eq('business_id', businessId).eq('is_deleted', false),
      _sb.from('day_closes').select().eq('business_id', businessId).eq('is_deleted', false),
      _sb.from('settles').select().eq('business_id', businessId).eq('is_deleted', false),
      _sb.from('audit_logs').select().eq('business_id', businessId).order('log_time', ascending: false).limit(200),
    ]);

    return {
      'entries': _mapRows(results[0], (r) => {
            'id': r['id'],
            'type': r['type'],
            'amount': _num(r['amount']),
            'category': r['category'] ?? '',
            'note': r['note'] ?? '',
            'paymentMode': r['payment_mode'] ?? 'cash',
            'paidBy': r['paid_by'] ?? '',
            'createdBy': r['created_by'] ?? '',
            'date': r['entry_date'],
            'item': r['item'] ?? '',
            'qty': _num(r['qty']),
            'ref': r['ref'] ?? '',
            'photo': r['photo_path'] ?? '',
          }),
      'parties': _mapRows(results[1], (r) => {
            'id': r['id'],
            'name': r['name'] ?? '',
            'isCustomer': r['is_customer'] == true,
            'phone': r['phone'] ?? '',
            'note': r['note'] ?? '',
          }),
      'khata_txns': _mapRows(results[2], (r) => {
            'id': r['id'],
            'partyId': r['party_id'] ?? '',
            'amount': _num(r['amount']),
            'given': r['given'] == true,
            'note': r['note'] ?? '',
            'date': r['txn_date'],
          }),
      'menu_dishes': _mapRows(results[3], (r) => {
            'id': r['id'],
            'name': r['name'] ?? '',
            'price': _num(r['price']),
          }),
      'stock_items': _mapRows(results[4], (r) => {
            'id': r['id'],
            'name': r['name'] ?? '',
            'unit': r['unit'] ?? '',
            'qty': _num(r['qty']),
            'minQty': _num(r['min_qty']),
          }),
      'staff': _mapRows(results[5], (r) => {
            'id': r['id'],
            'name': r['name'] ?? '',
            'salary': _num(r['salary']),
            'paid': r['paid'] ?? JsonMap(),
          }),
      'staff_attendance': _mapRows(results[6], (r) => {
            'staffId': r['staff_id'] ?? '',
            'date': r['att_date'] ?? '',
            'status': _int(r['status']),
          }),
      'recurring_expenses': _mapRows(results[7], (r) => {
            'id': r['id'],
            'category': r['category'] ?? '',
            'amount': _num(r['amount']),
            'day': _int(r['day_of_month']),
            'paidBy': r['paid_by'] ?? '',
            'mode': r['mode'] ?? 'cash',
            'note': r['note'] ?? '',
            'lastIdx': _int(r['last_idx']),
          }),
      'day_closes': _mapRows(results[8], (r) => {
            'id': r['id'],
            'date': r['close_date'],
            'appCash': _num(r['app_cash']),
            'actualCash': _num(r['actual_cash']),
            'note': r['note'] ?? '',
            'by': r['by_name'] ?? '',
          }),
      'settles': _mapRows(results[9], (r) => {
            'id': r['id'],
            'time': r['settle_time'],
            'forDate': r['for_date'],
            'period': r['period'] ?? '',
            'by': r['by_name'] ?? '',
            'mode': r['mode'] ?? 'cash',
            'income': _num(r['income']),
            'expense': _num(r['expense']),
            'gallaBefore': _num(r['galla_before']),
            'gallaAfter': _num(r['galla_after']),
            'cashAfter': _num(r['cash_after']),
            'upiAfter': _num(r['upi_after']),
            'lines': r['lines'] ?? <dynamic>[],
          }),
      'audit_logs': _mapRows(results[10], (r) => {
            'time': r['log_time'],
            'user': r['user_name'] ?? '',
            'text': r['text'] ?? '',
          }),
    };
  }
}
