import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/auth_service.dart';
import '../services/business_service.dart';

class JoinBusinessPage extends StatefulWidget {
  final String initialShopName;
  final String initialOwnerName;
  final List<LocalPartnerInfo> localPartners;
  final ValueChanged<ActiveBusiness?>? onBusinessChanged;

  const JoinBusinessPage({
    super.key,
    this.initialShopName = '',
    this.initialOwnerName = '',
    this.localPartners = const [],
    this.onBusinessChanged,
  });

  @override
  State<JoinBusinessPage> createState() => _JoinBusinessPageState();
}

class _JoinBusinessPageState extends State<JoinBusinessPage> {
  static const Color _accent = Color(0xFF7B4B2A);

  final _codeCtrl = TextEditingController();
  late final TextEditingController _shopCtrl;
  late final TextEditingController _ownerCtrl;

  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _selectedMyPid;

  List<ActiveBusiness> _myBusinesses = [];
  ActiveBusiness? _active;
  List<BusinessMember> _members = [];
  Map<String, BusinessInvite> _invites = {};

  @override
  void initState() {
    super.initState();
    _shopCtrl = TextEditingController(text: widget.initialShopName);
    _ownerCtrl = TextEditingController(
      text: widget.initialOwnerName.isNotEmpty
          ? widget.initialOwnerName
          : AuthService.instance.currentName,
    );
    _pickDefaultMyPid();
    _loadAll();
  }

  void _pickDefaultMyPid() {
    if (widget.localPartners.isEmpty) {
      _selectedMyPid = null;
      return;
    }
    final firstWord = AuthService.instance.currentName
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .first;
    if (firstWord.isNotEmpty) {
      for (final p in widget.localPartners) {
        if (p.name.trim().toLowerCase().contains(firstWord)) {
          _selectedMyPid = p.id;
          return;
        }
      }
    }
    if (_active != null) {
      for (final p in widget.localPartners) {
        if (p.id == _active!.localPartnerId) {
          _selectedMyPid = p.id;
          return;
        }
      }
    }
    _selectedMyPid ??= widget.localPartners.first.id;
  }

  LocalPartnerInfo? get _currentMySlot {
    if (_selectedMyPid == null) return null;
    for (final p in widget.localPartners) {
      if (p.id == _selectedMyPid) return p;
    }
    return null;
  }

  bool _isShortPartnerId(String pid) =>
      RegExp(r'^[a-zA-Z]{1,3}\d{1,3}$').hasMatch(pid.trim());

  String _avatarText(BusinessMember m) {
    final pid = m.localPartnerId.trim();
    if (_isShortPartnerId(pid)) return pid.toUpperCase();
    final name = m.displayName.trim();
    if (name.isNotEmpty) return name[0].toUpperCase();
    return 'P';
  }

