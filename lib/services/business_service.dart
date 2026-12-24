import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_service.dart';
import 'supabase_config.dart';

class ActiveBusiness {
  final String businessId;
  final String shopName;
  final String memberId;
  final String localPartnerId;
  final String role;

  const ActiveBusiness({
    required this.businessId,
    required this.shopName,
    required this.memberId,
    required this.localPartnerId,
    required this.role,
  });

  bool get isOwner => role == 'owner';
}

class BusinessMember {
  final String id;
  final String businessId;
  final String localPartnerId;
  final String? userId;
  final String displayName;
  final String phone;
  final String role;
  final double sharePct;
  final String status;

  const BusinessMember({
    required this.id,
    required this.businessId,
    required this.localPartnerId,
    required this.userId,
    required this.displayName,
    required this.phone,
    required this.role,
    required this.sharePct,
    required this.status,
  });

  factory BusinessMember.fromMap(Map<String, dynamic> m) => BusinessMember(
        id: (m['id'] ?? '').toString(),
        businessId: (m['business_id'] ?? '').toString(),
        localPartnerId: (m['local_partner_id'] ?? '').toString(),
        userId: m['user_id']?.toString(),
        displayName: (m['display_name'] ?? '').toString(),
        phone: (m['phone'] ?? '').toString(),
        role: (m['role'] ?? 'partner').toString(),
        sharePct: (m['share_pct'] as num?)?.toDouble() ?? 0,
        status: (m['status'] ?? 'invited').toString(),
      );

  bool get isOwner => role == 'owner';
  bool get isActive => status == 'active';
  bool get isLinked => userId != null && userId!.isNotEmpty && isActive;
}

class BusinessInvite {
  final String code;
  final String businessId;
  final String memberId;
  final DateTime? expiresAt;

  const BusinessInvite({
    required this.code,
    required this.businessId,
    required this.memberId,
    required this.expiresAt,
  });

  factory BusinessInvite.fromMap(Map<String, dynamic> m) => BusinessInvite(
        code: (m['code'] ?? '').toString(),
        businessId: (m['business_id'] ?? '').toString(),
        memberId: (m['member_id'] ?? '').toString(),
        expiresAt:
            DateTime.tryParse((m['expires_at'] ?? '').toString())?.toLocal(),
      );
}
typedef InviteMap = Map<String, BusinessInvite>;
typedef JsonRow = Map<String, dynamic>;

class LocalPartnerInfo {
  final String id;
  final String name;
  final double pct;

  const LocalPartnerInfo({
    required this.id,
    required this.name,
    required this.pct,
  });
}
class BusinessService {
  static final BusinessService instance = BusinessService._();
  BusinessService._();

  static const _kBizId = 'munim_biz_id';
  static const _kBizName = 'munim_biz_name';
  static const _kMemberId = 'munim_biz_member_id';
  static const _kLocalPid = 'munim_biz_local_pid';
  static const _kRole = 'munim_biz_role';

  SupabaseClient get _sb => SupabaseConfig.client;

  static String friendlyError(Object e) {
    if (e is PostgrestException) return e.message;
    final msg = e.toString();
    return msg.startsWith('Exception: ') ? msg.substring(11) : msg;
  }

  Future<ActiveBusiness?> loadActive() async {
    final p = await SharedPreferences.getInstance();
    final bid = p.getString(_kBizId) ?? '';
    final mid = p.getString(_kMemberId) ?? '';
    if (bid.isEmpty || mid.isEmpty) return null;
    return ActiveBusiness(
      businessId: bid,
      shopName: p.getString(_kBizName) ?? 'Munim Shop',
      memberId: mid,
      localPartnerId: p.getString(_kLocalPid) ?? 'p1',
      role: p.getString(_kRole) ?? 'partner',
    );
  }