  String _activeSlotLabel(ActiveBusiness b) {
    for (final m in _members) {
      if (m.id == b.memberId && m.displayName.trim().isNotEmpty) {
        return m.displayName.trim();
      }
    }
    return _isShortPartnerId(b.localPartnerId) ? b.localPartnerId : 'Linked';
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _shopCtrl.dispose();
    _ownerCtrl.dispose();
    super.dispose();
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red.shade700 : null,
      ),
    );
  }

  Future<void> _loadAll() async {
    if (!AuthService.instance.isLoggedIn) {
      setState(() {
        _loading = false;
        _error = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final saved = await BusinessService.instance.loadActive();
      final list = await BusinessService.instance.fetchMyBusinesses();

      ActiveBusiness? selected;
      if (saved != null) {
        for (final b in list) {
          if (b.businessId == saved.businessId) {
            selected = b;
            break;
          }
        }
      }
      selected ??= list.isNotEmpty ? list.first : null;
      if (selected != null) {
        await BusinessService.instance.saveActive(selected);
      }

      List<BusinessMember> members = [];
      Map<String, BusinessInvite> invites = {};
      if (selected != null) {
        members =
            await BusinessService.instance.fetchMembers(selected.businessId);
        if (selected.isOwner) {
          invites = await BusinessService.instance.fetchActiveInvites(
            selected.businessId,
          );
        }
      }

      if (!mounted) return;
      setState(() {
        _myBusinesses = list;
        _active = selected;
        _members = members;
        _invites = invites;
        _loading = false;
        if (_selectedMyPid == null ||
            !widget.localPartners.any((p) => p.id == _selectedMyPid)) {
          _pickDefaultMyPid();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = BusinessService.friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _selectBusiness(ActiveBusiness b) async {
    await BusinessService.instance.saveActive(b);
    widget.onBusinessChanged?.call(b);
    await _loadAll();
  }

  Future<void> _createBusiness() async {
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      var active = await BusinessService.instance.createBusiness(
        shopName: _shopCtrl.text,
        ownerName: _ownerCtrl.text,
      );
      final mySlot = _currentMySlot;
      if (mySlot != null && widget.localPartners.isNotEmpty) {
        try {
          active = await BusinessService.instance.importLocalPartners(
            active: active,
            mySlot: mySlot,
            localPartners: widget.localPartners,
          );
          _snack(
            'Shared dukaan "${active.shopName}" bani aur ${widget.localPartners.length} partners import ho gaye!',
          );
        } catch (e) {
          _snack(
            'Dukaan ban gayi, par partners import fail: ${BusinessService.friendlyError(e)}',
            isError: true,
          );
        }
      } else {
        _snack('Shared dukaan "${active.shopName}" ban gayi!');
      }
      widget.onBusinessChanged?.call(active);
      await _loadAll();
    } catch (e) {
      _snack(BusinessService.friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importLocalPartners() async {
    final active = _active;
    final mySlot = _currentMySlot;
    if (active == null || mySlot == null) return;
    setState(() => _busy = true);
    try {
      final updated = await BusinessService.instance.importLocalPartners(
        active: active,
        mySlot: mySlot,
        localPartners: widget.localPartners,
      );
      widget.onBusinessChanged?.call(updated);
      _snack('Local partners exact IDs ke saath sync ho gaye!');
      await _loadAll();
    } catch (e) {
      _snack(BusinessService.friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _joinWithCode() async {
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final active = await BusinessService.instance.joinWithCode(_codeCtrl.text);
      _codeCtrl.clear();
      widget.onBusinessChanged?.call(active);
      _snack('Aap "${active.shopName}" se jud gaye!');
      await _loadAll();
    } catch (e) {
      _snack(BusinessService.friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _generateInvite(BusinessMember member) async {
    final active = _active;
    if (active == null) return;
    setState(() => _busy = true);
    try {
      final inv = await BusinessService.instance.createInvite(
        businessId: active.businessId,
        memberId: member.id,
      );
      if (!mounted) return;
      setState(() => _invites[member.id] = inv);
      _snack('Invite code bana: ${inv.code}');
    } catch (e) {
      _snack(BusinessService.friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openAddPartnerDialog() async {
    final active = _active;
    if (active == null) return;
    final usedPct = _members.fold<double>(0, (s, m) => s + m.sharePct);
    final suggested = (100 - usedPct).clamp(0, 100).toDouble();

    final res = await showDialog<({String name, double share})>(
      context: context,
      builder: (_) => _PartnerInputDialog(
        title: 'Naya Partner Slot Jodein',
        initialName: '',
        initialShare: suggested > 0 ? suggested : 50,
        confirmLabel: 'Add Karein',
      ),
    );
    if (res == null) return;

    setState(() => _busy = true);
    try {
      final pid = BusinessService.instance.nextLocalPartnerId(_members);
      await BusinessService.instance.addPartnerSlot(
        businessId: active.businessId,
        localPartnerId: pid,
        displayName: res.name,
        sharePct: res.share,
      );
      _snack('Partner slot "${res.name}" add ho gaya.');
      await _loadAll();
    } catch (e) {
      _snack(BusinessService.friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openEditMemberDialog(BusinessMember member) async {
    final res = await showDialog<({String name, double share})>(
      context: context,
      builder: (_) => _PartnerInputDialog(
        title: 'Partner Edit',
        initialName: member.displayName,
        initialShare: member.sharePct,
        confirmLabel: 'Save',
      ),
    );
    if (res == null) return;

    setState(() => _busy = true);
    try {
      await BusinessService.instance.updateMember(
        memberId: member.id,
        displayName: res.name,
        sharePct: res.share,
      );
      _snack('Partner details update ho gaye.');
      await _loadAll();
    } catch (e) {
      _snack(BusinessService.friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmRemove(BusinessMember member) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Partner hatayein?'),
        content: Text(
          '"${member.displayName}" ko is dukaan se hataya jayega.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Rukko'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hatayein'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _busy = true);
    try {
      await BusinessService.instance.removeMember(member.id);
      _snack('Partner remove ho gaya.');
      await _loadAll();
    } catch (e) {
      _snack(BusinessService.friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyInviteMessage(
    BusinessMember member,
    BusinessInvite inv,
  ) async {
    final shop = _active?.shopName ?? 'Munim Shop';
    final msg =
        'Munim App mein "$shop" ka shared hisab join karne ke liye ye 6-character code daalein: ${inv.code}\n(48 ghante valid)';
    await Clipboard.setData(ClipboardData(text: msg));
    _snack('Invite message copy ho gaya — WhatsApp par bhej dein!');
  }

  String _fmtShare(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  String _fmtExpiry(DateTime? dt) {
    if (dt == null) return '48 ghante valid';
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    return 'Valid till $dd/$mm $hh:$mi';
  }

  Widget _buildLocalPartnerPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Phone ke partners mein aap (Owner) kaun hain?',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: widget.localPartners.map((p) {
            final selected = _selectedMyPid == p.id;
            return ChoiceChip(
              label: Text(
                '${p.name} (${_fmtShare(p.pct)}%)',
                overflow: TextOverflow.ellipsis,
              ),
              selected: selected,
              onSelected: _busy
                  ? null
                  : (_) => setState(() => _selectedMyPid = p.id),
            );
          }).toList(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = AuthService.instance.isLoggedIn;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shared Dukaan & Partners'),
        actions: [
          if (loggedIn)
            IconButton(
              tooltip: 'Refresh',
              onPressed: _busy ? null : _loadAll,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: !loggedIn
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Shared dukaan banane ya partner invite code se join karne ke liye pehle Google se login karein.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : _loading
              ? const Center(child: CircularProgressIndicator())
              : SafeArea(
                  top: false,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    children: [
                      if (_error != null) _buildErrorBanner(_error!),
                      if (_myBusinesses.length > 1) _buildSwitcher(),
                      if (_active != null) ...[
                        _buildActiveBusinessCard(_active!),
                        const SizedBox(height: 16),
                      ],
                      _buildJoinCard(),
                      const SizedBox(height: 16),
                      _buildCreateCard(),
                    ],
                  ),
                ),
    );
  }

  Widget _buildErrorBanner(String msg) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Text(
        msg,
        style: TextStyle(color: Colors.red.shade900, fontSize: 13),
      ),
    );
  }

  Widget _buildSwitcher() {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            isExpanded: true,
            value: _active?.businessId,
            items: _myBusinesses
                .map(
                  (b) => DropdownMenuItem(
                    value: b.businessId,
                    child: Text(
                      '${b.shopName} (${b.isOwner ? 'Owner' : 'Partner'})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: _busy
                ? null
                : (id) {
                    if (id == null) return;
                    final b = _myBusinesses.firstWhere(
                      (x) => x.businessId == id,
                    );
                    _selectBusiness(b);
                  },
          ),
        ),
      ),
    );
  }

  Widget _buildActiveBusinessCard(ActiveBusiness active) {
    final totalShare = _members.fold<double>(0, (s, m) => s + m.sharePct);
    final shareOk = (totalShare - 100).abs() < 0.01;

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.storefront, color: _accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    active.shopName,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Chip(
                  label: Text(
                    active.isOwner ? 'Owner' : 'Partner',
                    style: const TextStyle(fontSize: 11),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Aapka slot: ${_activeSlotLabel(active)}  •  Total share: ${_fmtShare(totalShare)}%',
              style: TextStyle(
                fontSize: 12,
                color: shareOk ? Colors.green.shade700 : Colors.orange.shade800,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (!shareOk)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Tip: Sabhi partners ka total share 100% hona chahiye (jaise 80% + 20%).',
                  style: TextStyle(fontSize: 11, color: Colors.orange.shade800),
                ),
              ),
            const Divider(height: 22),
            ..._members.map((m) => _buildMemberTile(active, m)),
            if (active.isOwner && widget.localPartners.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _accent.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _accent.withValues(alpha: 0.2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildLocalPartnerPicker(),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: _accent),
                        onPressed: _busy ? null : _importLocalPartners,
                        icon: const Icon(Icons.sync_rounded, size: 18),
                        label: const Text('Phone ke Partners Import Karein'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (active.isOwner) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _openAddPartnerDialog,
                  icon: const Icon(Icons.person_add_alt_1, size: 18),
                  label: const Text('Naya Partner Slot Jodein'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMemberTile(ActiveBusiness active, BusinessMember m) {
    final inv = _invites[m.id];
    final canManage = active.isOwner;
    final statusText = m.isLinked
        ? 'Linked'
        : (inv != null ? 'Invited' : 'Pending');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: _accent.withValues(alpha: 0.14),
                child: Text(
                  _avatarText(m),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _accent,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.displayName,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      '${_fmtShare(m.sharePct)}% share  •  ${m.isOwner ? 'Owner' : 'Partner'}  •  $statusText',
                      style: TextStyle(
                        fontSize: 12,
                        color: m.isLinked
                            ? Colors.green.shade700
                            : Colors.grey.shade700,
                      ),
                    ),
                  ],
                ),
              ),
              if (canManage) ...[
                IconButton(
                  tooltip: 'Edit',
                  onPressed: _busy ? null : () => _openEditMemberDialog(m),
                  icon: const Icon(Icons.edit_outlined, size: 19),
                ),
                if (!m.isOwner)
                  IconButton(
                    tooltip: 'Remove',
                    onPressed: _busy ? null : () => _confirmRemove(m),
                    icon: Icon(
                      Icons.delete_outline,
                      size: 19,
                      color: Colors.red.shade700,
                    ),
                  ),
              ],
            ],
          ),
          if (canManage && !m.isLinked) ...[
            const SizedBox(height: 8),
            if (inv != null)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.amber.shade200),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            inv.code,
                            style: const TextStyle(
                              fontSize: 20,
                              letterSpacing: 3,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            _fmtExpiry(inv.expiresAt),
                            style: const TextStyle(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Code Copy',
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: inv.code));
                        _snack('Code copy ho gaya: ${inv.code}');
                      },
                      icon: const Icon(Icons.copy, size: 18),
                    ),
                    TextButton(
                      onPressed: () => _copyInviteMessage(m, inv),
                      child: const Text('WhatsApp Msg'),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: _busy ? null : () => _generateInvite(m),
              icon: const Icon(Icons.vpn_key_outlined, size: 17),
              label: Text(
                inv == null ? 'Invite Code Banayein' : 'Naya Code Banayein',
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildJoinCard() {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Invite Code se Dukaan Join Karein',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Owner se mila 6-character code yahan daalein.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _codeCtrl,
              maxLength: 6,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
              ],
              style: const TextStyle(
                fontSize: 20,
                letterSpacing: 4,
                fontWeight: FontWeight.w700,
              ),
              decoration: const InputDecoration(
                labelText: 'Invite Code',
                hintText: 'AB12CD',
                border: OutlineInputBorder(),
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _accent),
                onPressed: _busy ? null : _joinWithCode,
                icon: const Icon(Icons.group_add_outlined, size: 18),
                label: const Text('Dukaan Join Karein'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCreateCard() {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Nayi Shared Dukaan Banayein',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Partnership shuru karne ke liye dukaan create karein; phone ke purane partners exact IDs ke saath saath mein import ho jayenge.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _shopCtrl,
              decoration: const InputDecoration(
                labelText: 'Dukaan ka Naam',
                hintText: 'Dukaan ka naam likhein',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _ownerCtrl,
              decoration: const InputDecoration(
                labelText: 'Aapka Naam (Owner)',
                hintText: 'Aapka naam likhein',
                border: OutlineInputBorder(),
              ),
            ),
            if (widget.localPartners.isNotEmpty) ...[
              const SizedBox(height: 12),
              _buildLocalPartnerPicker(),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _createBusiness,
                icon: const Icon(Icons.add_business_outlined, size: 18),
                label: const Text('Shared Dukaan Create Karein'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PartnerInputDialog extends StatefulWidget {
  final String title;
  final String initialName;
  final double initialShare;
  final String confirmLabel;

  const _PartnerInputDialog({
    required this.title,
    required this.initialName,
    required this.initialShare,
    required this.confirmLabel,
  });

  @override
  State<_PartnerInputDialog> createState() => _PartnerInputDialogState();
}

class _PartnerInputDialogState extends State<_PartnerInputDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _shareCtrl;
  String? _err;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
    final s = widget.initialShare;
    _shareCtrl = TextEditingController(
      text: s == s.roundToDouble() ? s.toInt().toString() : s.toString(),
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _shareCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    final share = double.tryParse(_shareCtrl.text.trim());
    if (name.isEmpty) {
      setState(() => _err = 'Partner ka naam daalein.');
      return;
    }
    if (share == null || share < 0 || share > 100) {
      setState(() => _err = 'Share 0 se 100 ke beech daalein.');
      return;
    }
    Navigator.pop(context, (name: name, share: share));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Partner ka Naam',
              hintText: 'Partner ka naam likhein',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _shareCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Share (%)',
              hintText: 'Jaise: 50',
              border: OutlineInputBorder(),
            ),
          ),
          if (_err != null) ...[
            const SizedBox(height: 8),
            Text(
              _err!,
              style: TextStyle(color: Colors.red.shade700, fontSize: 12),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}