  Future<void> saveActive(ActiveBusiness b) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kBizId, b.businessId);
    await p.setString(_kBizName, b.shopName);
    await p.setString(_kMemberId, b.memberId);
    await p.setString(_kLocalPid, b.localPartnerId);
    await p.setString(_kRole, b.role);
  }

  Future<void> clearActive() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kBizId);
    await p.remove(_kBizName);
    await p.remove(_kMemberId);
    await p.remove(_kLocalPid);
    await p.remove(_kRole);
  }

  /// Current logged-in user jis-jis active dukaan se juda hai unhe fetch karein.
  Future<List<ActiveBusiness>> fetchMyBusinesses() async {
    final uid = AuthService.instance.currentUserId;
    if (uid == null) return [];

    final memRows = await _sb
        .from('business_members')
        .select('id, business_id, local_partner_id, role, status')
        .eq('user_id', uid)
        .eq('status', 'active');

    final members = (memRows as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    if (members.isEmpty) return [];

    final bizIds = members
        .map((m) => (m['business_id'] ?? '').toString())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    final bizRows = await _sb
        .from('businesses')
        .select('id, shop_name, is_deleted')
        .inFilter('id', bizIds);

    final shopNames = <String, String>{};
    final deletedIds = <String>{};
    for (final raw in (bizRows as List)) {
      final b = Map<String, dynamic>.from(raw as Map);
      final id = (b['id'] ?? '').toString();
      if (b['is_deleted'] == true) {
        deletedIds.add(id);
      } else {
        shopNames[id] = (b['shop_name'] ?? 'Munim Shop').toString();
      }
    }

    return members
        .where((m) => !deletedIds.contains((m['business_id'] ?? '').toString()))
        .map((m) {
      final bid = (m['business_id'] ?? '').toString();
      return ActiveBusiness(
        businessId: bid,
        shopName: shopNames[bid] ?? 'Munim Shop',
        memberId: (m['id'] ?? '').toString(),
        localPartnerId: (m['local_partner_id'] ?? 'p1').toString(),
        role: (m['role'] ?? 'partner').toString(),
      );
    }).toList();
  }

  /// RPC: create_business(p_shop_name, p_owner_name)
  Future<ActiveBusiness> createBusiness({
    required String shopName,
    required String ownerName,
  }) async {
    final cleanShop = shopName.trim();
    final cleanOwner = ownerName.trim();
    if (cleanShop.isEmpty) {
      throw Exception('Dukaan ka naam daalein.');
    }

    final raw = await _sb.rpc(
      'create_business',
      params: {
        'p_shop_name': cleanShop,
        'p_owner_name': cleanOwner.isEmpty ? 'Owner' : cleanOwner,
      },
    );
    final res = Map<String, dynamic>.from(raw as Map);
    final active = ActiveBusiness(
      businessId: res['business_id'].toString(),
      shopName: cleanShop,
      memberId: res['member_id'].toString(),
      localPartnerId: (res['local_partner_id'] ?? 'p1').toString(),
      role: 'owner',
    );
    await saveActive(active);
    return active;
  }

  Future<List<BusinessMember>> fetchMembers(String businessId) async {
    final rows = await _sb
        .from('business_members')
        .select()
        .eq('business_id', businessId)
        .neq('status', 'removed')
        .order('local_partner_id', ascending: true);

    return (rows as List)
        .map((e) => BusinessMember.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<InviteMap> fetchActiveInvites(
    String businessId,
  ) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final rows = await _sb
        .from('business_invites')
        .select('code, business_id, member_id, expires_at')
        .eq('business_id', businessId)
        .isFilter('used_at', null)
        .gt('expires_at', nowIso);

    final out = <String, BusinessInvite>{};
    for (final raw in (rows as List)) {
      final inv = BusinessInvite.fromMap(Map<String, dynamic>.from(raw as Map));
      out[inv.memberId] = inv;
    }
    return out;
  }

  String nextLocalPartnerId(List<BusinessMember> existing) {
    int maxNum = 0;
    final re = RegExp(r'^p(\d+)$');
    for (final m in existing) {
      final match = re.firstMatch(m.localPartnerId.trim());
      if (match != null) {
        final n = int.tryParse(match.group(1) ?? '') ?? 0;
        if (n > maxNum) maxNum = n;
      }
    }
    return 'p${maxNum + 1}';
  }

  Future<BusinessMember> addPartnerSlot({
    required String businessId,
    required String localPartnerId,
    required String displayName,
    required double sharePct,
    String phone = '',
  }) async {
    // Removed slots par UNIQUE(business_id, local_partner_id) collision rokne ke liye
    final allRows = await _sb
        .from('business_members')
        .select('local_partner_id')
        .eq('business_id', businessId);
    final taken = (allRows as List)
        .map((r) => (r['local_partner_id'] ?? '').toString())
        .toSet();

    String finalPid = localPartnerId.trim();
    if (finalPid.isEmpty || taken.contains(finalPid)) {
      int maxNum = 0;
      final re = RegExp(r'^p(\d+)$');
      for (final id in taken) {
        final match = re.firstMatch(id);
        if (match != null) {
          final n = int.tryParse(match.group(1) ?? '') ?? 0;
          if (n > maxNum) maxNum = n;
        }
      }
      finalPid = 'p${maxNum + 1}';
    }

    final row = await _sb
        .from('business_members')
        .insert({
          'business_id': businessId,
          'local_partner_id': finalPid,
          'user_id': null,
          'display_name': displayName.trim(),
          'phone': phone.trim(),
          'role': 'partner',
          'share_pct': sharePct,
          'status': 'invited',
        })
        .select()
        .single();

    return BusinessMember.fromMap(Map<String, dynamic>.from(row));
  }

  Future<void> updateMember({
    required String memberId,
    required double sharePct,
    String? displayName,
  }) async {
    final patch = <String, dynamic>{'share_pct': sharePct};
    if (displayName != null && displayName.trim().isNotEmpty) {
      patch['display_name'] = displayName.trim();
    }
    await _sb.from('business_members').update(patch).eq('id', memberId);
  }

  Future<void> removeMember(String memberId) async {
    await _sb
        .from('business_members')
        .update({'status': 'removed'})
        .eq('id', memberId);
    await _sb
        .from('business_invites')
        .delete()
        .eq('member_id', memberId)
        .isFilter('used_at', null);
  }

  /// RPC: create_business_invite(p_business_id, p_member_id)
  Future<BusinessInvite> createInvite({
    required String businessId,
    required String memberId,
  }) async {
    final raw = await _sb.rpc(
      'create_business_invite',
      params: {
        'p_business_id': businessId,
        'p_member_id': memberId,
      },
    );
    final res = Map<String, dynamic>.from(raw as Map);
    return BusinessInvite(
      code: res['code'].toString(),
      businessId: businessId,
      memberId: memberId,
      expiresAt:
          DateTime.tryParse((res['expires_at'] ?? '').toString())?.toLocal(),
    );
  }

  /// RPC: join_business_with_code(p_code)
  Future<ActiveBusiness> joinWithCode(String code) async {
    final clean = code.trim().toUpperCase().replaceAll(' ', '');
    if (clean.length != 6) {
      throw Exception('6-character ka invite code daalein.');
    }

    final raw = await _sb.rpc(
      'join_business_with_code',
      params: {'p_code': clean},
    );
    final res = Map<String, dynamic>.from(raw as Map);
    final active = ActiveBusiness(
      businessId: res['business_id'].toString(),
      shopName: (res['shop_name'] ?? 'Munim Shop').toString(),
      memberId: res['member_id'].toString(),
      localPartnerId: (res['local_partner_id'] ?? 'p2').toString(),
      role: (res['role'] ?? 'partner').toString(),
    );
    await saveActive(active);
    return active;
  }

  /// RPC: next_bill_no(p_business_id)
  Future<int> nextBillNo(String businessId) async {
    final raw = await _sb.rpc(
      'next_bill_no',
      params: {'p_business_id': businessId},
    );
    return (raw as num).toInt();
  }
/// Phone ke local partners (store.partners) ko exact IDs ke saath
  /// cloud business_members mein safely align/import karta hai.
  Future<ActiveBusiness> importLocalPartners({
    required ActiveBusiness active,
    required LocalPartnerInfo mySlot,
    required List<LocalPartnerInfo> localPartners,
  }) async {
    if (!active.isOwner) {
      throw Exception('Sirf owner local partners sync kar sakta hai.');
    }
    if (localPartners.isEmpty) {
      throw Exception('Phone par koi local partner nahi mila.');
    }

    final rawRows = await _sb
        .from('business_members')
        .select()
        .eq('business_id', active.businessId);

    final rows = (rawRows as List)
        .map((e) => JsonRow.from(e as Map))
        .toList();

    final byPid = <String, JsonRow>{};
    JsonRow? ownerRow;
    for (final r in rows) {
      final pid = (r['local_partner_id'] ?? '').toString();
      if (pid.isNotEmpty) byPid[pid] = r;
      if ((r['id'] ?? '').toString() == active.memberId) {
        ownerRow = r;
      }
    }

    if (ownerRow == null) {
      throw Exception('Aapka owner record cloud mein nahi mila.');
    }

    final myUid = AuthService.instance.currentUserId;
    final displaced = <JsonRow>[];
    final takenPids = byPid.keys.toSet();

    Future<void> displaceRow(JsonRow r, String oldPid) async {
      final tmpPid =
          'tmp_${DateTime.now().microsecondsSinceEpoch}_${displaced.length}';
      await _sb
          .from('business_members')
          .update({'local_partner_id': tmpPid})
          .eq('id', (r['id'] ?? '').toString());
      r['local_partner_id'] = tmpPid;
      byPid.remove(oldPid);
      byPid[tmpPid] = r;
      takenPids.remove(oldPid);
      takenPids.add(tmpPid);
      displaced.add(r);
    }

    // 1. Agar mySlot.id kisi dusre unlinked slot ke paas hai to use pehle free karein.
    final ownerOldPid = (ownerRow['local_partner_id'] ?? '').toString();
    final blocker = byPid[mySlot.id];
    if (blocker != null && blocker['id'] != ownerRow['id']) {
      final bUid = blocker['user_id']?.toString();
      final bStatus = (blocker['status'] ?? '').toString();
      if (bUid != null &&
          bUid.isNotEmpty &&
          bUid != myUid &&
          bStatus == 'active') {
        throw Exception(
          'ID "${mySlot.id}" pehle se kisi linked partner account se juda hai.',
        );
      }
      await displaceRow(blocker, mySlot.id);
    }

    // 2. Owner row ko mySlot ke exact local ID, naam aur share par update karein.
    final myName = mySlot.name.trim().isEmpty
        ? AuthService.instance.currentName
        : mySlot.name.trim();
    await _sb
        .from('business_members')
        .update({
          'local_partner_id': mySlot.id,
          'display_name': myName,
          'share_pct': mySlot.pct,
        })
        .eq('id', (ownerRow['id'] ?? '').toString());
    byPid.remove(ownerOldPid);
    ownerRow['local_partner_id'] = mySlot.id;
    ownerRow['display_name'] = myName;
    ownerRow['share_pct'] = mySlot.pct;
    byPid[mySlot.id] = ownerRow;
    takenPids.remove(ownerOldPid);
    takenPids.add(mySlot.id);

    // 3. Baaki local partners ko exact local ID ke saath sync/insert karein.
    for (final lp in localPartners) {
      if (lp.id.trim().isEmpty || lp.id == mySlot.id) continue;
      final existing = byPid[lp.id];
      if (existing != null) {
        final patch = <String, dynamic>{
          'display_name': lp.name.trim(),
          'share_pct': lp.pct,
        };
        final eUid = existing['user_id']?.toString();
        final eStatus = (existing['status'] ?? '').toString();
        if (eStatus == 'removed' && (eUid == null || eUid.isEmpty)) {
          patch['status'] = 'invited';
        }
        await _sb
            .from('business_members')
            .update(patch)
            .eq('id', (existing['id'] ?? '').toString());
        existing.addAll(patch);
      } else {
        // Agar koi unlinked slot displace hua tha aur naam match kare to usi row ko reuse karein.
        JsonRow? reuse;
        final lpNorm = lp.name.trim().toLowerCase();
        for (final d in displaced) {
          final dName =
              (d['display_name'] ?? '').toString().trim().toLowerCase();
          if (dName == lpNorm) {
            reuse = d;
            break;
          }
        }
        if (reuse != null) {
          final oldTmp = (reuse['local_partner_id'] ?? '').toString();
          final patch = <String, dynamic>{
            'local_partner_id': lp.id,
            'display_name': lp.name.trim(),
            'share_pct': lp.pct,
          };
          final rUid = reuse['user_id']?.toString();
          final rStatus = (reuse['status'] ?? '').toString();
          if (rStatus == 'removed' && (rUid == null || rUid.isEmpty)) {
            patch['status'] = 'invited';
          }
          await _sb
              .from('business_members')
              .update(patch)
              .eq('id', (reuse['id'] ?? '').toString());
          displaced.remove(reuse);
          byPid.remove(oldTmp);
          takenPids.remove(oldTmp);
          reuse.addAll(patch);
          byPid[lp.id] = reuse;
          takenPids.add(lp.id);
        } else {
          final inserted = await _sb
              .from('business_members')
              .insert({
                'business_id': active.businessId,
                'local_partner_id': lp.id,
                'user_id': null,
                'display_name': lp.name.trim(),
                'phone': '',
                'role': 'partner',
                'share_pct': lp.pct,
                'status': 'invited',
              })
              .select()
              .single();
          final insRow = JsonRow.from(inserted);
          byPid[lp.id] = insRow;
          takenPids.add(lp.id);
        }
      }
    }

    // 4. Koi leftover displaced slot ho to tmp_ hata kar free pN ID par rakh dein.
    for (final d in displaced) {
      final oldTmp = (d['local_partner_id'] ?? '').toString();
      int maxNum = 0;
      final re = RegExp(r'^p(\d+)$');
      for (final id in takenPids) {
        final m = re.firstMatch(id);
        if (m != null) {
          final n = int.tryParse(m.group(1) ?? '') ?? 0;
          if (n > maxNum) maxNum = n;
        }
      }
      final cleanPid = 'p${maxNum + 1}';
      await _sb
          .from('business_members')
          .update({'local_partner_id': cleanPid})
          .eq('id', (d['id'] ?? '').toString());
      takenPids.remove(oldTmp);
      takenPids.add(cleanPid);
    }

    final updatedActive = ActiveBusiness(
      businessId: active.businessId,
      shopName: active.shopName,
      memberId: active.memberId,
      localPartnerId: mySlot.id,
      role: active.role,
    );
    await saveActive(updatedActive);
    return updatedActive;
  }
}