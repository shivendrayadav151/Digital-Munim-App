import 'package:local_auth/local_auth.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:crypto/crypto.dart';
import 'package:excel/excel.dart' as xl;
import 'package:pdf/pdf.dart' show PdfColors, PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart' show ImagePicker, ImageSource;
import 'package:archive/archive.dart' show Archive, ArchiveFile, ZipEncoder, ZipDecoder;
import 'package:url_launcher/url_launcher.dart';
import 'services/supabase_config.dart';
import 'services/auth_service.dart';
import 'screens/login_page.dart';
import 'services/business_service.dart';
import 'services/business_sync_service.dart';
import 'screens/join_business_page.dart';
import 'services/sync_service.dart';
import 'services/auto_backup_service.dart';
// ===========================================================================
// 1. THEME
// ===========================================================================
const Color kPrimary = Color(0xFFC65D3B);      // Warm Terracotta
const Color kPrimaryDark = Color(0xFFA04528);  // Deep Terracotta
const Color kGold = Color(0xFFD99326);         // Ochre Gold
const Color kCream = Color(0xFFFDF6EC);        // Soft Warm Parchment
const Color kInk = Color(0xFF2D1B14);          // Rich Warm Charcoal
const Color kMuted = Color(0xFF7A6357);        // Warm Taupe Grey
const Color kBorder = Color(0xFFEFE2D1);       // Soft Sand Border
const Color kGreen = Color(0xFF2E8B57);
const Color kCoral = Color(0xFFD94A38);
const Color kIndigo = Color(0xFF4F46E5);
const Color kAmber = Color(0xFFD97706);

const Color _kDarkBg = Color(0xFF161210);
const Color _kDarkSurface = Color(0xFF221C19);
const Color _kDarkBorder = Color(0xFF332B26);

bool isDarkOf(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
Color surfaceOf(BuildContext c) => isDarkOf(c) ? _kDarkSurface : Colors.white;
Color borderOf(BuildContext c) => isDarkOf(c) ? _kDarkBorder : kBorder;

TextTheme _bolder(TextTheme t) {
  TextStyle? b(TextStyle? x, FontWeight w) => x?.copyWith(fontWeight: w);
  return t.copyWith(
    bodyLarge: b(t.bodyLarge, FontWeight.w500),
    bodyMedium: b(t.bodyMedium, FontWeight.w500),
    bodySmall: b(t.bodySmall, FontWeight.w500),
    labelLarge: b(t.labelLarge, FontWeight.w700),
    labelMedium: b(t.labelMedium, FontWeight.w600),
    labelSmall: b(t.labelSmall, FontWeight.w600),
    titleLarge: b(t.titleLarge, FontWeight.w700),
    titleMedium: b(t.titleMedium, FontWeight.w600),
    titleSmall: b(t.titleSmall, FontWeight.w600),
  );
}

ThemeData buildTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final bg = isDark ? _kDarkBg : kCream;
  final surface = isDark ? _kDarkSurface : Colors.white;
  final border = isDark ? _kDarkBorder : kBorder;
  final onBg = isDark ? const Color(0xFFF5EFEA) : kInk;

  final scheme = ColorScheme.fromSeed(
    seedColor: kPrimary,
    brightness: brightness,
    surface: surface,
  );
  final baseText = _bolder(ThemeData(brightness: brightness).textTheme);

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    textTheme: GoogleFonts.plusJakartaSansTextTheme(baseText)
        .apply(bodyColor: onBg, displayColor: onBg),
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: onBg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 16,
      titleTextStyle: GoogleFonts.plusJakartaSans(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        color: onBg,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: surface,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: border, width: 1),
      ),
    ),
    dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: kPrimary,
      foregroundColor: Colors.white,
      elevation: 2,
    ),
  );
}

TextStyle numStyle(double size, Color color,
        {FontWeight weight = FontWeight.w700}) =>
    GoogleFonts.plusJakartaSans(
      fontSize: size,
      fontWeight: weight,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalNoti.init();
  try {
    await SupabaseConfig.init();
  } catch (e) {
    debugPrint('Supabase init error: $e');
  }
  runApp(const PizzaApp());
}

// ===========================================================================
// 2. ENUMS + CONSTANTS
// ===========================================================================
enum EntryType { income, expense, drawing, capital, transfer, loan }

enum PaymentMode { cash, upi }

enum FilterPeriod { daily, weekly, monthly, lastMonth, all, custom }

const String kShop = 'shop';
const String kSettlePrefix = 'Settlement';
const String kRefKhata = 'khata|';
const String kRefSalary = 'sal|';
const String kRefSettle = 'settle|';

String _pid(String v) => v == 'ikram'
    ? 'p1'
    : v == 'shivendra'
        ? 'p2'
        : v;

const List<String> kMonths = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

const Map<EntryType, List<String>> kCategories = {
  EntryType.income: [
    'Daily Sale',
    'UPI Sale',
    'Zomato Sale',
    'Swiggy Sale',
    'Udhaar Vasooli',
    'Other Income',
  ],
  EntryType.expense: [
    'Maal / Stock',
    'Rent',
    'Bijli Bill',
    'Chai-Paani',
    'Salary',
    'Platform Commission',
    'Other',
  ],
  EntryType.drawing: ['Personal Drawing', 'Advance'],
  EntryType.capital: ['Extra Poonji', 'Furniture / Setup', 'Initial Capital'],
    EntryType.transfer: ['Cash -> UPI', 'UPI -> Cash'],
  EntryType.loan: ['Cash Udhaar Diya', 'Cash Udhaar Liya'],
};

const Map<String, IconData> kCategoryIcons = {
    'Daily Sale': Icons.storefront_outlined,
  'UPI Sale': Icons.qr_code_2,
  'Zomato Sale': Icons.delivery_dining,
  'Swiggy Sale': Icons.two_wheeler,
  'Udhaar Vasooli': Icons.handshake_outlined,
  'Other Income': Icons.add_circle_outline,
  'Maal / Stock': Icons.inventory_2_outlined,
  'Rent': Icons.home_outlined,
  'Bijli Bill': Icons.bolt,
  'Chai-Paani': Icons.local_cafe_outlined,
  'Salary': Icons.badge_outlined,
  'Platform Commission': Icons.percent,
  'Other': Icons.more_horiz,
  'Personal Drawing': Icons.account_balance_wallet_outlined,
  'Advance': Icons.fast_forward,
  'Extra Poonji': Icons.savings_outlined,
  'Furniture / Setup': Icons.chair_outlined,
  'Initial Capital': Icons.flag_outlined,
  'Cash -> UPI': Icons.swap_horiz,
  'UPI -> Cash': Icons.swap_horiz,
};

String typeLabel(EntryType t) {
  switch (t) {
    case EntryType.income:
      return 'Aaya';
    case EntryType.expense:
      return 'Kharcha';
    case EntryType.drawing:
      return 'Nikaala';
    case EntryType.capital:
      return 'Poonji';
        case EntryType.transfer:
      return 'Transfer';
    case EntryType.loan:
      return 'Udhaar';
  }
}

Color typeColor(EntryType t) {
  switch (t) {
    case EntryType.income:
      return kGreen;
    case EntryType.expense:
      return kCoral;
    case EntryType.drawing:
      return kAmber;
    case EntryType.capital:
      return kIndigo;
        case EntryType.transfer:
      return Colors.purple.shade600;
    case EntryType.loan:
      return Colors.teal.shade600;
  }
}

IconData typeIcon(EntryType t) {
  switch (t) {
    case EntryType.income:
      return Icons.arrow_downward_rounded;
    case EntryType.expense:
      return Icons.arrow_upward_rounded;
    case EntryType.drawing:
      return Icons.account_balance_wallet_outlined;
    case EntryType.capital:
      return Icons.savings_outlined;
        case EntryType.transfer:
      return Icons.swap_horiz_rounded;
    case EntryType.loan:
      return Icons.compare_arrows_rounded;
  }
}

// ===========================================================================
// 3. HELPERS (Smart Comma Parser Included)
// ===========================================================================
double? parseAmount(String raw) {
  var s = raw.trim().replaceAll(' ', '');
  if (s.isEmpty) return null;
  if (s.contains(',') && !s.contains('.')) {
    final parts = s.split(',');
    if (parts.length == 2 && parts[1].length <= 2) {
      s = '${parts[0]}.${parts[1]}';
    } else {
      s = s.replaceAll(',', '');
    }
  } else {
    s = s.replaceAll(',', '');
  }
  return double.tryParse(s);
}

String money(double v) {
  final r = (v * 100).round() / 100;
  final neg = r < 0;
  final abs = r.abs();
  final whole = abs.truncate();
  final paise = ((abs - whole) * 100).round();
  final s = whole.toString();
  String out;
  if (s.length <= 3) {
    out = s;
  } else {
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    out = '${parts.join(',')},$last3';
  }
  if (paise > 0) out = '$out.${paise.toString().padLeft(2, '0')}';
  return '${neg ? '-' : ''}₹$out';
}

String plainAmount(double v) =>
    v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);

String two(int n) => n.toString().padLeft(2, '0');
String formatDate(DateTime d) => '${two(d.day)}/${two(d.month)}/${d.year}';
String formatDateTime(DateTime d) =>
    '${formatDate(d)}  ${two(d.hour)}:${two(d.minute)}';

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String dayLabel(DateTime d) {
  final now = DateTime.now();
  if (sameDay(d, now)) return 'Aaj';
  if (sameDay(d, now.subtract(const Duration(days: 1)))) return 'Kal';
  return formatDate(d);
}

String dateKey(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
String monthKey(DateTime d) => '${d.year}-${two(d.month)}';
String monthLabel(DateTime d) => '${kMonths[d.month - 1]} ${d.year}';
int monthIndex(DateTime d) => d.year * 12 + d.month - 1;

int _idCounter = 0;
String newId() => '${DateTime.now().microsecondsSinceEpoch}${_idCounter++}';

String buildUpiReminderBlock({
  required String upiId,
  required String shopName,
  required num amount,
  String note = 'Hisab Payment',
}) {
  final id = upiId.trim();
  if (id.isEmpty) return '';
  final amt = amount.toDouble();
  final params = <String, String>{
    'pa': id,
    'pn': shopName.trim().isEmpty ? 'Munim' : shopName.trim(),
    if (amt > 0) 'am': amt.toStringAsFixed(amt == amt.roundToDouble() ? 0 : 2),
    'cu': 'INR',
    'tn': note,
  };
  final upiUrl = Uri(scheme: 'upi', host: 'pay', queryParameters: params).toString();
  return '\n\n💳 UPI se pay karein:\nUPI ID: $id\nPay Link: $upiUrl';
}

void snack(BuildContext c, String msg) {
  ScaffoldMessenger.of(c).showSnackBar(
    SnackBar(
      content: Text(msg, style: const TextStyle(fontSize: 13)),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );
}

// ===========================================================================
// 4. SHARED WIDGETS
// ===========================================================================
InputDecoration appInput(
  BuildContext context,
  String label, {
  String? hint,
  Widget? prefix,
  bool filled = false,
}) {
  final r = BorderRadius.circular(12);
  if (!filled) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: prefix,
      isDense: true,
      border: OutlineInputBorder(borderRadius: r),
    );
  }
  return InputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon: prefix,
    filled: true,
    fillColor: surfaceOf(context),
    isDense: true,
    enabledBorder: OutlineInputBorder(
      borderRadius: r,
      borderSide: BorderSide(color: borderOf(context)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: r,
      borderSide: const BorderSide(color: kPrimary, width: 1.5),
    ),
  );
}

Widget dismissBg() => Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.only(right: 20),
      alignment: Alignment.centerRight,
      decoration: BoxDecoration(
        color: kCoral,
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Icon(Icons.delete_outline, color: Colors.white),
    );

Widget emptyState(IconData icon, String title, [String? sub]) {
  return Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: kPrimary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 36, color: kPrimary),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          if (sub != null) ...[
            const SizedBox(height: 4),
            Text(
              sub,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: kMuted),
            ),
          ],
        ],
      ),
    ),
  );
}

Widget sectionTitle(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
      child: Text(
        t,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: kMuted,
        ),
      ),
    );

Widget editHint() => const Padding(
      padding: EdgeInsets.only(left: 6),
      child: Icon(Icons.edit_outlined, size: 14, color: kMuted),
    );

Widget pillChip({
  required BuildContext context,
  required String label,
  required bool selected,
  required VoidCallback onTap,
  IconData? icon,
}) {
  return GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: selected ? kPrimary : surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: selected ? kPrimary : borderOf(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: selected ? Colors.white : kMuted),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? Colors.white : null,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

Widget cashUpiRow(
  BuildContext context,
  PaymentMode mode,
  ValueChanged<PaymentMode> onChanged, {
  String upiLabel = '📱 UPI / Bank',
}) {
  return Row(
    children: [
      Expanded(
        child: pillChip(
          context: context,
          label: '💵 Cash',
          selected: mode == PaymentMode.cash,
          onTap: () => onChanged(PaymentMode.cash),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: pillChip(
          context: context,
          label: upiLabel,
          selected: mode == PaymentMode.upi,
          onTap: () => onChanged(PaymentMode.upi),
        ),
      ),
    ],
  );
}

Widget bigButton(String label, Color color, VoidCallback? onPressed,
    {double height = 46}) {
  return SizedBox(
    width: double.infinity,
    height: height,
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: color,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: onPressed,
      child: Text(label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
    ),
  );
}

Future<T?> showAppSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: builder,
  );
}

class SheetFrame extends StatelessWidget {
  final String title;
  final Color? color;
  final Widget? trailing;
  final List<Widget> children;
  const SheetFrame({
    super.key,
    required this.title,
    required this.children,
    this.color,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 18,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: const Icon(Icons.arrow_back_rounded, size: 22),
                  onPressed: () => Navigator.pop(context),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}

class DeletableCard extends StatelessWidget {
  final Key dismissKey;
  final Widget child;
  final VoidCallback onDelete;
  final Future<bool> Function()? confirm;
  final double bottom;
  const DeletableCard({
    super.key,
    required this.dismissKey,
    required this.child,
    required this.onDelete,
    this.confirm,
    this.bottom = 8,
  });

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: dismissKey,
      direction: DismissDirection.endToStart,
      background: dismissBg(),
      confirmDismiss: confirm == null ? null : (_) => confirm!(),
      onDismissed: (_) => onDelete(),
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Card(child: child),
      ),
    );
  }
}

class StatBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const StatBox(
      {super.key,
      required this.label,
      required this.value,
      required this.color});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: kMuted)),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: numStyle(18, color)),
            ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// 5. MODELS
// ===========================================================================
class Partner {
  final String id;
  String name;
  double pct;

  Partner({required this.id, required this.name, required this.pct});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'pct': pct};

  factory Partner.fromJson(Map<String, dynamic> j) => Partner(
        id: j['id'] as String,
        name: j['name'] as String,
        pct: (j['pct'] as num).toDouble(),
      );
}

class HisabEntry {
  final String id;
  final EntryType type;
  final double amount;
  final String category;
  final String note;
  final PaymentMode paymentMode;
  final String paidBy;
  final String createdBy;
  final DateTime date;
  final String item;
  final double qty;
  final String ref;
  final String photo;

  HisabEntry({
    required this.id,
    required this.type,
    required this.amount,
    required this.category,
    required this.note,
    required this.paymentMode,
    required this.paidBy,
    required this.createdBy,
    required this.date,
    this.item = '',
    this.qty = 0,
    this.ref = '',
    this.photo = '',
  });

  HisabEntry copyWith({
    EntryType? type,
    double? amount,
    String? category,
    String? note,
    PaymentMode? paymentMode,
    String? paidBy,
    DateTime? date,
    String? photo,
  }) =>
      HisabEntry(
        id: id,
        type: type ?? this.type,
        amount: amount ?? this.amount,
        category: category ?? this.category,
        note: note ?? this.note,
        paymentMode: paymentMode ?? this.paymentMode,
        paidBy: paidBy ?? this.paidBy,
        createdBy: createdBy,
        date: date ?? this.date,
        item: item,
        qty: qty,
        ref: ref,
        photo: photo ?? this.photo,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'amount': amount,
        'category': category,
        'note': note,
        'paymentMode': paymentMode.name,
        'paidBy': paidBy,
        'createdBy': createdBy,
        'date': date.toIso8601String(),
        if (item.isNotEmpty) 'item': item,
        if (item.isNotEmpty) 'qty': qty,
        if (ref.isNotEmpty) 'ref': ref,
        if (photo.isNotEmpty) 'photo': photo,
      };

  factory HisabEntry.fromJson(Map<String, dynamic> j) => HisabEntry(
        id: j['id'] as String,
        type: EntryType.values.byName(j['type'] as String),
        amount: (j['amount'] as num).toDouble(),
        category: j['category'] as String,
        note: (j['note'] ?? '') as String,
        paymentMode: PaymentMode.values.byName(j['paymentMode'] as String),
        paidBy: _pid(j['paidBy'] as String),
        createdBy: (j['createdBy'] ?? '') as String,
        date: DateTime.parse(j['date'] as String),
        item: (j['item'] ?? '') as String,
        qty: (j['qty'] as num?)?.toDouble() ?? 0,
        ref: (j['ref'] ?? '') as String,
        photo: (j['photo'] ?? '') as String,
      );
}

class Party {
  final String id;
  String name;
  bool isCustomer;
  String phone;
  String note;

  Party({
    required this.id,
    required this.name,
    required this.isCustomer,
    this.phone = '',
    this.note = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'isCustomer': isCustomer,
        if (phone.isNotEmpty) 'phone': phone,
        if (note.isNotEmpty) 'note': note,
      };

  factory Party.fromJson(Map<String, dynamic> j) => Party(
        id: j['id'] as String,
        name: j['name'] as String,
        isCustomer: j['isCustomer'] as bool,
        phone: (j['phone'] ?? '') as String,
        note: (j['note'] ?? '') as String,
      );
}

class KhataTxn {
  final String id;
  final String partyId;
  final double amount;
  final bool given;
  final String note;
  final DateTime date;

  KhataTxn({
    required this.id,
    required this.partyId,
    required this.amount,
    required this.given,
    required this.note,
    required this.date,
  });

  KhataTxn copyWith({double? amount, DateTime? date, String? note}) => KhataTxn(
        id: id,
        partyId: partyId,
        amount: amount ?? this.amount,
        given: given,
        note: note ?? this.note,
        date: date ?? this.date,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'partyId': partyId,
        'amount': amount,
        'given': given,
        'note': note,
        'date': date.toIso8601String(),
      };

  factory KhataTxn.fromJson(Map<String, dynamic> j) => KhataTxn(
        id: j['id'] as String,
        partyId: j['partyId'] as String,
        amount: (j['amount'] as num).toDouble(),
        given: j['given'] as bool,
        note: (j['note'] ?? '') as String,
        date: DateTime.parse(j['date'] as String),
      );
}

class MenuDish {
  final String id;
  String name;
  double price;

  MenuDish({required this.id, required this.name, required this.price});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'price': price};

  factory MenuDish.fromJson(Map<String, dynamic> j) => MenuDish(
        id: j['id'] as String,
        name: j['name'] as String,
        price: (j['price'] as num).toDouble(),
      );
}

class StockItem {
  final String id;
  String name;
  String unit;
  double qty;
  double minQty;

  StockItem({
    required this.id,
    required this.name,
    required this.unit,
    required this.qty,
    required this.minQty,
  });

  bool get low => qty <= minQty;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'unit': unit,
        'qty': qty,
        'minQty': minQty,
      };

  factory StockItem.fromJson(Map<String, dynamic> j) => StockItem(
        id: j['id'] as String,
        name: j['name'] as String,
        unit: (j['unit'] ?? '') as String,
        qty: (j['qty'] as num).toDouble(),
        minQty: (j['minQty'] as num).toDouble(),
      );
}

class Staff {
  final String id;
  String name;
  double salary;
  Map<String, double> paid;

  Staff({
    required this.id,
    required this.name,
    required this.salary,
    Map<String, double>? paid,
  }) : paid = paid ?? <String, double>{};

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'salary': salary, 'paid': paid};

  factory Staff.fromJson(Map<String, dynamic> j) {
    final p = <String, double>{};
    final raw = j['paid'];
    if (raw is Map) {
      raw.forEach((k, v) => p[k.toString()] = (v as num).toDouble());
    }
    return Staff(
      id: j['id'] as String,
      name: j['name'] as String,
      salary: (j['salary'] as num).toDouble(),
      paid: p,
    );
  }
}

class StaffMonth {
  final int absent;
  final int half;
  final double deduction;
  final double earned;
  final double paid;
  StaffMonth(this.absent, this.half, this.deduction, this.earned, this.paid);
  double get payable => earned - paid;
}

class Recurring {
  final String id;
  final String category;
  final double amount;
  final int day;
  final String paidBy;
  final PaymentMode mode;
  final String note;
  int lastIdx;

  Recurring({
    required this.id,
    required this.category,
    required this.amount,
    required this.day,
    required this.paidBy,
    required this.mode,
    required this.note,
    required this.lastIdx,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category,
        'amount': amount,
        'day': day,
        'paidBy': paidBy,
        'mode': mode.name,
        'note': note,
        'lastIdx': lastIdx,
      };

  factory Recurring.fromJson(Map<String, dynamic> j) => Recurring(
        id: j['id'] as String,
        category: j['category'] as String,
        amount: (j['amount'] as num).toDouble(),
        day: (j['day'] as num).toInt(),
        paidBy: _pid(j['paidBy'] as String),
        mode: PaymentMode.values.byName(j['mode'] as String),
        note: (j['note'] ?? '') as String,
        lastIdx: (j['lastIdx'] as num).toInt(),
      );
}

class DayClose {
  final String id;
  final DateTime date;
  final double appCash;
  final double actualCash;
  final String note;
  final String by;

  DayClose({
    required this.id,
    required this.date,
    required this.appCash,
    required this.actualCash,
    required this.note,
    required this.by,
  });

  double get diff => actualCash - appCash;

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date.toIso8601String(),
        'appCash': appCash,
        'actualCash': actualCash,
        'note': note,
        'by': by,
      };

  factory DayClose.fromJson(Map<String, dynamic> j) => DayClose(
        id: j['id'] as String,
        date: DateTime.parse(j['date'] as String),
        appCash: (j['appCash'] as num).toDouble(),
        actualCash: (j['actualCash'] as num).toDouble(),
        note: (j['note'] ?? '') as String,
        by: (j['by'] ?? '') as String,
      );
}

class AuditLog {
  final DateTime time;
  final String user;
  final String text;

  AuditLog({required this.time, required this.user, required this.text});

  Map<String, dynamic> toJson() =>
      {'time': time.toIso8601String(), 'user': user, 'text': text};

  factory AuditLog.fromJson(Map<String, dynamic> j) => AuditLog(
        time: DateTime.parse(j['time'] as String),
        user: (j['user'] ?? '') as String,
        text: (j['text'] ?? '') as String,
      );
}

class SettleLine {
  final String name;
  final double amount; // + = partner ko diya, - = partner se liya
  SettleLine(this.name, this.amount);

  Map<String, dynamic> toJson() => {'name': name, 'amount': amount};

  factory SettleLine.fromJson(Map<String, dynamic> j) => SettleLine(
        (j['name'] ?? '') as String,
        (j['amount'] as num).toDouble(),
      );
}

class SettleRecord {
  final String id;
  final DateTime time; // kab kiya
  final DateTime forDate; // entries kis date par bani
  final String period;
  final String by;
  final PaymentMode mode;
  final double income;
  final double expense;
  final double gallaBefore;
  final double gallaAfter;
  final double cashAfter;
  final double upiAfter;
  final List<SettleLine> lines;

  SettleRecord({
    required this.id,
    required this.time,
    required this.forDate,
    required this.period,
    required this.by,
    required this.mode,
    required this.income,
    required this.expense,
    required this.gallaBefore,
    required this.gallaAfter,
    required this.cashAfter,
    required this.upiAfter,
    required this.lines,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'time': time.toIso8601String(),
        'forDate': forDate.toIso8601String(),
        'period': period,
        'by': by,
        'mode': mode.name,
        'income': income,
        'expense': expense,
        'gallaBefore': gallaBefore,
        'gallaAfter': gallaAfter,
        'cashAfter': cashAfter,
        'upiAfter': upiAfter,
        'lines': lines.map((e) => e.toJson()).toList(),
      };

  factory SettleRecord.fromJson(Map<String, dynamic> j) => SettleRecord(
        id: j['id'] as String,
        time: DateTime.parse(j['time'] as String),
        forDate: DateTime.parse(j['forDate'] as String),
        period: (j['period'] ?? '') as String,
        by: (j['by'] ?? '') as String,
        mode: PaymentMode.values.byName(j['mode'] as String),
        income: (j['income'] as num).toDouble(),
        expense: (j['expense'] as num).toDouble(),
        gallaBefore: (j['gallaBefore'] as num).toDouble(),
        gallaAfter: (j['gallaAfter'] as num).toDouble(),
        cashAfter: (j['cashAfter'] as num).toDouble(),
        upiAfter: (j['upiAfter'] as num).toDouble(),
        lines: ((j['lines'] as List?) ?? const [])
            .map((e) => SettleLine.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class PartnerAcc {
  double pocket = 0;
  double draw = 0;
  double cap = 0;
  double held = 0;
}

class Summary {
  double income = 0;
  double expense = 0;
  final Map<String, PartnerAcc> acc = {};

  PartnerAcc of(String partnerId) =>
      acc.putIfAbsent(partnerId, () => PartnerAcc());

  double get net => income - expense;

  double finalFor(Partner p) {
    final a = of(p.id);
    return net * p.pct / 100 + a.pocket - a.draw - a.held;
  }
}

// ===========================================================================
// 6. STORE (Debounced Save, SHA-256 PIN, Two-Way Khata Sync)
// ===========================================================================
class Store extends ChangeNotifier {
  final List<HisabEntry> entries = [];
  final List<Party> parties = [];
  final List<KhataTxn> txns = [];
  final List<MenuDish> menu = [];
  final List<StockItem> stock = [];
  final List<Staff> staff = [];
  final Map<String, Map<String, int>> attendance = {};
  final List<Recurring> recurring = [];
  final List<DayClose> closes = [];
    final List<AuditLog> audit = [];
  final List<SettleRecord> settles = [];
  final Map<String, List<String>> customCats = {};
  final List<Partner> partners = [
    Partner(id: 'p1', name: 'Owner', pct: 100),
  ];

  bool get isPartnership => partners.length > 1;

  String shopName = 'Munim';
  String upiId = '';
  String shopPhone = '';
  String shopAddress = '';
  int billNo = 1000;
  String userId = 'p1';
  bool onboarded = false;
  String pinHash = '';
  String recoveryHash = '';
  bool bioEnabled = true;
  int themeIdx = 1; // 1 = Light (default), 2 = Dark, 0 = System
    DateTime? lastBackup;
  int pinFails = 0;
  DateTime? lockUntil;

  int get lockSecondsLeft {
    final l = lockUntil;
    if (l == null) return 0;
    final s = l.difference(DateTime.now()).inSeconds + 1;
    return s > 0 ? s : 0;
  }

  bool tryPin(String pin) {
    if (lockSecondsLeft > 0) return false;
    if (checkPin(pin)) {
      pinFails = 0;
      lockUntil = null;
      commit();
      return true;
    }
    pinFails++;
    if (pinFails >= 5) {
      lockUntil = DateTime.now().add(const Duration(seconds: 60));
      pinFails = 0;
    }
    commit();
    unawaited(flushSave());
    return false;
  }

  bool loaded = false;
  int autoAdded = 0;
  Timer? _saveTimer;

  bool get hasPin => pinHash.isNotEmpty;
  bool get hasRecovery => recoveryHash.isNotEmpty;
  String get userName => partnerById(userId)?.name ?? partners.first.name;

  ThemeMode get themeMode => themeIdx == 1
      ? ThemeMode.light
      : themeIdx == 2
          ? ThemeMode.dark
          : ThemeMode.system;

  @override
  void dispose() {
    _saveTimer?.cancel();
    super.dispose();
  }

  // ---- Categories ----
  List<String> catsFor(EntryType t) {
    final base = List<String>.from(kCategories[t]!);
    final extra = customCats[t.name] ?? const <String>[];
    final i = base.indexWhere((c) => c == 'Other' || c == 'Other Income');
    base.insertAll(i < 0 ? base.length : i, extra);
    return base;
  }

  bool isCustomCat(EntryType t, String name) =>
      (customCats[t.name] ?? const <String>[]).contains(name);

  void addCategory(EntryType t, String name) {
    if (catsFor(t).contains(name)) return;
    customCats.putIfAbsent(t.name, () => <String>[]).add(name);
    log('Nayi category: $name');
    commit();
  }

  void renameCategory(EntryType t, String oldName, String newName) {
    final list = customCats[t.name];
    if (list == null) return;
    final idx = list.indexOf(oldName);
    if (idx < 0 || catsFor(t).contains(newName)) return;
    list[idx] = newName;
    for (var i = 0; i < entries.length; i++) {
      if (entries[i].type == t && entries[i].category == oldName) {
        entries[i] = entries[i].copyWith(category: newName);
      }
    }
    log('Category rename: $oldName -> $newName');
    commit();
  }

  void removeCategory(EntryType t, String name) {
    customCats[t.name]?.remove(name);
    log('Category hatayi: $name');
    commit();
  }

  // ---- Partners ----
  Partner? partnerById(String id) {
    for (final p in partners) {
      if (p.id == id) return p;
    }
    return null;
  }

  String personName(String id) {
    if (id == kShop) return 'Shop Galla';
    return partnerById(id)?.name ?? 'Hata hua partner';
  }

  double get totalPct => partners.fold<double>(0, (a, p) => a + p.pct);

  static List<double> equalShares(int n) {
    final base = (10000 / n).floor() / 100;
    final list = List<double>.filled(n, base);
    list[n - 1] = ((100 - base * (n - 1)) * 100).round() / 100;
    return list;
  }

  void _equalSplit() {
    final eq = equalShares(partners.length);
    for (var i = 0; i < partners.length; i++) {
      partners[i].pct = eq[i];
    }
  }

  void addPartner(String name) {
    partners.add(Partner(id: newId(), name: name, pct: 0));
    _equalSplit();
    log('Naya partner: $name');
    commit();
  }

  void renamePartner(String id, String name) {
    final p = partnerById(id);
    if (p == null) return;
    log('Partner naam: ${p.name} -> $name');
    p.name = name;
    commit();
  }

  bool partnerInUse(String id) =>
      entries.any((e) => e.paidBy == id) ||
      recurring.any((r) => r.paidBy == id);

  void reassignPartner(String from, String to) {
    for (var i = 0; i < entries.length; i++) {
      if (entries[i].paidBy == from) {
        entries[i] = entries[i].copyWith(paidBy: to);
      }
    }
    for (var i = 0; i < recurring.length; i++) {
      final r = recurring[i];
      if (r.paidBy != from) continue;
      recurring[i] = Recurring(
        id: r.id,
        category: r.category,
        amount: r.amount,
        day: r.day,
        paidBy: to,
        mode: r.mode,
        note: r.note,
        lastIdx: r.lastIdx,
      );
    }
    log('Entries ${personName(from)} se ${personName(to)} par shift ki');
  }

  String? removePartner(String id) {
    if (partners.length <= 1) return 'Kam se kam 1 partner rehna chahiye';
    if (partnerInUse(id)) {
      return 'Is partner ki entries hain. Pehle unhe kisi aur partner par shift karein.';
    }
    final p = partnerById(id);
    if (p == null) return null;
    partners.remove(p);
    _equalSplit();
    if (userId == id) userId = partners.first.id;
    log('Partner hataya: ${p.name}');
    commit();
    return null;
  }

  void setShares(Map<String, double> m) {
    for (final p in partners) {
      p.pct = m[p.id] ?? p.pct;
    }
    log('Share badla: ${partners.map((p) => plainAmount(p.pct)).join(' / ')}');
    commit();
  }

  void _fixUser() {
    if (partners.isEmpty) {
      partners.add(Partner(id: 'p1', name: 'Partner 1', pct: 100));
    }
    if (partnerById(userId) == null) userId = partners.first.id;
  }

  // ---- PIN (SHA-256 + Recovery Code) ----
  static String _legacyHashPin(String pin) {
    var h = 7;
    for (final c in 'apc|$pin|k9'.codeUnits) {
      h = (h * 131 + c) % 1000000007;
    }
    return 'h$h';
  }

  static String hashPin(String pin) {
    final bytes = utf8.encode('apc_v2|$pin|s9#k2');
    return 's2_${sha256.convert(bytes)}';
  }

  bool checkPin(String pin) {
    if (hashPin(pin) == pinHash) return true;
    // Purane weak hash ko automatically SHA-256 par upgrade karo
    if (_legacyHashPin(pin) == pinHash) {
      pinHash = hashPin(pin);
      commit();
      return true;
    }
    return false;
  }

  String setPin(String pin) {
    pinHash = hashPin(pin);
    final rnd = math.Random.secure();
    final code = 'APC-${100000 + rnd.nextInt(900000)}';
    recoveryHash = hashPin(code);
    log('PIN lock set/change kiya');
    commit();
    return code;
  }

  bool checkRecovery(String code) =>
      recoveryHash.isNotEmpty &&
      hashPin(code.trim().toUpperCase()) == recoveryHash;

  void removePin() {
    pinHash = '';
    recoveryHash = '';
    log('PIN lock hataya');
    commit();
  }

  // ---- Load / Save (Debounced) ----

  List<T> _list<T>(dynamic v, T Function(Map<String, dynamic>) f) {
    if (v is! List) return <T>[];
    return v.map((e) => f(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();

    final raw = p.getString('entries_v1');
    if (raw != null) {
      var failed = 0;
      try {
        final list = jsonDecode(raw) as List;
        for (final e in list) {
          try {
            final he = HisabEntry.fromJson(Map<String, dynamic>.from(e as Map));
            entries.add(he);
          } catch (_) {
            failed++;
          }
        }
      } catch (_) {
        failed++;
      }
      if (failed > 0) await p.setString('entries_corrupt_backup', raw);
    }

    final raw2 = p.getString('data_v2');
    if (raw2 != null) {
      try {
        _applyData(Map<String, dynamic>.from(jsonDecode(raw2) as Map));
      } catch (_) {
        await p.setString('data_v2_corrupt_backup', raw2);
      }
    }

    pinHash = p.getString('pin_hash') ?? '';
    recoveryHash = p.getString('recovery_hash') ?? '';
    bioEnabled = p.getBool('bio_enabled') ?? true;
        themeIdx = p.getInt('theme_idx') ?? 1;
    pinFails = p.getInt('pin_fails') ?? 0;
    final lu = p.getString('lock_until');
    if (lu != null) lockUntil = DateTime.tryParse(lu);
    final uid = p.getString('user_id');
    if (uid != null) {
      userId = uid;
    } else {
      final idx = p.getInt('user_idx') ??
          ((p.getString('user') ?? '').startsWith('Shiv') ? 1 : 0);
      userId = partners[idx.clamp(0, partners.length - 1)].id;
    }
    _fixUser();
    onboarded = p.getBool('onboarded') ??
        (entries.isNotEmpty || parties.isNotEmpty || partners.length > 1);
    final lb = p.getString('last_backup');
    if (lb != null) lastBackup = DateTime.tryParse(lb);

    final added = applyRecurring(commitChanges: false);
    if (added > 0) {
      autoAdded = added;
      unawaited(_save());
    }

    loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      'entries_v1',
      jsonEncode(entries.map((e) => e.toJson()).toList()),
    );
    await p.setString('data_v2', jsonEncode(_dataMap()));
    await p.setString('pin_hash', pinHash);
    await p.setString('recovery_hash', recoveryHash);
    await p.setBool('bio_enabled', bioEnabled);
    await p.setInt('theme_idx', themeIdx);
    await p.setBool('onboarded', onboarded);
    await p.setString('user_id', userId);
    await p.setInt('pin_fails', pinFails);
    final lu = lockUntil;
    if (lu != null) {
      await p.setString('lock_until', lu.toIso8601String());
    } else {
      await p.remove('lock_until');
    }
    final lb = lastBackup;
    if (lb != null) await p.setString('last_backup', lb.toIso8601String());
  }

  // ---- Multi-partner Live Cloud Sync ----
  String? activeBusinessId;
  bool _applyingRemote = false;
  Timer? _pushTimer;
  Timer? _pullTimer;

  Future<void> initCloudSync() async {
    final active = await BusinessService.instance.loadActive();
    if (active == null) {
      activeBusinessId = null;
      await BusinessSyncService.instance.unsubscribe();
      return;
    }
    activeBusinessId = active.businessId;

    // Shop name aur partners list cloud business se sync karein
    if (active.shopName.trim().isNotEmpty) {
      shopName = active.shopName.trim();
    }
    try {
      final members = await BusinessService.instance.fetchMembers(active.businessId);
      if (members.isNotEmpty) {
        final syncedPartners = members
            .map(
              (m) => Partner(
                id: m.localPartnerId.isNotEmpty ? m.localPartnerId : m.id,
                name: m.displayName.trim().isNotEmpty ? m.displayName.trim() : 'Partner',
                pct: m.sharePct,
              ),
            )
            .toList();
        partners
          ..clear()
          ..addAll(syncedPartners);
      }
      await _save();
      notifyListeners();
    } catch (e) {
      debugPrint('initCloudSync members error: $e');
    }

    await pullCloudNow();
    BusinessSyncService.instance.subscribe(
      businessId: active.businessId,
      onRemoteChange: (_) => _schedulePull(),
    );
  }

  void _schedulePull() {
    _pullTimer?.cancel();
    _pullTimer = Timer(const Duration(milliseconds: 500), () {
      unawaited(pullCloudNow());
    });
  }

  Future<void> pullCloudNow() async {
    final bid = activeBusinessId;
    if (bid == null) return;
    try {
      final data = await BusinessSyncService.instance.pullAll(bid);
      _applyingRemote = true;

      final newEntries = _list<HisabEntry>(data['entries'], HisabEntry.fromJson);
      final newParties = _list<Party>(data['parties'], Party.fromJson);
      final newTxns = _list<KhataTxn>(data['khata_txns'], KhataTxn.fromJson);
      final newMenu = _list<MenuDish>(data['menu_dishes'], MenuDish.fromJson);
      final newStock = _list<StockItem>(data['stock_items'], StockItem.fromJson);
      final newStaff = _list<Staff>(data['staff'], Staff.fromJson);
      final newRec = _list<Recurring>(data['recurring_expenses'], Recurring.fromJson);
      final newCloses = _list<DayClose>(data['day_closes'], DayClose.fromJson);
      final newSettles = _list<SettleRecord>(data['settles'], SettleRecord.fromJson);
      final newAudit = _list<AuditLog>(data['audit_logs'], AuditLog.fromJson);

      final newAtt = <String, Map<String, int>>{};
      for (final r in (data['staff_attendance'] ?? const [])) {
        final sid = (r['staffId'] ?? '').toString();
        final dt = (r['date'] ?? '').toString();
        final st = (r['status'] as num?)?.toInt() ?? 0;
        if (sid.isEmpty || dt.isEmpty) continue;
        newAtt.putIfAbsent(sid, () => <String, int>{})[dt] = st;
      }

      entries..clear()..addAll(newEntries);
      parties..clear()..addAll(newParties);
      txns..clear()..addAll(newTxns);
      menu..clear()..addAll(newMenu);
      stock..clear()..addAll(newStock);
      staff..clear()..addAll(newStaff);
      recurring..clear()..addAll(newRec);
      closes..clear()..addAll(newCloses);
      settles..clear()..addAll(newSettles);
      audit..clear()..addAll(newAudit);
      attendance..clear()..addAll(newAtt);

      await _save();
      notifyListeners();
    } catch (e) {
      debugPrint('pullCloudNow error: $e');
    } finally {
      _applyingRemote = false;
    }
  }

  void _schedulePush() {
    if (_applyingRemote || activeBusinessId == null) return;
    _pushTimer?.cancel();
    _pushTimer = Timer(const Duration(milliseconds: 900), () {
      unawaited(pushCloudAll());
    });
  }

  Future<void> pushCloudAll() async {
    final bid = activeBusinessId;
    if (bid == null || _applyingRemote) return;
    try {
      final sync = BusinessSyncService.instance;

      // Local bill photos ko shops/{business_id}/bills/ par upload karein
      for (var i = 0; i < entries.length; i++) {
        final e = entries[i];
        if (e.photo.isNotEmpty && !sync.isCloudPhotoPath(e.photo)) {
          final f = await photoFile(e.photo);
          if (await f.exists()) {
            final cloudPath = await sync.uploadShopPhoto(
              businessId: bid,
              entryId: e.id,
              file: f,
            );
            if (cloudPath != null) {
              entries[i] = e.copyWith(photo: cloudPath);
            }
          }
        }
      }

      await Future.wait([
        for (final e in entries) sync.upsertEntry(bid, e.toJson()),
        for (final p in parties) sync.upsertParty(bid, p.toJson()),
        for (final t in txns) sync.upsertKhataTxn(bid, t.toJson()),
        for (final m in menu) sync.upsertMenuDish(bid, m.toJson()),
        for (final s in stock) sync.upsertStockItem(bid, s.toJson()),
        for (final st in staff) sync.upsertStaff(bid, st.toJson()),
        for (final r in recurring) sync.upsertRecurring(bid, r.toJson()),
        for (final c in closes) sync.upsertDayClose(bid, c.toJson()),
        for (final sr in settles) sync.upsertSettle(bid, sr.toJson()),
        for (final a in audit.take(50)) sync.upsertAuditLog(bid, a.toJson()),
        for (final entry in attendance.entries)
          for (final d in entry.value.entries)
            sync.upsertAttendance(
              bid,
              staffId: entry.key,
              attDate: d.key,
              status: d.value,
            ),
      ]);
    } catch (e) {
      debugPrint('pushCloudAll error: $e');
    }
  }

  void commit() {
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), () {
      unawaited(_save());
    });
    AutoBackupService.instance.markDirty();
    _schedulePush();
  }

  Future<void> flushSave() async {
    _saveTimer?.cancel();
    await _save();
  }
  Map<String, dynamic> _dataMap() => {
        'parties': parties.map((e) => e.toJson()).toList(),
        'txns': txns.map((e) => e.toJson()).toList(),
        'menu': menu.map((e) => e.toJson()).toList(),
        'stock': stock.map((e) => e.toJson()).toList(),
        'staff': staff.map((e) => e.toJson()).toList(),
        'attendance': attendance,
        'recurring': recurring.map((e) => e.toJson()).toList(),
        'closes': closes.map((e) => e.toJson()).toList(),
        'audit': audit.map((e) => e.toJson()).toList(),
        'settles': settles.map((e) => e.toJson()).toList(),
        'customCats': customCats,
        'settings': {
          'shopName': shopName,
          'upiId': upiId,
          'shopPhone': shopPhone,
          'shopAddress': shopAddress,
          'billNo': billNo,
          'partners': partners.map((e) => e.toJson()).toList(),
        },
      };

  void _applyData(Map<String, dynamic> m) {
    final newParties = _list<Party>(m['parties'], Party.fromJson);
    final newTxns = _list<KhataTxn>(m['txns'], KhataTxn.fromJson);
    final newMenu = _list<MenuDish>(m['menu'], MenuDish.fromJson);
    final newStock = _list<StockItem>(m['stock'], StockItem.fromJson);
    final newStaff = _list<Staff>(m['staff'], Staff.fromJson);
    final newRec = _list<Recurring>(m['recurring'], Recurring.fromJson);
    final newCloses = _list<DayClose>(m['closes'], DayClose.fromJson);
        final newAudit = _list<AuditLog>(m['audit'], AuditLog.fromJson);
    final newSettles = _list<SettleRecord>(m['settles'], SettleRecord.fromJson);

    final newAtt = <String, Map<String, int>>{};
    final a = m['attendance'];
    if (a is Map) {
      a.forEach((sid, v) {
        if (v is Map) {
          final inner = <String, int>{};
          v.forEach((k, x) => inner[k.toString()] = (x as num).toInt());
          newAtt[sid.toString()] = inner;
        }
      });
    }

    final newCats = <String, List<String>>{};
    final cc = m['customCats'];
    if (cc is Map) {
      cc.forEach((k, v) {
        if (v is List) {
          newCats[k.toString()] = v.map((x) => x.toString()).toList();
        }
      });
    }

    parties..clear()..addAll(newParties);
    txns..clear()..addAll(newTxns);
    menu..clear()..addAll(newMenu);
    stock..clear()..addAll(newStock);
    staff..clear()..addAll(newStaff);
    recurring..clear()..addAll(newRec);
    closes..clear()..addAll(newCloses);
        audit..clear()..addAll(newAudit);
    settles..clear()..addAll(newSettles);
    attendance..clear()..addAll(newAtt);
    customCats..clear()..addAll(newCats);

    final s = m['settings'];
    if (s is Map) {
      shopName = (s['shopName'] ?? shopName) as String;
      upiId = (s['upiId'] ?? '').toString().trim();
      shopPhone = (s['shopPhone'] ?? '').toString().trim();
      shopAddress = (s['shopAddress'] ?? '').toString().trim();
      billNo = (s['billNo'] as num?)?.toInt() ?? 1000;
      final pl = s['partners'];
      if (pl is List && pl.isNotEmpty) {
        final newPartners = pl
            .map((e) => Partner.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        partners..clear()..addAll(newPartners);
      } else if (s['name1'] != null || s['name2'] != null) {
        final p1 = (s['pct1'] as num?)?.toDouble() ?? 50;
        partners
          ..clear()
          ..addAll([
            Partner(id: 'p1', name: (s['name1'] ?? 'Partner 1') as String, pct: p1),
            Partner(id: 'p2', name: (s['name2'] ?? 'Partner 2') as String, pct: 100 - p1),
          ]);
      }
    }
  }

  // ---- Backup ----
  Map<String, dynamic> fullMap() => {
        'app': 'apna_pizza_corner',
        'v': 5,
        'entries': entries.map((e) => e.toJson()).toList(),
        ..._dataMap(),
      };

  void _applyFull(Map<String, dynamic> m) {
    final newEntries = _list<HisabEntry>(m['entries'], HisabEntry.fromJson);
    _applyData(m);
    entries..clear()..addAll(newEntries);
    _fixUser();
  }

  String backupText() => jsonEncode(fullMap());

  void markBackup([String via = 'Backup liya']) {
    lastBackup = DateTime.now();
    log(via);
    commit();
  }

  String? restoreFrom(String text) {
    Map<String, dynamic> m;
    try {
      m = Map<String, dynamic>.from(jsonDecode(text.trim()) as Map);
    } catch (_) {
      return 'Ye sahi backup file/text nahi hai';
    }
    if (m['app'] != 'apna_pizza_corner' || m['entries'] is! List) {
      return 'Ye is app ka backup nahi lagta';
    }
    final before = jsonDecode(jsonEncode(fullMap())) as Map<String, dynamic>;
    try {
      _applyFull(m);
    } catch (_) {
      _applyFull(before);
      return 'Backup padh nahi paaye, purana data wapas rakha hai';
    }
        log('Backup se restore kiya');
    commit();
    unawaited(flushSave());
    return null;
  }

  // ---- Log ----
  void log(String text) {
    audit.insert(0, AuditLog(time: DateTime.now(), user: userName, text: text));
    if (audit.length > 300) audit.removeRange(300, audit.length);
  }

  String describe(HisabEntry e) =>
      '${typeLabel(e.type)} ${e.category} ${money(e.amount)}';

  // ---- Entries (Two-Way Khata + Salary Sync) ----
  void addEntry(HisabEntry e) {
    entries.add(e);
    log('Nayi entry: ${describe(e)}');
    commit();
  }

  void _adjustSalaryRef(HisabEntry e, double delta) {
    if (!e.ref.startsWith(kRefSalary) || delta == 0) return;
    final parts = e.ref.split('|');
    if (parts.length < 3) return;
    final i = staff.indexWhere((s) => s.id == parts[1]);
    if (i < 0) return;
    final s = staff[i];
    final v = (s.paid[parts[2]] ?? 0) + delta;
    if (v <= 0) {
      s.paid.remove(parts[2]);
    } else {
      s.paid[parts[2]] = v;
    }
  }

  void _syncKhataFromEntry(HisabEntry e) {
    if (!e.ref.startsWith(kRefKhata)) return;
    final tid = e.ref.substring(kRefKhata.length);
    final ti = txns.indexWhere((x) => x.id == tid);
    if (ti >= 0) {
      txns[ti] = txns[ti].copyWith(
        amount: e.amount,
        date: e.date,
        note: e.note.startsWith('Khata:') ? txns[ti].note : e.note,
      );
    }
  }

  void updateEntry(HisabEntry e) {
    final i = entries.indexWhere((x) => x.id == e.id);
    if (i < 0) return;
    final old = entries[i];
    entries[i] = e;
    _adjustSalaryRef(old, e.amount - old.amount);
    _syncKhataFromEntry(e);
    log('Edit: ${describe(old)} -> ${describe(e)}');
    commit();
  }

  (int, KhataTxn?) removeEntry(HisabEntry e) {
    final i = entries.indexWhere((x) => x.id == e.id);
    if (i < 0) return (-1, null);
    entries.removeAt(i);
    _adjustSalaryRef(e, -e.amount);
    KhataTxn? removedTxn;
    if (e.ref.startsWith(kRefKhata)) {
      final tid = e.ref.substring(kRefKhata.length);
      final ti = txns.indexWhere((x) => x.id == tid);
      if (ti >= 0) removedTxn = txns.removeAt(ti);
    }
    log('Delete: ${describe(e)}');
    commit();
    return (i, removedTxn);
  }

  void restoreEntry(int index, HisabEntry e, {KhataTxn? linkedTxn}) {
    entries.insert(math.min(index, entries.length), e);
    _adjustSalaryRef(e, e.amount);
    if (linkedTxn != null) txns.add(linkedTxn);
    log('Delete wapas liya: ${describe(e)}');
    commit();
  }

  Summary summaryFor(Iterable<HisabEntry> list) {
    final s = Summary();
    for (final e in list) {
      final isPartner = e.paidBy != kShop;
      switch (e.type) {
        case EntryType.income:
          s.income += e.amount;
          if (isPartner) s.of(e.paidBy).held += e.amount;
          break;
        case EntryType.expense:
          s.expense += e.amount;
          if (isPartner) s.of(e.paidBy).pocket += e.amount;
          break;
        case EntryType.drawing:
          if (isPartner) s.of(e.paidBy).draw += e.amount;
          break;
        case EntryType.capital:
          if (isPartner) {
            final a = s.of(e.paidBy);
            a.cap += e.amount;
            if (e.note.startsWith(kSettlePrefix)) a.held -= e.amount;
          }
          break;
                case EntryType.transfer:
        case EntryType.loan:
          break;
      }
    }
    return s;
  }

    // Ek entry se galla (cash + UPI total) kitna badla
  double gallaDelta(HisabEntry e) {
    switch (e.type) {
      case EntryType.income:
        return e.paidBy == kShop ? e.amount : 0;
      case EntryType.expense:
        return e.paidBy == kShop ? -e.amount : 0;
      case EntryType.drawing:
        return -e.amount;
      case EntryType.capital:
        return e.amount;
      case EntryType.transfer:
        return 0;
      case EntryType.loan:
        if (e.paidBy != kShop) return 0;
        return e.category == 'Cash Udhaar Liya' ? e.amount : -e.amount;
    }
  }

    // Ek entry se [cash, upi] kitna badla
  List<double> gallaSplit(HisabEntry e) {
    var cash = 0.0;
    var upi = 0.0;
    void add(double v) {
      if (e.paymentMode == PaymentMode.cash) {
        cash += v;
      } else {
        upi += v;
      }
    }

    switch (e.type) {
      case EntryType.income:
        if (e.paidBy == kShop) add(e.amount);
        break;
      case EntryType.expense:
        if (e.paidBy == kShop) add(-e.amount);
        break;
      case EntryType.drawing:
        add(-e.amount);
        break;
      case EntryType.capital:
        add(e.amount);
        break;
      case EntryType.loan:
        if (e.paidBy == kShop) {
          add(e.category == 'Cash Udhaar Liya' ? e.amount : -e.amount);
        }
        break;
      case EntryType.transfer:
        if (e.category == 'Cash -> UPI') {
          cash -= e.amount;
          upi += e.amount;
        } else {
          upi -= e.amount;
          cash += e.amount;
        }
        break;
    }
    return [cash, upi];
  }

  List<double> galla() {
    double cash = 0;
    double upi = 0;
    void add(PaymentMode m, double v) {
      if (m == PaymentMode.cash) {
        cash += v;
      } else {
        upi += v;
      }
    }

    for (final e in entries) {
      switch (e.type) {
        case EntryType.income:
          if (e.paidBy == kShop) add(e.paymentMode, e.amount);
          break;
        case EntryType.expense:
          if (e.paidBy == kShop) add(e.paymentMode, -e.amount);
          break;
        case EntryType.drawing:
          add(e.paymentMode, -e.amount);
          break;
        case EntryType.capital:
          add(e.paymentMode, e.amount);
          break;
                case EntryType.loan:
          if (e.paidBy == kShop) {
            add(e.paymentMode,
                e.category == 'Cash Udhaar Liya' ? e.amount : -e.amount);
          }
          break;
        case EntryType.transfer:
          if (e.category == 'Cash -> UPI') {
            cash -= e.amount;
            upi += e.amount;
          } else {
            upi -= e.amount;
            cash += e.amount;
          }
          break;
      }
    }
    return [cash, upi];
  }

  // ---- Khata ----
  void addParty(Party p) {
    parties.add(p);
    log('Nayi party: ${p.name}');
    commit();
  }

    void editParty(Party p, String name, bool isCustomer,
      {String? phone, String? note}) {
    log('Party edit: ${p.name} -> $name');
    p.name = name;
    p.isCustomer = isCustomer;
    if (phone != null) p.phone = phone;
    if (note != null) p.note = note;
    for (final t in txns.where((t) => t.partyId == p.id)) {
      final ei = entries.indexWhere((e) => e.ref == '$kRefKhata${t.id}');
      if (ei < 0) continue;
      final old = entries[ei];
      entries[ei] = khataEntry(p, t, old.paymentMode,
          id: old.id, by: old.createdBy);
    }
    commit();
  }

  void removeParty(String id) {
    final i = parties.indexWhere((p) => p.id == id);
    if (i < 0) return;
    final name = parties[i].name;
    final removedIds = txns.where((t) => t.partyId == id).map((t) => '$kRefKhata${t.id}').toSet();
    parties.removeAt(i);
    txns.removeWhere((t) => t.partyId == id);
    entries.removeWhere((e) => removedIds.contains(e.ref));
    log('Party hatayi: $name');
    commit();
  }

  void addTxn(KhataTxn t) {
    txns.add(t);
    final i = parties.indexWhere((p) => p.id == t.partyId);
    final name = i >= 0 ? parties[i].name : '';
    log('Khata $name: ${t.given ? '+' : '-'}${money(t.amount)}');
    commit();
  }

  HisabEntry? linkedEntryForTxn(String txnId) {
    final ref = '$kRefKhata$txnId';
    for (final e in entries) {
      if (e.ref == ref) return e;
    }
    return null;
  }


    HisabEntry khataEntry(Party party, KhataTxn t, PaymentMode mode,
      {String? id, String? by}) {
    final ref = '$kRefKhata${t.id}';
    if (t.given) {
      final cashOut = party.isCustomer;
      return HisabEntry(
        id: id ?? newId(),
        type: EntryType.loan,
        amount: t.amount,
        category: cashOut ? 'Cash Udhaar Diya' : 'Cash Udhaar Liya',
        note: 'Khata: ${party.name}',
        paymentMode: mode,
        paidBy: kShop,
        createdBy: by ?? userName,
        date: t.date,
        ref: ref,
      );
    }
    return HisabEntry(
      id: id ?? newId(),
      type: party.isCustomer ? EntryType.income : EntryType.expense,
      amount: t.amount,
      category: party.isCustomer ? 'Udhaar Vasooli' : 'Maal / Stock',
      note: 'Khata: ${party.name}',
      paymentMode: mode,
      paidBy: kShop,
      createdBy: by ?? userName,
      date: t.date,
      ref: ref,
    );
  }

  void updateTxn(KhataTxn t,
      {PaymentMode? mode, bool createLinked = false}) {
    final i = txns.indexWhere((x) => x.id == t.id);
    if (i < 0) return;
    txns[i] = t;
    final ref = '$kRefKhata${t.id}';
    final ei = entries.indexWhere((x) => x.ref == ref);
    final old = ei >= 0 ? entries[ei] : null;
    if (ei >= 0) entries.removeAt(ei);
    final pi = parties.indexWhere((p) => p.id == t.partyId);
    if (createLinked && pi >= 0) {
      entries.add(khataEntry(
        parties[pi],
        t,
        mode ?? old?.paymentMode ?? PaymentMode.cash,
        id: old?.id,
        by: old?.createdBy,
      ));
    }
    log('Khata edit: ${money(t.amount)}');
    commit();
  }

  void removeTxn(String id) {
    final i = txns.indexWhere((t) => t.id == id);
    if (i < 0) return;
    final t = txns[i];
    txns.removeAt(i);
    entries.removeWhere((x) => x.ref == '$kRefKhata$id');
    log('Khata entry hatayi: ${money(t.amount)}');
    commit();
  }

  double balanceOf(String partyId) {
    var b = 0.0;
    for (final t in txns) {
      if (t.partyId == partyId) b += t.given ? t.amount : -t.amount;
    }
    return b;
  }

  double totalReceivable() {
    var s = 0.0;
    for (final p in parties) {
      final b = balanceOf(p.id);
      if (p.isCustomer && b > 0) s += b;
      if (!p.isCustomer && b < 0) s += -b; // Supplier ko advance diya
    }
    return s;
  }

  double totalPayable() {
    var s = 0.0;
    for (final p in parties) {
      final b = balanceOf(p.id);
      if (!p.isCustomer && b > 0) s += b;
      if (p.isCustomer && b < 0) s += -b; // Customer ka advance jama hai
    }
    return s;
  }

  // ---- Menu / Stock ----
  void upsertMenu(MenuDish d) {
    final i = menu.indexWhere((x) => x.id == d.id);
    if (i >= 0) {
      menu[i] = d;
    } else {
      menu.add(d);
    }
    commit();
  }

  void removeMenu(String id) {
    menu.removeWhere((x) => x.id == id);
    commit();
  }

  List<StockItem> get lowStock => stock.where((s) => s.low).toList();

  void upsertStock(StockItem s) {
    final i = stock.indexWhere((x) => x.id == s.id);
    if (i >= 0) {
      stock[i] = s;
    } else {
      stock.add(s);
    }
    commit();
  }

  void removeStock(String id) {
    stock.removeWhere((x) => x.id == id);
    commit();
  }

  void adjustStock(String id, double delta) {
    final i = stock.indexWhere((x) => x.id == id);
    if (i < 0) return;
    stock[i].qty = math.max(0.0, stock[i].qty + delta);
    commit();
  }

  // ---- Staff ----
  void upsertStaff(Staff s) {
    final i = staff.indexWhere((x) => x.id == s.id);
    if (i >= 0) {
      staff[i] = s;
    } else {
      staff.add(s);
    }
    commit();
  }

  void removeStaff(String id) {
    staff.removeWhere((x) => x.id == id);
    attendance.remove(id);
    commit();
  }

  void setAttendance(String staffId, DateTime d, int? status) {
    final m = attendance.putIfAbsent(staffId, () => <String, int>{});
    if (status == null) {
      m.remove(dateKey(d));
    } else {
      m[dateKey(d)] = status;
    }
    commit();
  }

  StaffMonth staffMonth(Staff s, DateTime d) {
    final prefix = monthKey(d);
    final att = attendance[s.id] ?? <String, int>{};
    var absent = 0;
    var half = 0;
    att.forEach((k, v) {
      if (k.startsWith(prefix)) {
        if (v == 0) {
          absent++;
        } else if (v == 1) {
          half++;
        }
      }
    });
    final daysInMonth = DateTime(d.year, d.month + 1, 0).day;
    final deduction = s.salary / daysInMonth * (absent + half * 0.5);
    final earned = math.max(0.0, s.salary - deduction);
    final paid = s.paid[prefix] ?? 0.0;
    return StaffMonth(absent, half, deduction, earned, paid);
  }

  void paySalary(Staff s, double amount, PaymentMode mode, DateTime forMonth) {
        final key = monthKey(forMonth);
    s.paid[key] = (s.paid[key] ?? 0) + amount;
    final nowT = DateTime.now();
    final entryDate = (forMonth.year == nowT.year && forMonth.month == nowT.month)
        ? nowT
        : DateTime(forMonth.year, forMonth.month + 1, 0, 12, 0);
    entries.add(HisabEntry(
      id: newId(),
      type: EntryType.expense,
      amount: amount,
      category: 'Salary',
      note: 'Salary: ${s.name} (${monthLabel(forMonth)})',
      paymentMode: mode,
      paidBy: kShop,
            createdBy: userName,
      date: entryDate,
      ref: '$kRefSalary${s.id}|$key',
    ));
    log('Salary di: ${s.name} ${money(amount)}');
    commit();
  }

  void setSalaryPaid(Staff s, DateTime forMonth, double amount) {
    final key = monthKey(forMonth);
    if (amount <= 0) {
      s.paid.remove(key);
    } else {
      s.paid[key] = amount;
    }
    log('Salary paid edit: ${s.name} ${monthLabel(forMonth)} ${money(amount)}');
    commit();
  }

  // ---- Recurring ----
  void addRecurring(Recurring r) {
    recurring.add(r);
    log('Recurring kharcha: ${r.category} ${money(r.amount)}');
    commit();
  }

  void updateRecurring(Recurring r) {
    final i = recurring.indexWhere((x) => x.id == r.id);
    if (i < 0) return;
    recurring[i] = r;
    log('Recurring edit: ${r.category} ${money(r.amount)}');
    commit();
  }

  void removeRecurring(String id) {
    recurring.removeWhere((r) => r.id == id);
    commit();
  }

    int applyRecurring({bool commitChanges = true}) {
    final now = DateTime.now();
    final nowIdx = monthIndex(now);
    var added = 0;
    for (final r in recurring) {
      if (r.lastIdx > nowIdx) r.lastIdx = nowIdx - 1;
      for (var m = r.lastIdx + 1; m <= nowIdx; m++) {
        final y = m ~/ 12;
        final mo = m % 12 + 1;
        final d = DateTime(y, mo, math.min(r.day, 28), 9, 0);
        if (d.isAfter(now)) break;
        final exists = entries.any((e) =>
            e.createdBy == 'Auto' &&
            e.category == r.category &&
            e.amount == r.amount &&
            e.paidBy == r.paidBy &&
            monthIndex(e.date) == m);
        if (!exists) {
          entries.add(HisabEntry(
            id: newId(),
            type: EntryType.expense,
            amount: r.amount,
            category: r.category,
            note: r.note.isEmpty ? 'Auto (har mahine)' : '${r.note} (auto)',
            paymentMode: r.mode,
            paidBy: r.paidBy,
            createdBy: 'Auto',
            date: d,
          ));
          added++;
        }
        r.lastIdx = m;
      }
    }
    if (added > 0) {
      log('Recurring kharcha auto-add hue: $added');
      if (commitChanges) commit();
    }
    return added;
  }

  // ---- Day close ----
  void addClose(DayClose c) {
    closes.insert(0, c);
    log('Din close: difference ${money(c.diff)}');
    commit();
  }

  void updateClose(DayClose c) {
    final i = closes.indexWhere((x) => x.id == c.id);
    if (i < 0) return;
    closes[i] = c;
    log('Din close edit: difference ${money(c.diff)}');
    commit();
  }

  void removeClose(String id) {
    closes.removeWhere((x) => x.id == id);
    log('Din close hataya');
    commit();
  }

   // ---- Settlement history ----
  void addSettle(SettleRecord r) {
    settles.insert(0, r);
    log('Settlement: ${r.period}');
    commit();
  }

  void removeSettle(String id) {
    settles.removeWhere((r) => r.id == id);
    entries.removeWhere((e) => e.ref == '$kRefSettle$id');
    log('Settlement hataya');
    commit();
  }

  // ---- Settings ----
  void setShopName(String v) {
    shopName = v;
    commit();
  }

  void setUpiId(String v) {
    upiId = v.trim();
    commit();
  }

  void setShopPhone(String v) {
    shopPhone = v.trim();
    commit();
  }

  void setShopAddress(String v) {
    shopAddress = v.trim();
    commit();
  }

  int nextBillNo() {
    billNo++;
    commit();
    return billNo;
  }

  void setUser(String id) {
    userId = id;
    commit();
  }

  void setTheme(int i) {
    themeIdx = i;
    commit();
  }

  void setBioEnabled(bool v) {
    bioEnabled = v;
    commit();
    unawaited(flushSave());
  }

  void clearTransactions() {
    entries.clear();
    parties.clear();
    txns.clear();
    closes.clear();
        settles.clear();
    for (final s in staff) {
      s.paid.clear();
    }
    log('Saari entries aur khata hataye gaye');
    commit();
  }

  void resetEverything() {
    entries.clear();
    parties.clear();
    txns.clear();
    menu.clear();
    stock.clear();
    staff.clear();
    attendance.clear();
    recurring.clear();
    closes.clear();
        audit.clear();
    settles.clear();
    customCats.clear();
    shopName = 'Munim';
    upiId = '';
    shopPhone = '';
    shopAddress = '';
    billNo = 1000;
    bioEnabled = true;
    pinFails = 0;
    lockUntil = null;
    onboarded = false;
    partners
      ..clear()
      ..addAll([
        Partner(id: 'p1', name: 'Owner', pct: 100),
      ]);
    userId = 'p1';
    pinHash = '';
    recoveryHash = '';
    commit();
  }

  void completeOnboarding({
    required String name,
    required bool partnership,
    List<String> partnerNames = const [],
  }) {
    shopName = name.trim().isEmpty ? 'Munim' : name.trim();
    partners.clear();
    if (!partnership) {
      partners.add(Partner(id: 'p1', name: 'Owner', pct: 100));
    } else {
      final clean = <String>[];
      for (var i = 0; i < partnerNames.length; i++) {
        final n = partnerNames[i].trim();
        clean.add(n.isEmpty ? 'Partner ${i + 1}' : n);
      }
      if (clean.length < 2) {
        while (clean.length < 2) {
          clean.add('Partner ${clean.length + 1}');
        }
      }
      final shares = Store.equalShares(clean.length);
      for (var i = 0; i < clean.length; i++) {
        partners.add(
          Partner(id: 'p${i + 1}', name: clean[i], pct: shares[i]),
        );
      }
    }
    userId = 'p1';
    onboarded = true;
    commit();
    unawaited(flushSave());
  }
}

// ===========================================================================
// 7. APP ROOT
// ===========================================================================
class PizzaApp extends StatefulWidget {
  const PizzaApp({super.key});

  @override
  State<PizzaApp> createState() => _PizzaAppState();
}

class _PizzaAppState extends State<PizzaApp> with WidgetsBindingObserver {
  final Store store = Store();
  final LendingStore lend = LendingStore();
  bool _locked = true;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    store.load();
    store.load().then((_) => store.initCloudSync());
    lend.load();
    AutoBackupService.instance.attach(() {
      if (!store.loaded) {
        return const AutoBackupPayload(
          shopData: {},
          lendingData: {},
          photoNames: [],
        );
      }
      return AutoBackupPayload(
        shopData: store.fullMap(),
        lendingData: lend.toMap(),
        photoNames: {
          for (final c in lend.collaterals) ...c.itemPhotos,
          for (final c in lend.collaterals) ...c.docPhotos,
          for (final e in store.entries)
            if (e.photo.isNotEmpty) e.photo,
        }.toList(),
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    store.dispose();
    lend.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      store.flushSave();
      lend.flushSave();
      unawaited(AutoBackupService.instance.flushIfDirty());
      _pausedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      if (store.loaded) store.applyRecurring();
      final t = _pausedAt;
      _pausedAt = null;
      if (t != null &&
          store.hasPin &&
          DateTime.now().difference(t).inSeconds > 30) {
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() => _locked = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
        return ListenableBuilder(
      listenable: Listenable.merge([store, lend]),
      builder: (context, _) {
        return MaterialApp(
          title: store.shopName,
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: store.themeMode,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            final scale =
                (mq.textScaler.scale(1.0) * 1.12).clamp(1.0, 1.35).toDouble();
            return MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(scale)),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (child != null) child,
                  if (store.loaded && store.hasPin && _locked)
                    Positioned.fill(
                      child: LockScreen(
                        store: store,
                        onUnlock: () => setState(() => _locked = false),
                      ),
                    ),
                ],
              ),
            );
          },
                    home: AppHome(store: store, lend: lend),
        );
      },
    );
  }
}

class AppHome extends StatefulWidget {
  final Store store;
  final LendingStore lend;
  const AppHome({super.key, required this.store, required this.lend});

  @override
  State<AppHome> createState() => _AppHomeState();
}

class _AppHomeState extends State<AppHome> {
  bool _skippedLogin = false;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.store, widget.lend]),
      builder: (context, _) {
        if (!widget.store.loaded || !widget.lend.loaded) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        if (SupabaseConfig.isReady &&
            !AuthService.instance.isLoggedIn &&
            !_skippedLogin) {
          return LoginPage(
            onSkipOffline: () => setState(() => _skippedLogin = true),
            onLoginSuccess: () => setState(() {}),
          );
        }
        if (!widget.store.onboarded) {
          return OnboardingPage(store: widget.store, lend: widget.lend);
        }
        if (widget.lend.module == AppModule.lending) {
          return LendingShell(lend: widget.lend, shop: widget.store);
        }
        return HomeShell(store: widget.store, lend: widget.lend);
      },
    );
  }
}

// ===========================================================================
// 8. LOCK SCREEN (Cooldown + Recovery Code + Biometric)
// ===========================================================================
class LockScreen extends StatefulWidget {
  final Store store;
  final VoidCallback onUnlock;
  const LockScreen({super.key, required this.store, required this.onUnlock});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String _pin = '';
  String _msg = '';
  int _cooldown = 0;
  Timer? _timer;
  bool _recoverMode = false;
  bool _canBio = false;
  final TextEditingController _recC = TextEditingController();

  @override
  void dispose() {
    _timer?.cancel();
    _recC.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _cooldown = widget.store.lockSecondsLeft;
    if (_cooldown > 0) _runTimer();
    _initBio();
  }

  Future<void> _initBio() async {
    final ok = widget.store.bioEnabled && await BiometricAuth.canUse();
    if (!mounted) return;
    setState(() => _canBio = ok);
    if (ok && _cooldown <= 0) {
      await Future.delayed(const Duration(milliseconds: 250));
      if (mounted && !_recoverMode) _tryBio();
    }
  }

  Future<void> _tryBio() async {
    if (!_canBio || _cooldown > 0) return;
    final ok = await BiometricAuth.unlock();
    if (ok && mounted) widget.onUnlock();
  }

  void _runTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      final left = widget.store.lockSecondsLeft;
      setState(() {
        _cooldown = left;
        if (left <= 0) {
          t.cancel();
          _msg = '';
        }
      });
    });
  }

  void _tap(String d) {
    if (_cooldown > 0 || _pin.length >= 4) return;
    setState(() {
      _pin += d;
      _msg = '';
    });
    if (_pin.length == 4) _check();
  }

  void _back() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _check() {
    if (widget.store.tryPin(_pin)) {
      widget.onUnlock();
      return;
    }
    HapticFeedback.heavyImpact();
    final left = widget.store.lockSecondsLeft;
    setState(() {
      _pin = '';
      _cooldown = left;
      _msg = left > 0
          ? 'Bahut galat koshish'
          : 'Galat PIN (${widget.store.pinFails}/5)';
    });
    if (left > 0) _runTimer();
  }

  Widget _key(String label, {VoidCallback? onTap, IconData? icon}) {
    return SizedBox(
      width: 68,
      height: 68,
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          shape: const CircleBorder(),
          side: const BorderSide(color: Colors.white30),
        ),
        onPressed: _cooldown > 0 ? null : (onTap ?? () => _tap(label)),
        child: icon != null
            ? Icon(icon, size: 24)
            : Text(label, style: const TextStyle(fontSize: 24)),
      ),
    );
  }

  Widget _row(List<Widget> children) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: 16),
              children[i],
            ],
          ],
        ),
      );

  Widget _recoveryPanel() {
    final hasRec = widget.store.hasRecovery;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.key_rounded, color: Colors.white, size: 48),
        const SizedBox(height: 12),
        Text(
          hasRec
              ? 'PIN set karte waqt jo Recovery Code mila tha (jaise APC-123456), wo daalein.\nData safe rahega aur PIN hat jayega.'
              : 'Purane PIN par Recovery Code nahi tha.\nReset karne ke liye neeche RESET likhein (saara data hat jayega).',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 13),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _recC,
          textCapitalization: TextCapitalization.characters,
          style: const TextStyle(color: Colors.white, fontSize: 15),
          decoration: InputDecoration(
            hintText: hasRec ? 'APC-XXXXXX' : 'RESET',
            hintStyle: const TextStyle(color: Colors.white54),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.white54),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.white),
            ),
          ),
        ),
        if (_msg.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(_msg, style: const TextStyle(color: Colors.amberAccent, fontSize: 12)),
        ],
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: kPrimary,
            minimumSize: const Size(200, 44),
          ),
          onPressed: () {
            if (hasRec) {
              if (widget.store.checkRecovery(_recC.text)) {
                widget.store.removePin();
                widget.onUnlock();
              } else {
                setState(() => _msg = 'Galat Recovery Code');
              }
            } else {
              if (_recC.text.trim().toUpperCase() == 'RESET') {
                widget.store.resetEverything();
                widget.onUnlock();
              } else {
                setState(() => _msg = 'Sahi shabd RESET likhein');
              }
            }
          },
          child: Text(hasRec ? 'Unlock & PIN Hatao' : 'App Reset Karo'),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          onPressed: () => setState(() {
            _recoverMode = false;
            _msg = '';
            _recC.clear();
          }),
          child: const Text('Wapas jao'),
        ),
      ],
    );
  }

  Widget _pinPad() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('📒', style: TextStyle(fontSize: 42)),
        const SizedBox(height: 8),
        Text(
          widget.store.shopName,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _cooldown > 0 ? '$_cooldown sec baad try karein' : 'PIN daalein',
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(4, (i) {
            final filled = i < _pin.length;
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 8),
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: filled ? Colors.white : Colors.transparent,
                border: Border.all(color: Colors.white, width: 2),
              ),
            );
          }),
        ),
        SizedBox(
          height: 28,
          child: Center(
            child: Text(
              _msg,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        _row([_key('1'), _key('2'), _key('3')]),
        _row([_key('4'), _key('5'), _key('6')]),
        _row([_key('7'), _key('8'), _key('9')]),
        _row([
          _canBio
              ? _key('', onTap: _tryBio, icon: Icons.fingerprint_rounded)
              : const SizedBox(width: 68, height: 68),
          _key('0'),
          _key('', onTap: _back, icon: Icons.backspace_outlined),
        ]),
        if (_canBio) ...[
          const SizedBox(height: 6),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: _cooldown > 0 ? null : _tryBio,
            icon: const Icon(Icons.fingerprint_rounded, size: 18),
            label: const Text(
              'Fingerprint se kholein',
              style: TextStyle(fontSize: 13),
            ),
          ),
        ],
        const SizedBox(height: 4),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Colors.white70),
          onPressed: () => setState(() {
            _recoverMode = true;
            _msg = '';
          }),
          child: const Text('PIN bhool gaye?', style: TextStyle(fontSize: 13)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [kPrimary, kPrimaryDark],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: _recoverMode ? _recoveryPanel() : _pinPad(),
            ),
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// 9. GENERIC DIALOGS
// ===========================================================================
class FieldSpec {
  final String label;
  final String initial;
  final bool number;
  const FieldSpec(this.label, {this.initial = '', this.number = false});
}

class _MultiDialog extends StatefulWidget {
  final String title;
  final List<FieldSpec> fields;
  final String okLabel;
  const _MultiDialog({
    required this.title,
    required this.fields,
    required this.okLabel,
  });

  @override
  State<_MultiDialog> createState() => _MultiDialogState();
}

class _MultiDialogState extends State<_MultiDialog> {
  late final List<TextEditingController> cs = widget.fields
      .map((f) => TextEditingController(text: f.initial))
      .toList();

  @override
  void dispose() {
    for (final c in cs) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() =>
      Navigator.pop(context, cs.map((c) => c.text.trim()).toList());

  @override
  Widget build(BuildContext context) {
    final last = widget.fields.length - 1;
    return SheetFrame(
      title: widget.title,
      children: [
        for (var i = 0; i <= last; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
            child: TextField(
              controller: cs[i],
              autofocus: i == 0,
              style: const TextStyle(fontSize: 14),
              keyboardType: widget.fields[i].number
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : TextInputType.text,
              textInputAction:
                  i == last ? TextInputAction.done : TextInputAction.next,
              onSubmitted: i == last ? (_) => _submit() : null,
              decoration:
                  appInput(context, widget.fields[i].label, filled: true),
            ),
          ),
        const SizedBox(height: 16),
        bigButton(widget.okLabel, kPrimary, _submit),
      ],
    );
  }
}

Future<List<String>?> multiPrompt(
  BuildContext context,
  String title,
  List<FieldSpec> fields, {
  String okLabel = 'Save',
}) {
  return showAppSheet<List<String>>(
    context,
    (_) => _MultiDialog(title: title, fields: fields, okLabel: okLabel),
  );
}

class _PromptDialog extends StatefulWidget {
  final String title;
  final String label;
  final String initial;
  final bool pin;
  const _PromptDialog({
    required this.title,
    required this.label,
    required this.initial,
    required this.pin,
  });

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  late final TextEditingController c =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      content: TextField(
        controller: c,
        autofocus: true,
        obscureText: widget.pin,
        maxLength: widget.pin ? 4 : null,
        style: const TextStyle(fontSize: 14),
        keyboardType: widget.pin ? TextInputType.number : TextInputType.text,
        inputFormatters:
            widget.pin ? [FilteringTextInputFormatter.digitsOnly] : null,
        decoration: appInput(context, widget.label),
        onSubmitted: (_) => Navigator.pop(context, c.text.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, c.text.trim()),
          child: const Text('OK'),
        ),
      ],
    );
  }
}

Future<String?> promptText(
  BuildContext context,
  String title, {
  String label = '',
  String initial = '',
  bool pin = false,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _PromptDialog(
      title: title,
      label: label.isEmpty ? title : label,
      initial: initial,
      pin: pin,
    ),
  );
}

Future<bool> confirmDialog(
  BuildContext context,
  String title,
  String message, {
  String yes = 'Haan',
  bool danger = true,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      content: Text(message, style: const TextStyle(fontSize: 13)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Nahi'),
        ),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: kCoral) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return r ?? false;
}

// ===========================================================================
// 10. ENTRY SHEET (Type Edit + Custom Category Rename/Delete)
// ===========================================================================
void showEntrySheet(
  BuildContext context,
  Store store,
  EntryType type, {
  HisabEntry? existing,
}) {
  showAppSheet<void>(
    context,
    (_) => EntrySheet(store: store, type: type, existing: existing),
  );
}

class EntrySheet extends StatefulWidget {
  final Store store;
  final EntryType type;
  final HisabEntry? existing;
  const EntrySheet({
    super.key,
    required this.store,
    required this.type,
    this.existing,
  });

  @override
  State<EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<EntrySheet> {
  late EntryType _type;
  late final TextEditingController amountC;
  late final TextEditingController noteC;
  final TextEditingController commC = TextEditingController();
  final TextEditingController otherCatC = TextEditingController();
  late PaymentMode mode;
  late String person;
  late DateTime date;
  late String category;
  late List<String> cats;
  String itemName = '';
  int qty = 1;
  String billPhoto = '';

  Store get store => widget.store;
  bool get isEdit => widget.existing != null;
  bool get _isOther => category == 'Other Income' || category == 'Other';
  bool get _isAggregator =>
      _type == EntryType.income &&
      (category == 'Zomato Sale' || category == 'Swiggy Sale');

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _type = ex?.type ?? widget.type;
    amountC =
        TextEditingController(text: ex != null ? plainAmount(ex.amount) : '');
    noteC = TextEditingController(text: ex?.note ?? '');
    mode = ex?.paymentMode ?? PaymentMode.cash;
    person = ex?.paidBy ??
        ((_type == EntryType.drawing || _type == EntryType.capital)
            ? store.userId
            : kShop);
    date = ex?.date ?? DateTime.now();
    cats = store.catsFor(_type);

    if (ex != null && !cats.contains(ex.category)) {
      final otherKey = cats.firstWhere(
        (c) => c == 'Other Income' || c == 'Other',
        orElse: () => cats.first,
      );
      if (otherKey == 'Other Income' || otherKey == 'Other') {
        category = otherKey;
        otherCatC.text = ex.category;
      } else {
        cats.add(ex.category);
        category = ex.category;
      }
    } else {
      category = ex?.category ?? cats.first;
    }

    if (ex != null && ex.item.isNotEmpty) {
      itemName = ex.item;
      qty = math.max(1, math.min(999, ex.qty.round()));
    }
    if (ex != null && ex.photo.isNotEmpty) {
      billPhoto = ex.photo;
    }
  }

  Future<void> _pickBillPhoto() async {
    final cam = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Camera se Bill khichein'),
              onTap: () => Navigator.pop(ctx, true),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Gallery se chunein'),
              onTap: () => Navigator.pop(ctx, false),
            ),
          ],
        ),
      ),
    );
    if (cam == null) return;
    try {
      final n = await pickAndSavePhoto(camera: cam);
      if (n != null && mounted) setState(() => billPhoto = n);
    } catch (e) {
      if (mounted) snack(context, 'Photo nahi mil payi: $e');
    }
  }

  @override
  void dispose() {
    amountC.dispose();
    noteC.dispose();
    commC.dispose();
    otherCatC.dispose();
    super.dispose();
  }

  void _changeType(EntryType newType) {
    if (newType == _type) return;
    setState(() {
      _type = newType;
      cats = store.catsFor(_type);
      category = cats.first;
      if ((_type == EntryType.drawing || _type == EntryType.capital) &&
          person == kShop) {
        person = store.userId;
      }
    });
  }

  MenuDish? _dish(String name) {
    for (final d in store.menu) {
      if (d.name == name) return d;
    }
    return null;
  }

  void _applyItemAmount() {
    final d = _dish(itemName);
    if (d != null) amountC.text = plainAmount(d.price * qty);
  }

  Future<void> _addCat() async {
    final v = await promptText(context, 'Nayi category', label: 'Naam');
    if (v == null || v.isEmpty) return;
    store.addCategory(_type, v);
    if (!mounted) return;
    setState(() {
      cats = store.catsFor(_type);
      category = cats.contains(v) ? v : category;
    });
  }

  Future<void> _manageCat(String c) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text('"$c" ka naam badlein'),
              onTap: () => Navigator.pop(ctx, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: kCoral),
              title: Text('"$c" hatayein',
                  style: const TextStyle(color: kCoral)),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'rename') {
      final nv =
          await promptText(context, 'Category naam badlein', initial: c);
      if (nv == null || nv.isEmpty || nv == c) return;
      store.renameCategory(_type, c, nv);
      if (!mounted) return;
      setState(() {
        cats = store.catsFor(_type);
        if (category == c) category = nv;
      });
    } else if (action == 'delete') {
      final ok = await confirmDialog(context, 'Category hatayein?',
          '$c list se hat jayegi. Purani entries safe rahengi.');
      if (!ok || !mounted) return;
      store.removeCategory(_type, c);
      setState(() {
        cats = store.catsFor(_type);
        if (category == c) category = cats.first;
      });
    }
  }

  void _save() {
    final amount = parseAmount(amountC.text);
    if (amount == null || amount <= 0) {
      snack(context, 'Sahi amount daalein');
      return;
    }

    String finalCategory = category;
    if (_isOther) {
      final custom = otherCatC.text.trim();
      if (custom.isEmpty) {
        snack(context, 'Batayein ki Other mein kya tha');
        return;
      }
      finalCategory = custom;
    }

    final hasItem = _type == EntryType.income && itemName.isNotEmpty;
    final entry = HisabEntry(
      id: widget.existing?.id ?? newId(),
      type: _type,
      amount: amount,
      category: finalCategory,
      note: noteC.text.trim(),
      paymentMode: mode,
      paidBy: person,
      createdBy: widget.existing?.createdBy ?? store.userName,
      date: date,
      item: hasItem ? itemName : '',
      qty: hasItem ? qty.toDouble() : 0,
      ref: widget.existing?.ref ?? '',
      photo: billPhoto,
    );
    if (isEdit) {
      store.updateEntry(entry);
    } else {
      store.addEntry(entry);
      final comm = parseAmount(commC.text) ?? 0;
      if (_isAggregator && comm > 0) {
        store.addEntry(HisabEntry(
          id: newId(),
          type: EntryType.expense,
          amount: (amount * comm).round() / 100,
          category: 'Platform Commission',
          note: '$finalCategory commission ${plainAmount(comm)}%',
          paymentMode: mode,
          paidBy: kShop,
          createdBy: store.userName,
          date: date,
        ));
      }
    }
    Navigator.pop(context);
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      );

  @override
  Widget build(BuildContext context) {
    final t = _type;
    final color = typeColor(t);
   final moneyOut = t == EntryType.drawing || t == EntryType.capital;

    final activeName =
        (widget.existing?.createdBy ?? store.userName).trim().toLowerCase();
    final activeFirst = activeName.split(' ').first;
    String? myPartnerId;
    for (final p in store.partners) {
      final pn = store.personName(p.id).trim().toLowerCase();
      if (pn == activeName || pn.split(' ').first == activeFirst) {
        myPartnerId = p.id;
        break;
      }
    }

    if (!isEdit && myPartnerId != null) {
      if (moneyOut || person != kShop) {
        person = myPartnerId;
      }
    }

    final allowed = <String>[
      if (!moneyOut) kShop,
      if (myPartnerId != null) myPartnerId,
    ];
    if (isEdit && !allowed.contains(person)) allowed.add(person);

    final personQuestion = t == EntryType.drawing
        ? 'Kisne Nikaala?'
        : t == EntryType.capital
            ? 'Kisne Poonji Lagayi?'
            : t == EntryType.expense
                ? 'Kharcha kahan se hua?'
                : 'Paisa kahan aaya?';

    final dishNames = store.menu.map((d) => d.name).toList();
    if (itemName.isNotEmpty && !dishNames.contains(itemName)) {
      dishNames.add(itemName);
    }

    final canAddCat = t != EntryType.transfer;

    return SheetFrame(
      title: '${isEdit ? 'Edit: ' : ''}${typeLabel(t)}',
      color: color,
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          'By: ${(widget.existing?.createdBy ?? store.userName).split(' ').first}',
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w600, color: color),
        ),
      ),
      children: [
        if (isEdit) ...[
          _label('Entry Type'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
                        children: EntryType.values
                .where((et) => et != EntryType.loan || _type == EntryType.loan)
                .map((et) => pillChip(
                      context: context,
                      label: typeLabel(et),
                      selected: _type == et,
                      onTap: () => _changeType(et),
                    ))
                .toList(),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: amountC,
          autofocus: !isEdit,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: numStyle(20, color),
          decoration: appInput(context, 'Amount (₹)',
              prefix: const Icon(Icons.currency_rupee, size: 20)),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [100, 500, 1000, 2000, 5000]
              .map((amt) => pillChip(
                    context: context,
                    label: '₹$amt',
                    selected: false,
                    onTap: () => amountC.text = amt.toString(),
                  ))
              .toList(),
        ),
        const SizedBox(height: 14),
        _label(canAddCat
            ? 'Category (long-press se rename/delete)'
            : 'Category'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ...cats.map((c) {
              final chip = pillChip(
                context: context,
                label: c,
                icon: kCategoryIcons[c],
                selected: category == c,
                onTap: () => setState(() => category = c),
              );
              if (!store.isCustomCat(t, c)) return chip;
              return GestureDetector(
                onLongPress: () => _manageCat(c),
                child: chip,
              );
            }),
            if (canAddCat)
              pillChip(
                context: context,
                label: '+ Nayi',
                icon: Icons.add,
                selected: false,
                onTap: _addCat,
              ),
          ],
        ),
        if (_isOther) ...[
          const SizedBox(height: 10),
          TextField(
            controller: otherCatC,
            autofocus: true,
            style: const TextStyle(fontSize: 13),
            decoration: appInput(
              context,
              t == EntryType.income
                  ? 'Other Income mein kya tha?'
                  : 'Other Kharcha kis cheez ka hai?',
              hint: t == EntryType.income
                  ? 'Jaise: Party Order, Scrap Sale...'
                  : 'Jaise: Gas Cylinder, Repair...',
            ),
          ),
        ],
        if (t == EntryType.income && dishNames.isNotEmpty) ...[
          const SizedBox(height: 14),
          _label('Item bikri (optional)'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: dishNames.map((n) {
              final d = _dish(n);
              final sel = itemName == n;
              return pillChip(
                context: context,
                label: d == null ? n : '$n ₹${plainAmount(d.price)}',
                selected: sel,
                onTap: () {
                  setState(() {
                    if (!sel) {
                      itemName = n;
                      qty = 1;
                      _applyItemAmount();
                    } else {
                      itemName = '';
                    }
                  });
                },
              );
            }).toList(),
          ),
          if (itemName.isNotEmpty)
            Row(
              children: [
                const Text('Quantity:', style: TextStyle(fontSize: 13)),
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline, size: 20),
                  onPressed: qty > 1
                      ? () => setState(() {
                            qty--;
                            _applyItemAmount();
                          })
                      : null,
                ),
                Text('$qty', style: numStyle(16, color)),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline, size: 20),
                  onPressed: () => setState(() {
                    qty++;
                    _applyItemAmount();
                  }),
                ),
              ],
            ),
        ],
        if (t != EntryType.transfer) ...[
          const SizedBox(height: 14),
          if (moneyOut) ...[
            _label(personQuestion),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: color.withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_rounded, size: 15, color: color),
                  const SizedBox(width: 6),
                  Text(
                    store.personName(person),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            _label(personQuestion),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: allowed
                  .map((p) => pillChip(
                        context: context,
                        label: store.personName(p),
                        selected: person == p,
                        onTap: () => setState(() => person = p),
                      ))
                  .toList(),
            ),
          ],
          const SizedBox(height: 14),
          _label('Payment Mode'),
          cashUpiRow(context, mode, (m) => setState(() => mode = m)),
        ],
        if (_isAggregator && !isEdit) ...[
          const SizedBox(height: 12),
          TextField(
            controller: commC,
            style: const TextStyle(fontSize: 13),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: appInput(context, 'Platform commission % (optional)'),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_today, size: 15),
              label:
                  Text(formatDate(date), style: const TextStyle(fontSize: 12)),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 1)),
                );
                if (picked != null) {
                  setState(() {
                    date = DateTime(picked.year, picked.month, picked.day,
                        date.hour, date.minute);
                  });
                }
              },
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: noteC,
                style: const TextStyle(fontSize: 13),
                decoration: appInput(context, 'Note (Optional)'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (t != EntryType.transfer) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              if (billPhoto.isNotEmpty) ...[
                LendPhoto(
                  name: billPhoto,
                  size: 46,
                  onRemove: () => setState(() => billPhoto = ''),
                ),
                const SizedBox(width: 10),
              ],
              OutlinedButton.icon(
                icon: const Icon(Icons.receipt_long_outlined, size: 17),
                label: Text(
                  billPhoto.isEmpty ? 'Bill Photo (Optional)' : 'Photo Badlein',
                  style: const TextStyle(fontSize: 12),
                ),
                onPressed: _pickBillPhoto,
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        bigButton(isEdit ? 'Update Entry' : 'Save Entry', color, _save,
            height: 48),
      ],
    );
  }
}
// ===========================================================================
// 11. DASHBOARD WIDGETS (Overflow Fixes Included)
// ===========================================================================
class HeroCard extends StatelessWidget {
  final Summary s;
  final String periodName;
  const HeroCard({super.key, required this.s, required this.periodName});

  Widget _pill(IconData icon, Color iconColor, String text) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(icon, size: 13, color: iconColor),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isProfit = s.net >= 0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
                    colors: isProfit
              ? const [Color(0xFF2E8B57), Color(0xFF1F6B42)]
              : const [Color(0xFF991B1B), Color(0xFF7F1D1D)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('📒', style: TextStyle(fontSize: 13)),
              Expanded(
                child: Text(
                  '$periodName ka ${isProfit ? 'Net Profit' : 'Net Loss'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: s.net, end: s.net),
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(money(v), style: numStyle(28, Colors.white)),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _pill(Icons.arrow_downward_rounded, const Color(0xFF86EFAC),
                  'Aaya: ${money(s.income)}'),
              const SizedBox(width: 8),
              _pill(Icons.arrow_upward_rounded, const Color(0xFFFCA5A5),
                  'Kharcha: ${money(s.expense)}'),
            ],
          ),
        ],
      ),
    );
  }
}

class QuickActions extends StatelessWidget {
  final Store store;
  final VoidCallback onSettle;
  const QuickActions({super.key, required this.store, required this.onSettle});

  Widget _btn(IconData icon, String label, Color c, VoidCallback onTap) {
    return Expanded(
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: c.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: c),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _btn(Icons.add_rounded, '+ Aaya', kGreen,
            () => showEntrySheet(context, store, EntryType.income)),
        const SizedBox(width: 8),
        _btn(Icons.remove_rounded, '- Kharcha', kCoral,
            () => showEntrySheet(context, store, EntryType.expense)),
        const SizedBox(width: 8),
        _btn(Icons.swap_horiz_rounded, 'Transfer', Colors.purple.shade600,
            () => showEntrySheet(context, store, EntryType.transfer)),
        if (store.isPartnership) ...[
          const SizedBox(width: 8),
          _btn(Icons.handshake_outlined, 'Settle', kAmber, onSettle),
        ],
      ],
    );
  }
}

class GallaCard extends StatelessWidget {
  final double cash;
  final double upi;
  const GallaCard({super.key, required this.cash, required this.upi});

  @override
  Widget build(BuildContext context) {
    final total = cash + upi;
    final cashPct =
        total <= 0 ? 50 : ((cash / total) * 100).round().clamp(0, 100);
    final upiPct = 100 - cashPct;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Galla Balance',
                    style:
                        TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(money(total), style: numStyle(14, kPrimary)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 10,
                child: Row(
                  children: [
                    Expanded(
                      flex: math.max(1, cashPct),
                      child: Container(color: const Color(0xFFD4A373)),
                    ),
                    const SizedBox(width: 2),
                    Expanded(
                      flex: math.max(1, upiPct),
                      child: Container(color: kIndigo),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text('💵 Cash: ${money(cash)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: kMuted)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('📱 UPI: ${money(upi)}',
                      maxLines: 1,
                      textAlign: TextAlign.end,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: kMuted)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class PartnerCard extends StatelessWidget {
  final Store store;
  final Summary s;
  final String periodName;
  final VoidCallback onSettle;
  const PartnerCard({
    super.key,
    required this.store,
    required this.s,
    required this.periodName,
    required this.onSettle,
  });

  Widget _col(Partner p, {double? width}) {
    final a = s.of(p.id);
    final f = s.finalFor(p);
    final pos = f >= 0;
    final c = pos ? kGreen : kCoral;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${p.name} (${plainAmount(p.pct)}%)',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
              fontSize: 11, fontWeight: FontWeight.w600, color: kMuted),
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(money(f), style: numStyle(17, c)),
        ),
        Text(
          pos ? 'Galle se lena' : 'Galle ko dena',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: c),
        ),
        const SizedBox(height: 4),
        Text(
          a.pocket > 0 ? 'Jeb se: ${money(a.pocket)}' : 'Nikaala: ${money(a.draw)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 10, color: kMuted),
        ),
      ],
    );
    return width == null
        ? Expanded(child: body)
        : SizedBox(width: width, child: body);
  }

  @override
  Widget build(BuildContext context) {
    final ps = store.partners;
    final scroll = ps.length > 2;
    final cols = IntrinsicHeight(
      child: Row(
        children: [
          for (var i = 0; i < ps.length; i++) ...[
            if (i > 0) const VerticalDivider(width: 20),
            _col(ps[i], width: scroll ? 136 : null),
          ],
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text('Partner Hisab ($periodName)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: onSettle,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: kAmber.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text('1-Tap Settle ⚡',
                        style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: kAmber)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
                        scroll
                ? SingleChildScrollView(
                    scrollDirection: Axis.horizontal, child: cols)
                : cols,
            const SizedBox(height: 8),
            for (final l in partnerPayLines(store, s, money))
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(l,
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700)),
              ),
          ],
        ),
      ),
    );
  }
}

class AlertBanner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  final VoidCallback onTap;
  const AlertBanner({
    super.key,
    required this.icon,
    required this.color,
    required this.text,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w500)),
            ),
            Icon(Icons.arrow_forward_rounded, size: 15, color: color),
          ],
        ),
      ),
    );
  }
}

class WeekChart extends StatelessWidget {
  final List<HisabEntry> entries;
  const WeekChart({super.key, required this.entries});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days =
        List.generate(7, (i) => today.subtract(Duration(days: 6 - i)));
    final inc = <double>[];
    final exp = <double>[];
    for (final d in days) {
      double i = 0;
      double x = 0;
      for (final e in entries) {
        if (!sameDay(e.date, d)) continue;
        if (e.type == EntryType.income) i += e.amount;
        if (e.type == EntryType.expense) x += e.amount;
      }
      inc.add(i);
      exp.add(x);
    }
    final maxV = math.max(1.0, [...inc, ...exp].reduce(math.max));
    const chartH = 76.0;
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    Widget bar(double v, Color c) => AnimatedContainer(
          duration: const Duration(milliseconds: 400),
          width: 8,
          height: math.max(3.0, v / maxV * chartH),
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(4),
          ),
        );

    Widget legend(Color c, String t) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                    color: c, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 4),
            Text(t, style: const TextStyle(fontSize: 10, color: kMuted)),
          ],
        );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Pichhle 7 Din',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                ),
                legend(kGreen, 'Aaya'),
                const SizedBox(width: 8),
                legend(kCoral, 'Kharcha'),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(7, (i) {
                return Expanded(
                  child: Column(
                    children: [
                      SizedBox(
                        height: chartH,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            bar(inc[i], kGreen),
                            const SizedBox(width: 3),
                            bar(exp[i], kCoral),
                          ],
                        ),
                      ),
                      const SizedBox(height: 5),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          sameDay(days[i], today)
                              ? 'Aaj'
                              : names[days[i].weekday - 1],
                          style: const TextStyle(fontSize: 10, color: kMuted),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}

class KhataSummaryCard extends StatelessWidget {
  final Store store;
  final VoidCallback onTap;
  const KhataSummaryCard({super.key, required this.store, required this.onTap});

  Widget _col(String label, double v, Color c) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: kMuted)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(money(v), style: numStyle(15, c)),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              _col('Udhaar: Lena', store.totalReceivable(), kGreen),
              const SizedBox(width: 8),
              _col('Udhaar: Dena', store.totalPayable(), kCoral),
              const Icon(Icons.chevron_right, size: 18, color: kMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class TopItemsCard extends StatelessWidget {
  final List<MapEntry<String, double>> items;
  final String periodName;
  const TopItemsCard({super.key, required this.items, required this.periodName});

  @override
  Widget build(BuildContext context) {
    final maxQ = items.first.value;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Sabse zyada bika ($periodName)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            for (final it in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(it.key,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 4,
                      child: LinearProgressIndicator(
                        value: maxQ <= 0 ? 0 : it.value / maxQ,
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(4),
                        color: kPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(plainAmount(it.value), style: numStyle(12, kPrimary)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// 12. LEDGER WIDGETS
// ===========================================================================
class DropBox extends StatelessWidget {
  final IconData icon;
  final String label;
  const DropBox({super.key, required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: surfaceOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderOf(context)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 14, color: kPrimary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          const Icon(Icons.keyboard_arrow_down, size: 16, color: kMuted),
        ],
      ),
    );
  }
}

class LedgerTile extends StatelessWidget {
  final Store store;
  final HisabEntry e;
  final ValueChanged<HisabEntry> onDelete;
  const LedgerTile({
    super.key,
    required this.store,
    required this.e,
    required this.onDelete,
  });

  bool get _isKhata => e.ref.startsWith(kRefKhata);
  bool get _isSalary => e.ref.startsWith(kRefSalary);
  bool get _linked =>
      _isKhata ||
      _isSalary ||
      e.note.startsWith('Khata:') ||
      (e.category == 'Salary' && e.note.startsWith('Salary:'));

  @override
  Widget build(BuildContext context) {
    final color = typeColor(e.type);
    final itemText =
        e.item.isEmpty ? '' : '${e.item} x${plainAmount(e.qty)} • ';
    return DeletableCard(
      dismissKey: ValueKey(e.id),
      onDelete: () => onDelete(e),
      confirm: () async {
        if (!_linked) return true;
        final msg = _isKhata
            ? 'Ye entry Khata se judi hai. Ise hatane par Khata ki entry bhi apne aap hat jayegi aur balance update ho jayega.'
            : _isSalary
                ? 'Ye entry Staff Salary se judi hai. Ise hatane par Staff ka "Diya hua" bhi kam ho jayega.'
                : 'Ye purani khata/salary entry hai. Hatane ke baad Khata/Staff check kar lein.';
        return confirmDialog(context, 'Linked entry hatayein?', msg);
      },
      child: ListTile(
        dense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        onTap: () => showEntrySheet(context, store, e.type, existing: e),
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            kCategoryIcons[e.category] ?? typeIcon(e.type),
            color: color,
            size: 18,
          ),
        ),
        title: Text(
          '${e.category} • ${typeLabel(e.type)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
        subtitle: Text(
          '${store.personName(e.paidBy)} • ${e.paymentMode == PaymentMode.cash ? 'Cash' : 'UPI'}\n'
          '$itemText${e.note.isNotEmpty ? '${e.note} • ' : ''}${formatDateTime(e.date)}',
          style: const TextStyle(fontSize: 11, color: kMuted),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (e.photo.isNotEmpty)
              const Padding(
                padding: EdgeInsets.only(right: 6),
                child: Icon(Icons.receipt_outlined, size: 15, color: kPrimary),
              ),
            Text(money(e.amount), style: numStyle(14, color)),
            editHint(),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// 13. HOME SHELL (Partner Switch PIN Protected)
// ===========================================================================
class HomeShell extends StatefulWidget {
  final Store store;
  final LendingStore lend;
  const HomeShell({super.key, required this.store, required this.lend});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  Store get store => widget.store;

  FilterPeriod _period = FilterPeriod.daily;
  DateTimeRange? _custom;
  int _tab = 0;
  String _query = '';
  EntryType? _typeFilter;
  final TextEditingController _searchC = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (store.autoAdded > 0) {
        snack(
            context, '${store.autoAdded} recurring kharcha apne aap add hue');
        store.autoAdded = 0;
      }
    });
  }

  @override
  void dispose() {
    _searchC.dispose();
    super.dispose();
  }

  Future<void> _switchUser(String newId) async {
    if (newId == store.userId) return;
    if (store.hasPin) {
      final entered = await promptText(
        context,
        'Partner badalne ke liye PIN daalein',
        label: '4-digit PIN',
        pin: true,
      );
      if (entered == null) return;
      if (!store.checkPin(entered)) {
        if (mounted) snack(context, 'Galat PIN');
        return;
      }
    }
    store.setUser(newId);
    if (mounted) snack(context, 'Active user: ${store.userName}');
  }

  bool _inPeriod(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    switch (_period) {
      case FilterPeriod.daily:
        return day == today;
      case FilterPeriod.weekly:
        final diff = today.difference(day).inDays;
        return diff >= 0 && diff < 7;
      case FilterPeriod.monthly:
        return d.year == now.year && d.month == now.month;
      case FilterPeriod.lastMonth:
        final lm = DateTime(now.year, now.month - 1, 1);
        return d.year == lm.year && d.month == lm.month;
      case FilterPeriod.all:
        return true;
      case FilterPeriod.custom:
        final r = _custom;
        if (r == null) return false;
        final s = DateTime(r.start.year, r.start.month, r.start.day);
        final e = DateTime(r.end.year, r.end.month, r.end.day);
        return !day.isBefore(s) && !day.isAfter(e);
    }
  }

  DateTime get _settleDate {
    final now = DateTime.now();
    switch (_period) {
      case FilterPeriod.lastMonth:
        return DateTime(now.year, now.month, 0, 23, 59);
      case FilterPeriod.custom:
        final r = _custom;
        if (r != null && r.end.isBefore(now)) {
          return DateTime(r.end.year, r.end.month, r.end.day, 23, 59);
        }
        return now;
      default:
        return now;
    }
  }

  List<HisabEntry> get _periodEntries {
    return store.entries.where((e) => _inPeriod(e.date)).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  List<HisabEntry> get _ledgerEntries {
    final q = _query.trim().toLowerCase();
    return _periodEntries.where((e) {
      if (_typeFilter != null && e.type != _typeFilter) return false;
      if (q.isEmpty) return true;
      final hay = '${e.category} ${e.note} ${store.personName(e.paidBy)} '
              '${e.createdBy} ${typeLabel(e.type)} ${e.item}'
          .toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  String get _periodName {
    switch (_period) {
      case FilterPeriod.daily:
        return 'Aaj';
      case FilterPeriod.weekly:
        return '7 Din';
      case FilterPeriod.monthly:
        return 'Is Mahine';
      case FilterPeriod.lastMonth:
        return 'Pichla Mahina';
      case FilterPeriod.all:
        return 'All Time';
      case FilterPeriod.custom:
        final r = _custom;
        if (r == null) return 'Custom';
        return '${formatDate(r.start)} - ${formatDate(r.end)}';
    }
  }

  Future<void> _pickRange() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: _custom,
    );
    if (r != null) {
      setState(() {
        _custom = r;
        _period = FilterPeriod.custom;
      });
    }
  }

  Widget _periodFilter() {
    Widget chip(String label, FilterPeriod p) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: pillChip(
            context: context,
            label: label,
            selected: _period == p,
            onTap: () => setState(() => _period = p),
          ),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip('Aaj', FilterPeriod.daily),
          chip('7 Din', FilterPeriod.weekly),
          chip('Mahina', FilterPeriod.monthly),
          chip('Pichla', FilterPeriod.lastMonth),
          chip('All Time', FilterPeriod.all),
          pillChip(
            context: context,
            label: _period == FilterPeriod.custom && _custom != null
                ? _periodName
                : 'Custom',
            icon: Icons.calendar_today,
            selected: _period == FilterPeriod.custom,
            onTap: _pickRange,
          ),
        ],
      ),
    );
  }

  void _deleteEntry(HisabEntry e) {
    final (idx, linkedTxn) = store.removeEntry(e);
    if (idx < 0) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${e.category} (${money(e.amount)}) hata diya'),
        action: SnackBarAction(
          label: 'UNDO',
          onPressed: () =>
              store.restoreEntry(idx, e, linkedTxn: linkedTxn),
        ),
      ),
    );
  }

  void _showTypePicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        Widget tile(EntryType t, String title, String sub) {
          final c = typeColor(t);
          return ListTile(
            dense: true,
            leading: CircleAvatar(
              radius: 18,
              backgroundColor: c.withValues(alpha: 0.12),
              child: Icon(typeIcon(t), color: c, size: 18),
            ),
            title: Text(title,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            subtitle: Text(sub,
                style: const TextStyle(fontSize: 11, color: kMuted)),
            onTap: () {
              Navigator.pop(ctx);
              showEntrySheet(context, store, t);
            },
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                tile(EntryType.income, '+ Aaya (Sale / Income)',
                    'Bikri ya koi bhi paisa aaya'),
                tile(EntryType.expense, '- Kharcha (Expense)',
                    'Maal, rent, bijli, salary...'),
                tile(EntryType.drawing, 'Nikaala (Drawing)',
                    'Partner ne galle se personal paisa nikaala'),
                tile(EntryType.capital, '+ Poonji (Capital)',
                    'Partner ne dukaan mein paisa lagaya'),
                tile(EntryType.transfer, '⇄ Cash / UPI Transfer',
                    'Galle ka cash bank/UPI mein jama ya wapas'),
              ],
            ),
          ),
        );
      },
    );
  }

  String _reportText() {
    final s = store.summaryFor(_periodEntries);
    final g = store.galla();
    final b = StringBuffer()
      ..writeln('📒 ${store.shopName} - $_periodName')
      ..writeln('Aaya: ${money(s.income)}')
      ..writeln('Kharcha: ${money(s.expense)}')
      ..writeln('${s.net >= 0 ? 'Net Profit' : 'Net Loss'}: ${money(s.net)}')
      ..writeln('')
      ..writeln('Galla Cash: ${money(g[0])}')
      ..writeln('UPI / Bank: ${money(g[1])}')
      ..writeln('');
    for (final p in store.partners) {
      b.writeln('${p.name} (${plainAmount(p.pct)}%): ${money(s.finalFor(p))}');
    }
    return b.toString();
  }

  String _csvCell(String s) => '"${s.replaceAll('"', '""')}"';

  String _csvText() {
    final b = StringBuffer()
      ..writeln('Date,Type,Category,Amount,Person,Mode,Item,Qty,Note,By');
    for (final e in _periodEntries.reversed) {
      b.writeln([
        formatDateTime(e.date),
        typeLabel(e.type),
        e.category,
        plainAmount(e.amount),
        store.personName(e.paidBy),
        e.paymentMode == PaymentMode.cash ? 'Cash' : 'UPI',
        e.item,
        e.item.isEmpty ? '' : plainAmount(e.qty),
        e.note,
        e.createdBy,
      ].map(_csvCell).join(','));
    }
    return b.toString();
  }

  void _showSettlement() {
    final s = store.summaryFor(_periodEntries);
    final g = store.galla();
    final fs = <Partner, double>{
      for (final p in store.partners) p: s.finalFor(p),
    };
    final galla = g[0] + g[1];
    final sumF = fs.values.fold<double>(0, (a, b) => a + b);
    final canSettle = fs.values.any((f) => f.abs() >= 0.01);
    var settleMode = PaymentMode.cash;

    Widget row(String name, double f) {
      final receives = f >= 0;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                receives ? '$name ko dena' : '$name se lena',
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
            Text(money(f.abs()),
                style: numStyle(15, receives ? kGreen : kCoral)),
          ],
        ),
      );
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Settlement ($_periodName)',
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final en in fs.entries) row(en.key.name, en.value),
                const Divider(height: 18),
                Text('Galla abhi: ${money(galla)}',
                    style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 3),
                Text(
                  'Settle ke baad bachega: ${money(galla - sumF)}',
                  style: const TextStyle(fontSize: 12, color: kMuted),
                ),
                if (canSettle) ...[
                  const SizedBox(height: 12),
                  cashUpiRow(ctx, settleMode,
                      (m) => setDlg(() => settleMode = m),
                      upiLabel: '📱 UPI'),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: _reportText()));
                Navigator.pop(ctx);
                snack(context, 'Report copy ho gayi');
              },
              child: const Text('Copy'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Band'),
            ),
                        if (canSettle)
              FilledButton(
                onPressed: () {
                  final when = _settleDate;
                  final before = store.galla();
                  final sid = newId();
                  final lines = <SettleLine>[];
                  for (final en in fs.entries) {
                    final f = en.value;
                    if (f.abs() < 0.01) continue;
                    final amt = (f.abs() * 100).round() / 100;
                    store.addEntry(HisabEntry(
                      id: newId(),
                      type: f > 0 ? EntryType.drawing : EntryType.capital,
                      amount: amt,
                      category: f > 0 ? 'Personal Drawing' : 'Extra Poonji',
                      note: '$kSettlePrefix ($_periodName)',
                      paymentMode: settleMode,
                      paidBy: en.key.id,
                      createdBy: store.userName,
                      date: when,
                      ref: '$kRefSettle$sid',
                    ));
                    lines.add(SettleLine(en.key.name, f > 0 ? amt : -amt));
                  }
                  final after = store.galla();
                  store.addSettle(SettleRecord(
                    id: sid,
                    time: DateTime.now(),
                    forDate: when,
                    period: _periodName,
                    by: store.userName,
                    mode: settleMode,
                    income: s.income,
                    expense: s.expense,
                    gallaBefore: before[0] + before[1],
                    gallaAfter: after[0] + after[1],
                    cashAfter: after[0],
                    upiAfter: after[1],
                    lines: lines,
                  ));
                  Navigator.pop(ctx);
                  snack(context, 'Settlement save ho gaya ✅');
                },
                child: const Text('Settle Now'),
              ),
          ],
        ),
      ),
    );
  }

  List<MapEntry<String, double>> _topItems(List<HisabEntry> list) {
    final m = <String, double>{};
    for (final e in list) {
      if (e.type == EntryType.income && e.item.isNotEmpty) {
        m[e.item] = (m[e.item] ?? 0) + e.qty;
      }
    }
    final l = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return l.take(5).toList();
  }

  void _push(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  Widget _buildDashboard() {
    final list = _periodEntries;
    final s = store.summaryFor(list);
    final g = store.galla();
    final low = store.lowStock;
    final top = _topItems(list);
    final needBackup = store.entries.isNotEmpty &&
        (store.lastBackup == null ||
            DateTime.now().difference(store.lastBackup!).inDays >= 7);
    const gap = SizedBox(height: 10);

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
      children: [
        _periodFilter(),
        const SizedBox(height: 12),
        HeroCard(s: s, periodName: _periodName),
        gap,
        QuickActions(store: store, onSettle: _showSettlement),
        gap,
        GallaCard(cash: g[0], upi: g[1]),
        if (store.isPartnership) ...[
          gap,
          PartnerCard(
              store: store,
              s: s,
              periodName: _periodName,
              onSettle: _showSettlement),
        ],
        if (low.isNotEmpty) ...[
          gap,
          AlertBanner(
            icon: Icons.warning_amber_rounded,
            color: kAmber,
            text:
                'Stock Alert: ${low.take(2).map((e) => e.name).join(', ')} kam hain',
            onTap: () => _push(StockPage(store: store)),
          ),
        ],
        if (needBackup) ...[
          gap,
          AlertBanner(
            icon: Icons.backup_outlined,
            color: kIndigo,
            text: store.lastBackup == null
                ? 'Abhi tak backup nahi liya (WhatsApp/Drive par save karein)'
                : 'Backup 7 din se purana hai',
                        onTap: () => _push(BackupPage(store: store, lend: widget.lend)),
          ),
        ],
        if (store.parties.isNotEmpty) ...[
          gap,
          KhataSummaryCard(store: store, onTap: () => setState(() => _tab = 2)),
        ],
                if (store.parties.isNotEmpty) ...[
          gap,
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Total Position\n(Galla + Lena - Dena)',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                  Text(
                    money(g[0] + g[1] +
                        store.totalReceivable() -
                        store.totalPayable()),
                    style: numStyle(16, kPrimary),
                  ),
                ],
              ),
            ),
          ),
        ],
        gap,
        WeekChart(entries: store.entries),
        if (top.isNotEmpty) ...[
          gap,
          TopItemsCard(items: top, periodName: _periodName),
        ],
      ],
    );
  }

  Widget _buildLedger() {
    final list = _ledgerEntries;
    final items = <Object>[];
    String? last;
    for (final e in list) {
      final label = dayLabel(e.date);
      if (label != last) {
        items.add(label);
        last = label;
      }
      items.add(e);
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
          child: Column(
            children: [
              TextField(
                controller: _searchC,
                onChanged: (v) => setState(() => _query = v),
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Search (naam, category, note...)',
                  hintStyle: const TextStyle(fontSize: 12, color: kMuted),
                  prefixIcon: const Icon(Icons.search, size: 18),
                  filled: true,
                  fillColor: surfaceOf(context),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: borderOf(context)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: kPrimary),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: PopupMenuButton<FilterPeriod>(
                      onSelected: (p) {
                        if (p == FilterPeriod.custom) {
                          _pickRange();
                        } else {
                          setState(() => _period = p);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                            value: FilterPeriod.daily, child: Text('Aaj')),
                        PopupMenuItem(
                            value: FilterPeriod.weekly,
                            child: Text('Pichhle 7 Din')),
                        PopupMenuItem(
                            value: FilterPeriod.monthly,
                            child: Text('Is Mahine')),
                        PopupMenuItem(
                            value: FilterPeriod.lastMonth,
                            child: Text('Pichla Mahina')),
                        PopupMenuItem(
                            value: FilterPeriod.all, child: Text('All Time')),
                        PopupMenuItem(
                            value: FilterPeriod.custom,
                            child: Text('Custom Date...')),
                      ],
                      child: DropBox(
                          icon: Icons.calendar_today, label: _periodName),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PopupMenuButton<String>(
                      onSelected: (v) {
                        setState(() {
                          _typeFilter =
                              v == 'all' ? null : EntryType.values.byName(v);
                        });
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'all', child: Text('Sab Entries')),
                        PopupMenuItem(
                            value: 'income', child: Text('Sirf Aaya')),
                        PopupMenuItem(
                            value: 'expense', child: Text('Sirf Kharcha')),
                        PopupMenuItem(
                            value: 'drawing', child: Text('Sirf Nikaala')),
                        PopupMenuItem(
                            value: 'capital', child: Text('Sirf Poonji')),
                                                PopupMenuItem(
                            value: 'transfer', child: Text('Sirf Transfer')),
                        PopupMenuItem(
                            value: 'loan', child: Text('Sirf Udhaar')),
                      ],
                      child: DropBox(
                        icon: Icons.filter_list,
                        label: _typeFilter == null
                            ? 'Sab Entries'
                            : 'Sirf ${typeLabel(_typeFilter!)}',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? emptyState(
                  Icons.receipt_long_outlined,
                  'Koi entry nahi mili',
                  'Neeche "+ Entry" se nayi entry daalein',
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 90),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final item = items[i];
                    if (item is String) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(2, 10, 2, 6),
                        child: Text(
                          item,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            color: kMuted,
                          ),
                        ),
                      );
                    }
                    return LedgerTile(
                      store: store,
                      e: item as HisabEntry,
                      onDelete: _deleteEntry,
                    );
                  },
                ),
        ),
      ],
    );
  }

  PreferredSizeWidget _appBar() {
    final titles = [store.shopName, 'Hisab List', 'Khata', 'More'];
    final names = store.partners.map((p) => p.name.split(' ').first).join(' & ');
    final shares = store.partners.map((p) => plainAmount(p.pct)).join('/');
    return AppBar(
      leading: _tab == 0
          ? null
          : IconButton(
              icon: const Icon(Icons.arrow_back_rounded, size: 21),
              onPressed: () => setState(() => _tab = 0),
            ),
      titleSpacing: _tab == 0 ? 14 : 0,
      title: _tab == 0
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '📒 ${store.shopName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700),
                ),
                Text(
                  store.isPartnership ? '$names • $shares' : 'Daily Hisab',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w500, color: kMuted),
                ),
              ],
            )
          : Text(titles[_tab],
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      actions: [
        ModuleChip(lend: widget.lend),
        if (store.isPartnership)
          PopupMenuButton<String>(
            tooltip: 'User badlein',
          initialValue: store.userId,
          onSelected: _switchUser,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: surfaceOf(context),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: borderOf(context)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(store.hasPin ? Icons.lock_outline : Icons.person_outline,
                    size: 13, color: kPrimary),
                const SizedBox(width: 4),
                Text(
                  store.userName.split(' ').first,
                  style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          itemBuilder: (_) => [
            for (final p in store.partners)
              PopupMenuItem(value: p.id, child: Text('Switch to ${p.name}')),
          ],
        ),
        PopupMenuButton<int>(
          icon: const Icon(Icons.more_vert_rounded, size: 20),
          onSelected: (v) {
            switch (v) {
              case 0:
                Clipboard.setData(ClipboardData(text: _reportText()));
                snack(context,
                    'Report copy ho gayi - WhatsApp mein paste karein');
                break;
              case 1:
                Clipboard.setData(ClipboardData(text: _csvText()));
                snack(context, 'CSV copy ho gayi');
                break;
              case 2:
                _showSettlement();
                break;
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 0, child: Text('Report copy karein')),
            PopupMenuItem(value: 1, child: Text('Entries CSV copy karein')),
            PopupMenuItem(value: 2, child: Text('Settlement dekhein')),
          ],
        ),
      ],
    );
  }

  Widget? _fab() {
    if (_tab == 1) {
      return FloatingActionButton.extended(
        onPressed: _showTypePicker,
        icon: const Icon(Icons.add, size: 18),
        label: const Text('Entry',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      );
    }
    if (_tab == 2) {
      return FloatingActionButton.extended(
        onPressed: () => addPartyFlow(context, store),
        icon: const Icon(Icons.person_add_alt_1, size: 18),
        label: const Text('Nayi Party',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      );
    }
    return null;
  }

  Widget _bottomNav() {
    final isDark = isDarkOf(context);
    const items = <(IconData, IconData, String)>[
      (Icons.home_outlined, Icons.home, 'Home'),
      (Icons.receipt_long_outlined, Icons.receipt_long, 'Hisab List'),
      (Icons.menu_book_outlined, Icons.menu_book, 'Khata'),
      (Icons.grid_view_outlined, Icons.grid_view_rounded, 'More'),
    ];
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 6, 14, 10),
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF2E2420) : const Color(0xFF2B1F1A),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
              color: isDark ? const Color(0xFF45372F) : Colors.transparent),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _tab = i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    decoration: BoxDecoration(
                      color: _tab == i ? kPrimary : Colors.transparent,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _tab == i ? items[i].$2 : items[i].$1,
                          size: 24,
                          color: _tab == i ? Colors.white : Colors.white70,
                        ),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            items[i].$3,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _tab == i ? Colors.white : Colors.white70,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _tab != 0) setState(() => _tab = 0);
      },
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          Widget body;
          switch (_tab) {
            case 0:
              body = _buildDashboard();
              break;
            case 1:
              body = _buildLedger();
              break;
            case 2:
              body = KhataTab(store: store);
              break;
            default:
                            body = MoreTab(store: store, lend: widget.lend);
          }
          return Scaffold(
            appBar: _appBar(),
            body: body,
            floatingActionButton: _fab(),
            bottomNavigationBar: _bottomNav(),
          );
        },
      ),
    );
  }
}

// ===========================================================================
// 14. KHATA (Payment Mode Edit Included)
// ===========================================================================
String balanceLabel(Party p, double bal) {
  if (bal.abs() < 0.5) return 'Barabar';
  if (p.isCustomer) return bal > 0 ? 'lena hai' : 'advance';
  return bal > 0 ? 'dena hai' : 'advance';
}

Color balanceColor(Party p, double bal) {
  if (bal.abs() < 0.5) return kMuted;
  final owedToUs = p.isCustomer ? bal > 0 : bal < 0;
  return owedToUs ? kGreen : kCoral;
}

String txnTitle(Party party, bool given) => given
    ? (party.isCustomer ? 'Udhaar Diya' : 'Maal Udhaar Liya')
    : (party.isCustomer ? 'Vasooli Mili' : 'Paisa Chukaya');

Future<void> addPartyFlow(BuildContext context, Store store) async {
  final isCustomer = await showModalBottomSheet<bool>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.person_outline, color: kGreen),
            title: const Text('Customer',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            subtitle: const Text('Jisse paisa lena hai (udhaar sale)',
                style: TextStyle(fontSize: 12)),
            onTap: () => Navigator.pop(ctx, true),
          ),
          ListTile(
            leading: const Icon(Icons.local_shipping_outlined, color: kCoral),
            title: const Text('Supplier',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            subtitle: const Text('Jisko paisa dena hai (udhaar maal)',
                style: TextStyle(fontSize: 12)),
            onTap: () => Navigator.pop(ctx, false),
          ),
        ],
      ),
    ),
  );
  if (isCustomer == null || !context.mounted) return;
  final r = await multiPrompt(
    context,
    isCustomer ? 'Naya Customer' : 'Naya Supplier',
    [
      const FieldSpec('Naam'),
      const FieldSpec('Phone Number (Optional)', number: true),
      const FieldSpec('Address / Note (Optional)'),
    ],
  );
  if (r == null || r[0].isEmpty) return;
  store.addParty(Party(
    id: newId(),
    name: r[0],
    isCustomer: isCustomer,
    phone: r[1],
    note: r[2],
  ));
}

class KhataTab extends StatelessWidget {
  final Store store;
  const KhataTab({super.key, required this.store});

  Widget _tile(BuildContext context, Party p) {
    final bal = store.balanceOf(p.id);
    final c = balanceColor(p, bal);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          dense: true,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => PartyPage(store: store, partyId: p.id)),
          ),
          leading: CircleAvatar(
            radius: 18,
            backgroundColor: c.withValues(alpha: 0.12),
            child: Text(
              p.name.isEmpty ? '?' : p.name[0].toUpperCase(),
              style: TextStyle(
                  color: c, fontWeight: FontWeight.w700, fontSize: 14),
            ),
          ),
          title: Text(p.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          subtitle: Text(
              '${p.isCustomer ? 'Customer' : 'Supplier'}${p.phone.isNotEmpty ? ' • ${p.phone}' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: kMuted)),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(money(bal.abs()), style: numStyle(14, c)),
              Text(balanceLabel(p, bal),
                  style: TextStyle(fontSize: 10, color: c)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    int byBalance(Party a, Party b) =>
        store.balanceOf(b.id).compareTo(store.balanceOf(a.id));
    final customers = store.parties.where((p) => p.isCustomer).toList()
      ..sort(byBalance);
    final suppliers = store.parties.where((p) => !p.isCustomer).toList()
      ..sort(byBalance);

    if (store.parties.isEmpty) {
      return emptyState(
        Icons.menu_book_outlined,
        'Abhi koi party nahi hai',
        'Udhaar hisab ke liye "Nayi Party" dabayein',
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 90),
      children: [
        Row(
          children: [
            Expanded(
                child: StatBox(
                    label: 'Lena hai',
                    value: money(store.totalReceivable()),
                    color: kGreen)),
            const SizedBox(width: 8),
            Expanded(
                child: StatBox(
                    label: 'Dena hai',
                    value: money(store.totalPayable()),
                    color: kCoral)),
          ],
        ),
        if (customers.isNotEmpty) sectionTitle('Customers'),
        for (final p in customers) _tile(context, p),
        if (suppliers.isNotEmpty) sectionTitle('Suppliers'),
        for (final p in suppliers) _tile(context, p),
      ],
    );
  }
}

class PartySheet extends StatefulWidget {
  final Store store;
  final Party party;
  const PartySheet({super.key, required this.store, required this.party});

  @override
  State<PartySheet> createState() => _PartySheetState();
}

class _PartySheetState extends State<PartySheet> {
  late final TextEditingController nameC =
      TextEditingController(text: widget.party.name);
  late final TextEditingController phoneC =
      TextEditingController(text: widget.party.phone);
  late final TextEditingController noteC =
      TextEditingController(text: widget.party.note);
  late bool isCustomer = widget.party.isCustomer;

  @override
  void dispose() {
    nameC.dispose();
    phoneC.dispose();
    noteC.dispose();
    super.dispose();
  }

  void _save() {
    final name = nameC.text.trim();
    if (name.isEmpty) {
      snack(context, 'Naam daalein');
      return;
    }
    widget.store.editParty(
      widget.party,
      name,
      isCustomer,
      phone: phoneC.text.trim(),
      note: noteC.text.trim(),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final changed = isCustomer != widget.party.isCustomer;
    return SheetFrame(
      title: 'Party Edit',
      children: [
        TextField(
          controller: nameC,
          autofocus: true,
          decoration: appInput(context, 'Naam'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: phoneC,
          keyboardType: TextInputType.phone,
          decoration: appInput(context, 'Phone Number (Optional)'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: noteC,
          decoration: appInput(context, 'Address / Note (Optional)'),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: pillChip(
                context: context,
                label: 'Customer',
                selected: isCustomer,
                onTap: () => setState(() => isCustomer = true),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: pillChip(
                context: context,
                label: 'Supplier',
                selected: !isCustomer,
                onTap: () => setState(() => isCustomer = false),
              ),
            ),
          ],
        ),
        if (changed) ...[
          const SizedBox(height: 8),
          const Text(
            'Type badalne par "diya / mila" ka matlab ulta ho jayega (lena ↔ dena). Pehle entries check kar lein.',
            style: TextStyle(fontSize: 11, color: kAmber),
          ),
        ],
        const SizedBox(height: 16),
        bigButton('Save', kPrimary, _save),
      ],
    );
  }
}

class WhatsAppIcon extends StatelessWidget {
  final double size;
  const WhatsAppIcon({super.key, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _WhatsAppBubblePainter(),
          ),
          Icon(Icons.phone_rounded, size: size * 0.56, color: Colors.white),
        ],
      ),
    );
  }
}

class _WhatsAppBubblePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFF25D366);
    final r = size.width / 2;
    canvas.drawCircle(Offset(r, r), r, paint);
    final tail = Path()
      ..moveTo(size.width * 0.14, size.height * 0.74)
      ..lineTo(0, size.height)
      ..lineTo(size.width * 0.34, size.height * 0.90)
      ..close();
    canvas.drawPath(tail, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

Future<void> whatsappPartyReminder(
    BuildContext context, Store store, Party party) async {
  var phone = party.phone.trim();
  if (phone.isEmpty) {
    final v = await promptText(context, 'Phone number',
        label: '${party.name} ka number');
    if (v == null || v.trim().isEmpty) return;
    phone = v.trim();
    store.editParty(party, party.name, party.isCustomer, phone: phone);
  }
  var digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.length == 10) digits = '91$digits';
  final bal = store.balanceOf(party.id);
  final upi = party.isCustomer && bal > 0
      ? buildUpiReminderBlock(
          upiId: store.upiId,
          shopName: store.shopName,
          amount: bal,
          note: 'Khata Payment',
        )
      : '';
  final msg = party.isCustomer
      ? 'Namaste ${party.name} ji, ${store.shopName} ki taraf se yaad dila rahe hain ki aapka ${money(bal.abs())} baaki hai. Kripya jaldi bhej dein. Dhanyavaad 🙏$upi'
      : 'Namaste ${party.name} ji, hamara ${money(bal.abs())} aapko dena baaki hai. Jaldi bhej denge. Dhanyavaad 🙏';
  final uri =
      Uri.parse('https://wa.me/$digits?text=${Uri.encodeComponent(msg)}');
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) snack(context, 'WhatsApp nahi khul paaya');
  } catch (_) {
    if (context.mounted) snack(context, 'WhatsApp nahi khul paaya');
  }
}

Future<String?> sharePartyPdf(Store store, Party party) async {
  try {
    final doc = pw.Document(theme: await _pdfTheme());
    final now = DateTime.now();
    final list = store.txns.where((t) => t.partyId == party.id).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    var bal = 0.0, totGiven = 0.0, totRecv = 0.0;
    final rows = <List<String>>[];
    for (final t in list) {
      if (t.given) {
        totGiven += t.amount;
      } else {
        totRecv += t.amount;
      }
      bal += t.given ? t.amount : -t.amount;
      rows.add([
        formatDate(t.date),
        txnTitle(party, t.given),
        t.note,
        plainAmount(_r2(t.amount)),
        '${plainAmount(_r2(bal.abs()))} ${balanceLabel(party, bal)}',
      ]);
    }
    rows.add([
      'TOTAL',
      '${txnTitle(party, true)}: ${plainAmount(_r2(totGiven))}',
      '${txnTitle(party, false)}: ${plainAmount(_r2(totRecv))}',
      plainAmount(_r2(totGiven + totRecv)),
      '${plainAmount(_r2(bal.abs()))} ${balanceLabel(party, bal)}',
    ]);
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (_) => [
        pw.Text('${store.shopName} - Khata Statement',
            style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold)),
        if (store.shopPhone.isNotEmpty || store.shopAddress.isNotEmpty)
          pw.Text(
            [
              if (store.shopPhone.isNotEmpty) 'Ph: ${store.shopPhone}',
              if (store.shopAddress.isNotEmpty) store.shopAddress,
            ].join('  |  '),
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
        pw.Text('Report: ${formatDateTime(now)}',
            style: const pw.TextStyle(fontSize: 9)),
        pw.SizedBox(height: 10),
        pw.Text(
            '${party.name} (${party.isCustomer ? 'Customer' : 'Supplier'})'
            '${party.phone.isNotEmpty ? ' • ${party.phone}' : ''}',
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
        if (party.note.isNotEmpty)
          pw.Text(party.note, style: const pw.TextStyle(fontSize: 9)),
        pw.SizedBox(height: 4),
        pw.Text(
            'Kul Balance: ${_pm(bal.abs())} (${balanceLabel(party, bal)})',
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 10),
        pw.TableHelper.fromTextArray(
          headers: ['Date', 'Entry', 'Note', 'Amount', 'Balance'],
          data: rows,
          headerStyle:
              pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
          cellStyle: const pw.TextStyle(fontSize: 9),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
        ),
        if (party.isCustomer && bal > 0 && store.upiId.isNotEmpty) ...[
          pw.SizedBox(height: 14),
          pw.Divider(color: PdfColors.grey400),
          pw.SizedBox(height: 6),
          pw.Text('UPI Payment ID: ${store.upiId}',
              style:
                  pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
        ],
      ],
    ));
    final dir = await getTemporaryDirectory();
    final stamp = '${now.year}-${two(now.month)}-${two(now.day)}';
    final f =
        File('${dir.path}/khata_${_safeName(party.name)}_$stamp.pdf');
    await f.writeAsBytes(await doc.save());
    await Share.shareXFiles([XFile(f.path)],
        subject: '${party.name} - Khata Statement (${formatDate(now)})');
    return null;
  } catch (e) {
    return 'PDF nahi ban paayi: $e';
  }
}

class PartyPage extends StatelessWidget {
  final Store store;
  final String partyId;
  const PartyPage({super.key, required this.store, required this.partyId});

  void _openTxn(BuildContext context, Party party, bool given,
      {KhataTxn? existing}) {
    showAppSheet<void>(
      context,
      (_) => TxnSheet(
          store: store, party: party, given: given, existing: existing),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final idx = store.parties.indexWhere((p) => p.id == partyId);
        if (idx < 0) {
          return const Scaffold(body: Center(child: Text('Party nahi mili')));
        }
        final party = store.parties[idx];
        final bal = store.balanceOf(partyId);
        final c = balanceColor(party, bal);
        final list = store.txns.where((t) => t.partyId == partyId).toList()
          ..sort((a, b) => b.date.compareTo(a.date));

        final givenLabel = txnTitle(party, true);
        final recvLabel = txnTitle(party, false);

        return Scaffold(
          appBar: AppBar(
            title: Text(party.name),
            actions: [
              IconButton(
                tooltip: 'WhatsApp Reminder',
                icon: const WhatsAppIcon(size: 24),
                onPressed: () => whatsappPartyReminder(context, store, party),
              ),
              PopupMenuButton<int>(
                onSelected: (v) async {
                  if (v == 3) {
                    final err = await sharePartyPdf(store, party);
                    if (err != null && context.mounted) snack(context, err);
                    return;
                  }
                  if (v == 0) {
                    final upi = party.isCustomer && bal > 0
                        ? buildUpiReminderBlock(
                            upiId: store.upiId,
                            shopName: store.shopName,
                            amount: bal,
                            note: 'Khata Payment',
                          )
                        : '';
                    final text = party.isCustomer
                        ? 'Namaste ${party.name} ji, ${store.shopName} ki taraf se yaad dila rahe hain ki aapka ${money(bal.abs())} baaki hai. Kripya jaldi bhej dein. Dhanyavaad 🙏$upi'
                        : 'Namaste ${party.name} ji, hamara ${money(bal.abs())} aapko dena baaki hai. Jaldi bhej denge. Dhanyavaad 🙏';
                    Clipboard.setData(ClipboardData(text: text));
                    snack(context, 'Message copy ho gaya');
                  } else if (v == 1) {
                    showAppSheet<void>(
                        context, (_) => PartySheet(store: store, party: party));
                  } else if (v == 2) {
                    final ok = await confirmDialog(
                      context,
                      'Party hatayein?',
                      '${party.name} aur uski saari khata entries (aur Hisab List ki judi entries) hat jayengi.',
                    );
                    if (ok && context.mounted) {
                      Navigator.pop(context);
                      store.removeParty(partyId);
                    }
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 3, child: Text('Statement PDF bhejein')),
                  PopupMenuItem(value: 0, child: Text('Reminder message copy')),
                  PopupMenuItem(value: 1, child: Text('Party edit (naam / phone)')),
                  PopupMenuItem(value: 2, child: Text('Party hatayein')),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              Container(
                width: double.infinity,
                margin: const EdgeInsets.all(14),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: c.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: c.withValues(alpha: 0.3)),
                ),
                child: Column(
                  children: [
                    Text(balanceLabel(party, bal),
                        style: TextStyle(
                            color: c,
                            fontSize: 12,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(money(bal.abs()), style: numStyle(26, c)),
                    ),
                    if (party.phone.isNotEmpty || party.note.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        [
                          if (party.phone.isNotEmpty) '📞 ${party.phone}',
                          if (party.note.isNotEmpty) party.note,
                        ].join(' • '),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 11, color: kMuted),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? emptyState(
                        Icons.receipt_long_outlined, 'Abhi koi entry nahi hai')
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                        itemCount: list.length,
                        itemBuilder: (context, i) {
                          final t = list[i];
                          final tc = t.given ? kAmber : kGreen;
                          return DeletableCard(
                            dismissKey: ValueKey(t.id),
                            confirm: () => confirmDialog(context, 'Hatayein?',
                                'Ye khata entry (aur Hisab List mein judi entry, agar hai) hat jayegi.'),
                            onDelete: () => store.removeTxn(t.id),
                            child: ListTile(
                              dense: true,
                              onTap: () => _openTxn(context, party, t.given,
                                  existing: t),
                              leading: CircleAvatar(
                                radius: 17,
                                backgroundColor: tc.withValues(alpha: 0.12),
                                child: Icon(
                                  t.given ? Icons.north_east : Icons.south_west,
                                  color: tc,
                                  size: 16,
                                ),
                              ),
                              title: Text(t.given ? givenLabel : recvLabel,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13)),
                              subtitle: Text(
                                '${t.note.isNotEmpty ? '${t.note} • ' : ''}${formatDateTime(t.date)}',
                                style: const TextStyle(
                                    fontSize: 11, color: kMuted),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(money(t.amount),
                                      style: numStyle(14, tc)),
                                  editHint(),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: FilledButton.tonal(
                        onPressed: () => _openTxn(context, party, true),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(givenLabel,
                              style: const TextStyle(fontSize: 12)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: kGreen),
                        onPressed: () => _openTxn(context, party, false),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(recvLabel,
                              style: const TextStyle(fontSize: 12)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class TxnSheet extends StatefulWidget {
  final Store store;
  final Party party;
  final bool given;
  final KhataTxn? existing;
  const TxnSheet({
    super.key,
    required this.store,
    required this.party,
    required this.given,
    this.existing,
  });

  @override
  State<TxnSheet> createState() => _TxnSheetState();
}

class _TxnSheetState extends State<TxnSheet> {
  late final TextEditingController amountC = TextEditingController(
      text: widget.existing == null ? '' : plainAmount(widget.existing!.amount));
  late final TextEditingController noteC =
      TextEditingController(text: widget.existing?.note ?? '');
  late bool given = widget.existing?.given ?? widget.given;
  late DateTime date = widget.existing?.date ?? DateTime.now();
  late PaymentMode mode;
  late bool hasLinkedEntry;
  late bool alsoEntry;

  bool get isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final linked = widget.existing == null
        ? null
        : widget.store.linkedEntryForTxn(widget.existing!.id);
    hasLinkedEntry = linked != null;
    mode = linked?.paymentMode ?? PaymentMode.cash;
    // Mili/Chukaya: default ON. Udhaar Diya/Liya: default OFF (cash hila ho tabhi ON karein)
    alsoEntry = isEdit ? hasLinkedEntry : !given;
  }

  @override
  void dispose() {
    amountC.dispose();
    noteC.dispose();
    super.dispose();
  }

  void _setGiven(bool g) {
    setState(() {
      given = g;
      if (!hasLinkedEntry) alsoEntry = !g;
    });
  }

  Future<void> _save() async {
    final amount = parseAmount(amountC.text);
    if (amount == null || amount <= 0) {
      snack(context, 'Sahi amount daalein');
      return;
    }
    if (isEdit && hasLinkedEntry && !alsoEntry) {
      final ok = await confirmDialog(
        context,
        'Galle ki entry hategi',
        'Switch OFF hai, isliye Hisab List ki judi entry hat jayegi aur galla badlega. Aage badhein?',
        yes: 'Haan, aage badho',
      );
      if (!ok || !mounted) return;
    }
    final store = widget.store;
    final party = widget.party;
    final txn = KhataTxn(
      id: widget.existing?.id ?? newId(),
      partyId: party.id,
      amount: amount,
      given: given,
      note: noteC.text.trim(),
      date: date,
    );
    if (isEdit) {
      store.updateTxn(txn, mode: mode, createLinked: alsoEntry);
    } else {
      store.addTxn(txn);
      if (alsoEntry) {
        store.addEntry(store.khataEntry(party, txn, mode));
      }
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final party = widget.party;
    final color = given ? kAmber : kGreen;

    return SheetFrame(
      title: '${isEdit ? 'Edit: ' : ''}${txnTitle(party, given)} - ${party.name}',
      color: color,
      children: [
        if (isEdit) ...[
          Row(
            children: [
              Expanded(
                child: pillChip(
                  context: context,
                  label: txnTitle(party, true),
                  selected: given,
                  onTap: () => _setGiven(true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: pillChip(
                  context: context,
                  label: txnTitle(party, false),
                  selected: !given,
                  onTap: () => _setGiven(false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        TextField(
          controller: amountC,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: numStyle(20, color),
          decoration: appInput(context, 'Amount (₹)',
              prefix: const Icon(Icons.currency_rupee, size: 20)),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_today, size: 15),
              label:
                  Text(formatDate(date), style: const TextStyle(fontSize: 12)),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 1)),
                );
                if (picked != null) {
                  setState(() {
                    date = DateTime(picked.year, picked.month, picked.day,
                        date.hour, date.minute);
                  });
                }
              },
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: noteC,
                style: const TextStyle(fontSize: 13),
                decoration: appInput(context, 'Note (Optional)'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: alsoEntry,
          onChanged: (v) => setState(() => alsoEntry = v),
          title: Text(
              given
                  ? 'Asli cash hila? (galle mein jodo)'
                  : 'Galle ke hisab mein bhi jodo',
              style: const TextStyle(fontSize: 13)),
          subtitle: given
              ? const Text('Ye loan hai, profit mein nahi ginega',
                  style: TextStyle(fontSize: 11, color: kMuted))
              : null,
        ),
        if (alsoEntry)
          cashUpiRow(context, mode, (m) => setState(() => mode = m)),
        if (isEdit) ...[
          const SizedBox(height: 8),
          const Text(
            'Is entry aur galle ki linked entry dono apne aap sync rahengi.',
            style: TextStyle(fontSize: 11, color: kMuted),
          ),
        ],
        const SizedBox(height: 14),
        bigButton(isEdit ? 'Update' : 'Save', color, _save),
      ],
    );
  }
}

// ===========================================================================
// 15. MORE TAB
// ===========================================================================
class MoreTab extends StatelessWidget {
  final Store store;
  final LendingStore lend;
  const MoreTab({super.key, required this.store, required this.lend});

  Widget _tile(BuildContext context, IconData icon, String title, String sub,
      Widget page) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          dense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          leading: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: kPrimary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: kPrimary, size: 19),
          ),
          title: Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          subtitle: Text(sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: kMuted)),
          trailing: const Icon(Icons.chevron_right, size: 18, color: kMuted),
          onTap: () =>
              Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final low = store.lowStock.length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
      children: [
        _tile(context, Icons.inventory_2_outlined, 'Stock',
            low > 0 ? '$low item kam hain' : 'Maida, cheese, sauce...',
            StockPage(store: store)),
        _tile(context, Icons.badge_outlined, 'Staff & Salary',
            'Hazri aur salary hisab', StaffPage(store: store)),
               _tile(context, Icons.receipt_long_outlined, 'Quick Bill / Estimate',
            'Customer ke liye PDF bill banayein', BillMakerPage(store: store)),
        _tile(context, Icons.restaurant_menu_outlined, 'Menu & Daam',
            'Item wise bikri ke liye', MenuPage(store: store)),
        _tile(context, Icons.autorenew, 'Monthly Kharcha',
            'Rent, salary auto-add', RecurringPage(store: store)),
        _tile(context, Icons.fact_check_outlined, 'Din Close / Galla',
            'Roz shaam ko cash milao', DayClosePage(store: store)),
                _tile(context, Icons.handshake_outlined, 'Settlement History',
            'Kab, kisne, kitna settle kiya', SettleHistoryPage(store: store)),
            _tile(
          context,
          Icons.notifications_active_outlined,
          'Bulk Reminders',
          'Baaki wale customers ko WhatsApp reminder',
          BulkReminderPage(store: store, lend: lend),
        ),
        _tile(context, Icons.history, 'Activity Log', 'Kisne kab kya badla',
            AuditPage(store: store)),
        StatefulBuilder(
          builder: (ctx, setTileState) {
            final loggedIn = AuthService.instance.isLoggedIn;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  dense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                  leading: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: (loggedIn ? kGreen : kPrimary)
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      loggedIn
                          ? Icons.cloud_done_outlined
                          : Icons.cloud_outlined,
                      color: loggedIn ? kGreen : kPrimary,
                      size: 19,
                    ),
                  ),
                  title: Text(
                    loggedIn
                        ? 'Cloud Account (Connected)'
                        : 'Cloud Account (Google Login)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    loggedIn
                        ? AuthService.instance.currentEmail
                        : 'Google se login karke backup & sync chalu karein',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: kMuted),
                  ),
                  trailing:
                      const Icon(Icons.chevron_right, size: 18, color: kMuted),
                  onTap: () async {
                    await Navigator.push(
                      ctx,
                      MaterialPageRoute(
                        builder: (pageCtx) => LoginPage(
                          onSkipOffline: () => Navigator.pop(pageCtx),
                        ),
                      ),
                    );
                    if (ctx.mounted) setTileState(() {});
                  },
                ),
              ),
            );
          },
        ),
        _tile(context, Icons.backup_outlined, 'Backup / Restore',
            'WhatsApp / Drive par file backup', BackupPage(store: store, lend: lend)),
        _tile(context, Icons.settings_outlined, 'Settings',
            'Dukaan, partners, share, PIN, theme', SettingsPage(store: store)),
      ],
    );
  }
}

// ===========================================================================
// 16. STOCK / MENU
// ===========================================================================
class StockPage extends StatelessWidget {
  final Store store;
  const StockPage({super.key, required this.store});

  Future<void> _edit(BuildContext context, StockItem? s) async {
    final r = await multiPrompt(
      context,
      s == null ? 'Naya Stock Item' : 'Stock Edit',
      [
        FieldSpec('Naam (jaise Maida)', initial: s?.name ?? ''),
        FieldSpec('Unit (kg, packet, pcs)', initial: s?.unit ?? ''),
        FieldSpec('Abhi kitna hai',
            initial: s == null ? '' : plainAmount(s.qty), number: true),
        FieldSpec('Alert limit',
            initial: s == null ? '' : plainAmount(s.minQty), number: true),
      ],
    );
    if (r == null || r[0].isEmpty) return;
    store.upsertStock(StockItem(
      id: s?.id ?? newId(),
      name: r[0],
      unit: r[1],
      qty: parseAmount(r[2]) ?? 0,
      minQty: parseAmount(r[3]) ?? 0,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final items = [...store.stock]..sort((a, b) {
            final c = (a.low ? 0 : 1).compareTo(b.low ? 0 : 1);
            return c != 0 ? c : a.name.compareTo(b.name);
          });
        return Scaffold(
          appBar: AppBar(title: const Text('Stock')),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(context, null),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Item jodo', style: TextStyle(fontSize: 13)),
          ),
          body: items.isEmpty
              ? emptyState(Icons.inventory_2_outlined, 'Abhi koi stock nahi',
                  'Maida, cheese, sauce jaisa saaman jodein')
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 90),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final s = items[i];
                    final c = s.low ? kCoral : kGreen;
                    return DeletableCard(
                      dismissKey: ValueKey(s.id),
                      confirm: () => confirmDialog(context, 'Hatayein?',
                          '${s.name} stock list se hat jayega.'),
                      onDelete: () => store.removeStock(s.id),
                      child: ListTile(
                        dense: true,
                        onTap: () => _edit(context, s),
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(s.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600)),
                            ),
                            editHint(),
                          ],
                        ),
                        subtitle: Text(
                          'Alert: ${plainAmount(s.minQty)} ${s.unit}',
                          style: TextStyle(
                              fontSize: 11, color: s.low ? c : kMuted),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 32),
                              icon: const Icon(Icons.remove_circle_outline,
                                  size: 20),
                              onPressed: () => store.adjustStock(s.id, -1),
                            ),
                            Text('${plainAmount(s.qty)} ${s.unit}',
                                style: numStyle(13, c)),
                            IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 32),
                              icon: const Icon(Icons.add_circle_outline,
                                  size: 20),
                              onPressed: () => store.adjustStock(s.id, 1),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

class MenuPage extends StatelessWidget {
  final Store store;
  const MenuPage({super.key, required this.store});

  Future<void> _edit(BuildContext context, MenuDish? d) async {
    final r = await multiPrompt(
      context,
      d == null ? 'Naya Item' : 'Item Edit',
      [
        FieldSpec('Naam (jaise Margherita)', initial: d?.name ?? ''),
        FieldSpec('Daam (₹)',
            initial: d == null ? '' : plainAmount(d.price), number: true),
      ],
    );
    if (r == null || r[0].isEmpty) return;
    final price = parseAmount(r[1]);
    if (price == null || price <= 0) {
      if (context.mounted) snack(context, 'Sahi daam daalein');
      return;
    }
    store.upsertMenu(MenuDish(id: d?.id ?? newId(), name: r[0], price: price));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final items = [...store.menu]..sort((a, b) => a.name.compareTo(b.name));
        return Scaffold(
          appBar: AppBar(title: const Text('Menu & Daam')),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(context, null),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Item jodo', style: TextStyle(fontSize: 13)),
          ),
          body: items.isEmpty
              ? emptyState(Icons.local_pizza_outlined, 'Abhi koi item nahi',
                  'Item jodne par bikri entry mein select kar sakte hain')
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 90),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final d = items[i];
                    return DeletableCard(
                      dismissKey: ValueKey(d.id),
                      confirm: () => confirmDialog(context, 'Hatayein?',
                          '${d.name} menu se hat jayega.'),
                      onDelete: () => store.removeMenu(d.id),
                      child: ListTile(
                        dense: true,
                        onTap: () => _edit(context, d),
                        title: Text(d.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(money(d.price), style: numStyle(14, kPrimary)),
                            editHint(),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

// ===========================================================================
// 17. STAFF (Overflow Fixed)
// ===========================================================================
class PayChoice {
  final double amount;
  final PaymentMode mode;
  PayChoice(this.amount, this.mode);
}

class _SalaryDialog extends StatefulWidget {
  final String name;
  final double initial;
  const _SalaryDialog({required this.name, required this.initial});

  @override
  State<_SalaryDialog> createState() => _SalaryDialogState();
}

class _SalaryDialogState extends State<_SalaryDialog> {
  late final TextEditingController c =
      TextEditingController(text: plainAmount(widget.initial));

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  void _done(PaymentMode m) {
    final v = parseAmount(c.text);
    if (v == null || v <= 0) {
      snack(context, 'Sahi amount daalein');
      return;
    }
    Navigator.pop(context, PayChoice(v, m));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Salary do: ${widget.name}',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: appInput(context, 'Amount (₹)'),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton.tonal(
            onPressed: () => _done(PaymentMode.upi), child: const Text('UPI')),
        FilledButton(
            onPressed: () => _done(PaymentMode.cash),
            child: const Text('Cash')),
      ],
    );
  }
}

class StaffPage extends StatefulWidget {
  final Store store;
  const StaffPage({super.key, required this.store});

  @override
  State<StaffPage> createState() => _StaffPageState();
}

class _StaffPageState extends State<StaffPage> {
  Store get store => widget.store;
  DateTime _date = DateTime.now();

  Future<void> _edit(Staff? s) async {
    final r = await multiPrompt(
      context,
      s == null ? 'Naya Staff' : 'Staff Edit',
      [
        FieldSpec('Naam', initial: s?.name ?? ''),
        FieldSpec('Mahine ki salary (₹)',
            initial: s == null ? '' : plainAmount(s.salary), number: true),
      ],
    );
    if (r == null || r[0].isEmpty) return;
    final sal = parseAmount(r[1]);
    if (sal == null || sal <= 0) {
      if (mounted) snack(context, 'Sahi salary daalein');
      return;
    }
    if (s == null) {
      store.upsertStaff(Staff(id: newId(), name: r[0], salary: sal));
    } else {
      s.name = r[0];
      s.salary = sal;
      store.commit();
    }
  }

  Future<void> _paySalary(Staff s, StaffMonth m) async {
    final r = await showDialog<PayChoice>(
      context: context,
      builder: (_) => _SalaryDialog(
        name: s.name,
        initial: m.payable > 0 ? m.payable.roundToDouble() : 0,
      ),
    );
    if (r == null) return;
    store.paySalary(s, r.amount, r.mode, _date);
  }

  Future<void> _editPaid(Staff s, StaffMonth m) async {
    final r = await multiPrompt(
      context,
      'Diya hua salary: ${s.name} (${monthLabel(_date)})',
      [
        FieldSpec('Is mahine ab tak diya (₹) - sirf staff hisab',
            initial: plainAmount(m.paid), number: true),
      ],
    );
    if (r == null) return;
    final v = parseAmount(r[0]);
    if (v == null || v < 0) {
      if (mounted) snack(context, 'Sahi amount daalein');
      return;
    }
    store.setSalaryPaid(s, _date, v);
  }

  Widget _attendanceChips(Staff s, int? cur) {
    Widget chip(String label, int value) => pillChip(
          context: context,
          label: label,
          selected: cur == value,
          onTap: () =>
              store.setAttendance(s.id, _date, cur == value ? null : value),
        );
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [chip('Present', 2), chip('Half', 1), chip('Absent', 0)],
    );
  }

  Widget _staffCard(Staff s) {
    final m = store.staffMonth(s, _date);
    final cur = store.attendance[s.id]?[dateKey(_date)];
    return DeletableCard(
      dismissKey: ValueKey(s.id),
      bottom: 10,
      confirm: () =>
          confirmDialog(context, 'Hatayein?', '${s.name} hat jayega.'),
      onDelete: () => store.removeStaff(s.id),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: () => _edit(s),
              child: Row(
                children: [
                  Expanded(
                    child: Text(s.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 6),
                  Text('${money(s.salary)}/mo',
                      style: const TextStyle(fontSize: 12, color: kMuted)),
                  const SizedBox(width: 4),
                  const Icon(Icons.edit, size: 14, color: kMuted),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _attendanceChips(s, cur),
            const Divider(height: 18),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${monthLabel(_date)} • Baaki: ${money(m.payable)}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: m.payable > 0 ? kCoral : kGreen)),
                      const SizedBox(height: 4),
                      InkWell(
                        onTap: () => _editPaid(s, m),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text('Diya: ${money(m.paid)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 11, color: kMuted)),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.edit_outlined,
                                size: 12, color: kMuted),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: () => _paySalary(s, m),
                  child:
                      const Text('Salary do', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final today = DateTime.now();
        final isToday = sameDay(_date, today);
        return Scaffold(
          appBar: AppBar(title: const Text('Staff & Salary')),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(null),
            icon: const Icon(Icons.person_add_alt_1, size: 18),
            label: const Text('Staff jodo', style: TextStyle(fontSize: 13)),
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () => setState(() =>
                          _date = _date.subtract(const Duration(days: 1))),
                    ),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.calendar_today, size: 15),
                        label: Text('Hazri: ${dayLabel(_date)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12)),
                        onPressed: () async {
                          final p = await showDatePicker(
                            context: context,
                            initialDate: _date,
                            firstDate: DateTime(2020),
                            lastDate: today,
                          );
                          if (p != null) setState(() => _date = p);
                        },
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right),
                      onPressed: isToday
                          ? null
                          : () => setState(
                              () => _date = _date.add(const Duration(days: 1))),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: store.staff.isEmpty
                    ? emptyState(Icons.badge_outlined, 'Abhi koi staff nahi',
                        'Staff jodkar hazri aur salary rakhein')
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 90),
                        itemCount: store.staff.length,
                        itemBuilder: (context, i) => _staffCard(store.staff[i]),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ===========================================================================
// 18. RECURRING
// ===========================================================================
class RecurringPage extends StatelessWidget {
  final Store store;
  const RecurringPage({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('Monthly Kharcha')),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => showAppSheet<void>(
                context, (_) => RecurringSheet(store: store)),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Naya', style: TextStyle(fontSize: 13)),
          ),
          body: store.recurring.isEmpty
              ? emptyState(Icons.autorenew, 'Koi monthly kharcha nahi',
                  'Rent, salary jaisa kharcha har mahine auto-add hoga')
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 90),
                  itemCount: store.recurring.length,
                  itemBuilder: (context, i) {
                    final r = store.recurring[i];
                    return DeletableCard(
                      dismissKey: ValueKey(r.id),
                      confirm: () => confirmDialog(context, 'Hatayein?',
                          'Aage se ye kharcha auto-add nahi hoga.'),
                      onDelete: () => store.removeRecurring(r.id),
                      child: ListTile(
                        dense: true,
                        onTap: () => showAppSheet<void>(context,
                            (_) => RecurringSheet(store: store, existing: r)),
                        title: Text(r.category,
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          'Har mahine ${r.day} tareekh • ${r.mode == PaymentMode.cash ? 'Cash' : 'UPI'} • ${store.personName(r.paidBy)}',
                          style: const TextStyle(fontSize: 11, color: kMuted),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(money(r.amount), style: numStyle(14, kCoral)),
                            editHint(),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

class RecurringSheet extends StatefulWidget {
  final Store store;
  final Recurring? existing;
  const RecurringSheet({super.key, required this.store, this.existing});

  @override
  State<RecurringSheet> createState() => _RecurringSheetState();
}

class _RecurringSheetState extends State<RecurringSheet> {
  late final TextEditingController amountC;
  late final TextEditingController dayC;
  late final TextEditingController noteC;
  late String category;
  late String person;
  late PaymentMode mode;
  bool addNow = false;

  bool get isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    amountC =
        TextEditingController(text: ex == null ? '' : plainAmount(ex.amount));
    dayC = TextEditingController(text: ex == null ? '1' : '${ex.day}');
    noteC = TextEditingController(text: ex?.note ?? '');
    category = ex?.category ?? 'Rent';
    person = ex?.paidBy ?? kShop;
    mode = ex?.mode ?? PaymentMode.cash;
  }

  @override
  void dispose() {
    amountC.dispose();
    dayC.dispose();
    noteC.dispose();
    super.dispose();
  }

  void _save() {
    final amount = parseAmount(amountC.text);
    final day = int.tryParse(dayC.text.trim());
    if (amount == null || amount <= 0) {
      snack(context, 'Sahi amount daalein');
      return;
    }
    if (day == null || day < 1 || day > 28) {
      snack(context, 'Tareekh 1 se 28 ke beech daalein');
      return;
    }
    final store = widget.store;
    final ex = widget.existing;
    if (ex != null) {
      store.updateRecurring(Recurring(
        id: ex.id,
        category: category,
        amount: amount,
        day: day,
        paidBy: person,
        mode: mode,
        note: noteC.text.trim(),
        lastIdx: ex.lastIdx,
      ));
      Navigator.pop(context);
      return;
    }
    final nowIdx = monthIndex(DateTime.now());
    store.addRecurring(Recurring(
      id: newId(),
      category: category,
      amount: amount,
      day: day,
      paidBy: person,
      mode: mode,
      note: noteC.text.trim(),
      lastIdx: addNow ? nowIdx - 1 : nowIdx,
    ));
    var msg = '';
    if (addNow) {
      final n = store.applyRecurring();
      if (n == 0) {
        msg = 'Is mahine ki $day tareekh abhi aayi nahi, tareekh par add hoga';
      }
    }
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    nav.pop();
    if (msg.isNotEmpty) {
      messenger.showSnackBar(SnackBar(
        content: Text(msg, style: const TextStyle(fontSize: 13)),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cats = widget.store.catsFor(EntryType.expense).toList();
    if (!cats.contains(category)) cats.add(category);
    final ids = <String>[kShop, ...widget.store.partners.map((p) => p.id)];
    if (!ids.contains(person)) ids.add(person);
    return SheetFrame(
      title: isEdit ? 'Monthly Kharcha Edit' : 'Naya Monthly Kharcha',
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: cats
              .map((c) => pillChip(
                    context: context,
                    label: c,
                    selected: category == c,
                    onTap: () => setState(() => category = c),
                  ))
              .toList(),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: amountC,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: appInput(context, 'Amount (₹)'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: dayC,
          keyboardType: TextInputType.number,
          decoration: appInput(context, 'Tareekh (1-28)'),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: ids
              .map((p) => pillChip(
                    context: context,
                    label: widget.store.personName(p),
                    selected: person == p,
                    onTap: () => setState(() => person = p),
                  ))
              .toList(),
        ),
        const SizedBox(height: 10),
        cashUpiRow(context, mode, (m) => setState(() => mode = m),
            upiLabel: '📱 UPI'),
        const SizedBox(height: 10),
        TextField(
          controller: noteC,
          decoration: appInput(context, 'Note (Optional)'),
        ),
        if (!isEdit)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: addNow,
            onChanged: (v) => setState(() => addNow = v),
            title: const Text('Is mahine ka bhi abhi jodo',
                style: TextStyle(fontSize: 13)),
          )
        else
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Badlaav aage ke mahino par lagega. Jo entries ban chuki hain unhe Hisab List se edit karein.',
              style: TextStyle(fontSize: 11, color: kMuted),
            ),
          ),
        const SizedBox(height: 8),
        bigButton(isEdit ? 'Update' : 'Save', kPrimary, _save),
      ],
    );
  }
}

// ===========================================================================
// 19. DAY CLOSE (Date Edit) / AUDIT / BACKUP (WhatsApp & Drive File Export)
// ===========================================================================
class _EditCloseSheet extends StatefulWidget {
  final Store store;
  final DayClose close;
  const _EditCloseSheet({required this.store, required this.close});

  @override
  State<_EditCloseSheet> createState() => _EditCloseSheetState();
}

class _EditCloseSheetState extends State<_EditCloseSheet> {
  late final TextEditingController actualC =
      TextEditingController(text: plainAmount(widget.close.actualCash));
  late final TextEditingController noteC =
      TextEditingController(text: widget.close.note);
  late DateTime date = widget.close.date;

  @override
  void dispose() {
    actualC.dispose();
    noteC.dispose();
    super.dispose();
  }

  void _save() {
    final v = parseAmount(actualC.text);
    if (v == null || v < 0) {
      snack(context, 'Sahi amount daalein');
      return;
    }
    widget.store.updateClose(DayClose(
      id: widget.close.id,
      date: date,
      appCash: widget.close.appCash,
      actualCash: v,
      note: noteC.text.trim(),
      by: widget.close.by,
    ));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return SheetFrame(
      title: 'Din Close Edit',
      children: [
        TextField(
          controller: actualC,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: appInput(context, 'Galle mein asli cash (₹)', filled: true),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_today, size: 15),
              label: Text(formatDate(date), style: const TextStyle(fontSize: 12)),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 1)),
                );
                if (picked != null) {
                  setState(() {
                    date = DateTime(picked.year, picked.month, picked.day,
                        date.hour, date.minute);
                  });
                }
              },
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: noteC,
                decoration: appInput(context, 'Note (Optional)', filled: true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        bigButton('Update', kPrimary, _save),
      ],
    );
  }
}

class DayClosePage extends StatefulWidget {
  final Store store;
  const DayClosePage({super.key, required this.store});

  @override
  State<DayClosePage> createState() => _DayClosePageState();
}

class _DayClosePageState extends State<DayClosePage> {
  final actualC = TextEditingController();
  final noteC = TextEditingController();

  Store get store => widget.store;

  @override
  void dispose() {
    actualC.dispose();
    noteC.dispose();
    super.dispose();
  }

  void _editClose(DayClose c) {
    showAppSheet<void>(
        context, (_) => _EditCloseSheet(store: store, close: c));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final appCash = store.galla()[0];
        final actual = parseAmount(actualC.text);
        final diff = actual == null ? null : actual - appCash;
        return Scaffold(
          appBar: AppBar(title: const Text('Din Close / Galla')),
          body: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('App ke hisab se galle mein cash',
                          style: TextStyle(fontSize: 11, color: kMuted)),
                      const SizedBox(height: 2),
                      Text(money(appCash), style: numStyle(26, kPrimary)),
                      const SizedBox(height: 12),
                      TextField(
                        controller: actualC,
                        onChanged: (_) => setState(() {}),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: appInput(context, 'Galle mein asli cash (₹)'),
                      ),
                      if (diff != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          diff == 0
                              ? 'Hisab barabar hai ✅'
                              : diff > 0
                                  ? 'Cash ${money(diff)} ZYADA hai'
                                  : 'Cash ${money(-diff)} KAM hai',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: diff == 0 ? kGreen : kCoral),
                        ),
                      ],
                      const SizedBox(height: 10),
                      TextField(
                        controller: noteC,
                        decoration: appInput(context, 'Note (Optional)'),
                      ),
                      const SizedBox(height: 12),
                      bigButton(
                        'Din close karo',
                        kPrimary,
                        actual == null
                            ? null
                            : () {
                                store.addClose(DayClose(
                                  id: newId(),
                                  date: DateTime.now(),
                                  appCash: appCash,
                                  actualCash: actual,
                                  note: noteC.text.trim(),
                                  by: store.userName,
                                ));
                                actualC.clear();
                                noteC.clear();
                                setState(() {});
                                snack(context, 'Din close save ho gaya');
                              },
                        height: 44,
                      ),
                    ],
                  ),
                ),
              ),
              sectionTitle('Pichhle din (tap karke edit, swipe karke delete)'),
              for (final c in store.closes)
                DeletableCard(
                  dismissKey: ValueKey(c.id),
                  confirm: () => confirmDialog(
                      context, 'Hatayein?', 'Ye din-close record hat jayega.'),
                  onDelete: () => store.removeClose(c.id),
                  child: ListTile(
                    dense: true,
                    onTap: () => _editClose(c),
                    title: Text(formatDateTime(c.date),
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      'App: ${money(c.appCash)} | Asli: ${money(c.actualCash)}${c.note.isNotEmpty ? '\n${c.note}' : ''}',
                      style: const TextStyle(fontSize: 11, color: kMuted),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          c.diff == 0
                              ? 'Barabar'
                              : '${c.diff > 0 ? '+' : '-'}${money(c.diff.abs())}',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: c.diff == 0 ? kGreen : kCoral),
                        ),
                        editHint(),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class AuditPage extends StatelessWidget {
  final Store store;
  const AuditPage({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('Activity Log')),
          body: store.audit.isEmpty
              ? emptyState(Icons.history, 'Abhi koi activity nahi')
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: store.audit.length,
                  separatorBuilder: (_, __) => const Divider(),
                  itemBuilder: (context, i) {
                    final a = store.audit[i];
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title:
                          Text(a.text, style: const TextStyle(fontSize: 13)),
                      subtitle: Text('${a.user} • ${formatDateTime(a.time)}',
                          style: const TextStyle(fontSize: 11, color: kMuted)),
                    );
                  },
                ),
        );
      },
    );
  }
}

class BackupPage extends StatefulWidget {
  final Store store;
  final LendingStore lend;
  const BackupPage({super.key, required this.store, required this.lend});

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  final restoreC = TextEditingController();
  bool _busy = false;
  bool _loadingCloudTime = false;
  DateTime? _cloudBackupTime;
  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    _loadCloudTime();
  }

  @override
  void dispose() {
    restoreC.dispose();
    super.dispose();
  }

  List<String> _allPhotoNames() => {
        for (final c in widget.lend.collaterals) ...c.itemPhotos,
        for (final c in widget.lend.collaterals) ...c.docPhotos,
        for (final e in store.entries)
          if (e.photo.isNotEmpty) e.photo,
      }.toList();

  Future<void> _loadCloudTime() async {
    if (!AuthService.instance.isLoggedIn) {
      if (mounted) setState(() => _cloudBackupTime = null);
      return;
    }
    setState(() => _loadingCloudTime = true);
    try {
      final t = await SyncService.instance.fetchLastCloudBackupTime();
      if (mounted) setState(() => _cloudBackupTime = t);
    } catch (_) {
      // Offline hone par local UI chalta rahega
    } finally {
      if (mounted) setState(() => _loadingCloudTime = false);
    }
  }

  Future<void> _cloudUpload() async {
    setState(() => _busy = true);
    try {
      final res = await SyncService.instance.uploadBackup(
        shopData: store.fullMap(),
        lendingData: widget.lend.toMap(),
        photoNames: _allPhotoNames(),
      );
      store.markBackup('Cloud backup upload kiya');
      AutoBackupService.instance.markSyncedAt(res.updatedAt);
      if (!mounted) return;
      setState(() => _cloudBackupTime = res.updatedAt);
      final photoMsg = res.photosFailed > 0
          ? ' (${res.photosSynced} nayi photos upload, ${res.photosFailed} fail)'
          : (res.photosSynced > 0 ? ' (${res.photosSynced} nayi photos upload)' : '');
      snack(context, 'Cloud backup save ho gaya$photoMsg');
    } catch (e) {
      if (mounted) {
        snack(
          context,
          'Cloud upload fail: ${e.toString().replaceFirst('Exception: ', '')}',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cloudRestore() async {
    final ok = await confirmDialog(
      context,
      'Cloud se Restore karein?',
      'Phone ka abhi ka Dukaan aur लेन-देन data cloud wale backup se badal jayega.',
      yes: 'Haan, restore karo',
    );
    if (!ok || !mounted) return;

    setState(() => _busy = true);
    try {
      final data = await SyncService.instance.downloadBackup();
      if (!mounted) return;
      if (data == null) {
        snack(context, 'Is Gmail par abhi koi cloud backup nahi mila');
        return;
      }

      if (data.shopData.isNotEmpty) {
        final err = store.restoreFrom(jsonEncode(data.shopData));
        if (err != null) {
          snack(context, err);
          return;
        }
      }

      if (data.lendingData.isNotEmpty) {
        widget.lend.applyMap(data.lendingData);
        widget.lend.commit();
        await widget.lend.flushSave();
      }
      AutoBackupService.instance.markSyncedAt(data.updatedAt);

      final photos =
          await SyncService.instance.downloadMissingPhotos(_allPhotoNames());
      if (!mounted) return;
      setState(() => _cloudBackupTime = data.updatedAt);
      final photoMsg = photos.failed > 0
          ? ' (${photos.synced} photos aayi, ${photos.failed} nahi mili)'
          : (photos.synced > 0 ? ' (${photos.synced} photos download hui)' : '');
      snack(context, 'Cloud se restore ho gaya$photoMsg');
    } catch (e) {
      if (mounted) {
        snack(
          context,
          'Cloud restore fail: ${e.toString().replaceFirst('Exception: ', '')}',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

    Future<void> _export({bool json = true, bool excel = true, bool pdf = true}) async {
    setState(() => _busy = true);
    try {
      final dir = await getTemporaryDirectory();
      final now = DateTime.now();
      final stamp = '${now.year}-${two(now.month)}-${two(now.day)}';
      final files = <XFile>[];

            if (json) {
        final f = File('${dir.path}/munim_backup_$stamp.zip');
        await f.writeAsBytes(await buildZipBackup(store, widget.lend));
        files.add(XFile(f.path));
      }
      if (excel) {
        final bytes = buildExcelBytes(store);
        if (bytes != null) {
          final f = File('${dir.path}/munim_report_$stamp.xlsx');
          await f.writeAsBytes(bytes);
          files.add(XFile(f.path));
        }
      }
      if (pdf) {
        final bytes = await buildPdfBytes(store);
        final f = File('${dir.path}/munim_report_$stamp.pdf');
        await f.writeAsBytes(bytes);
        files.add(XFile(f.path));
      }
      if (files.isEmpty) return;

      await Share.shareXFiles(
        files,
        subject: '${store.shopName} Backup (${formatDate(now)})',
        text: '${store.shopName} ka backup aur report — safe jagah save karein.',
      );
      if (json) store.markBackup('Backup + report share kiya');
    } catch (e) {
      if (mounted) snack(context, 'File share nahi ho paayi: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importFile() async {
    setState(() => _busy = true);
    try {
           final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
                allowedExtensions: ['zip', 'json', 'txt'],
      );
      if (res == null || res.files.isEmpty) return;
      final path = res.files.single.path;
      if (path == null) return;
            final bytes = await File(path).readAsBytes();
      if (!mounted) return;
      final ok = await confirmDialog(
        context,
        'File se Restore karein?',
        'Abhi ka saara data chuni hui backup file se badal jayega.',
        yes: 'Haan, restore karo',
      );
      if (!ok || !mounted) return;
            final err = await restoreBackupBytes(store, widget.lend, bytes);
      if (!mounted) return;
      snack(context, err ?? 'File se restore ho gaya ✅');
    } catch (e) {
      if (mounted) snack(context, 'File padhne mein dikkat aayi: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreText() async {
    final text = restoreC.text.trim();
    if (text.isEmpty) {
      snack(context, 'Pehle backup text paste karein');
      return;
    }
    final ok = await confirmDialog(
      context,
      'Restore karein?',
      'Abhi ka saara data backup wale data se badal jayega.',
      yes: 'Haan, restore karo',
    );
    if (!ok || !mounted) return;
        final err = await restoreBackupBytes(store, widget.lend, utf8.encode(text));
    if (!mounted) return;
    if (err != null) {
      snack(context, err);
    } else {
      restoreC.clear();
      snack(context, 'Restore ho gaya ✅');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final lb = store.lastBackup;
        final loggedIn = AuthService.instance.isLoggedIn;
        return Scaffold(
          appBar: AppBar(title: const Text('Backup / Restore')),
          body: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Card(
                child: ListTile(
                  leading: const Icon(
                    Icons.groups_2_outlined,
                    color: Color(0xFF7B4B2A),
                  ),
                  title: const Text(
                    'Shared Dukaan & Partners',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Invite code banayein ya partner dukaan join karein',
                    style: TextStyle(fontSize: 11, color: kMuted),
                 ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => JoinBusinessPage(
                          initialShopName: store.shopName,
                          localPartners: store.partners
                              .map(
                                (p) => LocalPartnerInfo(
                                  id: p.id,
                                  name: p.name,
                                  pct: p.pct,
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    );
                    await store.initCloudSync();
                  },
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            loggedIn
                                ? Icons.cloud_done_outlined
                                : Icons.cloud_off_outlined,
                            size: 18,
                            color: loggedIn ? kGreen : kMuted,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Cloud Backup (Supabase)',
                              style: TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      if (!loggedIn) ...[
                        const Text(
                          'Cloud backup & restore ke liye pehle Google se login karein.',
                          style: TextStyle(fontSize: 11, color: kMuted),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: FilledButton.icon(
                            icon: const Icon(Icons.login_rounded, size: 18),
                            label: const Text('Google se Login Karein'),
                            onPressed: _busy
                                ? null
                                : () async {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (ctx) => LoginPage(
                                          onSkipOffline: () =>
                                              Navigator.pop(ctx),
                                        ),
                                      ),
                                    );
                                    if (!mounted) return;
                                    setState(() {});
                                    await _loadCloudTime();
                                  },
                          ),
                        ),
                      ] else ...[
                        Text(
                          AuthService.instance.currentEmail,
                          style: const TextStyle(fontSize: 11, color: kGreen),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _loadingCloudTime
                              ? 'Cloud backup check ho raha hai...'
                              : (_cloudBackupTime == null
                                  ? 'Cloud par abhi koi backup nahi hai'
                                  : 'Aakhri cloud backup: ${formatDateTime(_cloudBackupTime!)}'),
                          style: const TextStyle(fontSize: 11, color: kMuted),
                        ),
                        const SizedBox(height: 4),
                        ValueListenableBuilder<String>(
                          valueListenable: AutoBackupService.instance.status,
                          builder: (context, st, _) {
                            final msg = switch (st) {
                              'pending' =>
                                'Auto-backup queue mein hai (~15s mein upload)',
                              'syncing' => 'Auto-backup chal raha hai...',
                              'synced' => 'Auto-backup sync hai',
                              'conflict' =>
                                'Doosre phone par naya backup mila — pehle Restore ya Upload karein',
                              'error' =>
                                'Auto-backup fail (offline?) — agli baar retry hoga',
                              _ =>
                                'Auto-backup chalu hai (har change ke 15s baad)',
                            };
                            final col = switch (st) {
                              'synced' => kGreen,
                              'conflict' || 'error' => Colors.orange.shade800,
                              _ => kMuted,
                            };
                            return Text(
                              msg,
                              style: TextStyle(fontSize: 11, color: col),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: FilledButton.icon(
                            icon: const Icon(Icons.cloud_upload_outlined,
                                size: 18),
                            label: Text(_busy
                                ? 'Sync ho raha hai...'
                                : 'Cloud par Upload Karein'),
                            onPressed: _busy ? null : _cloudUpload,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.cloud_download_outlined,
                                size: 18),
                            label: const Text('Cloud se Restore Karein'),
                            onPressed: _busy ? null : _cloudRestore,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('File Backup (WhatsApp / Drive)',
                          style: TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(
                        lb == null
                            ? 'Abhi tak backup nahi liya'
                            : 'Aakhri backup: ${formatDateTime(lb)}',
                        style: const TextStyle(fontSize: 11, color: kMuted),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: FilledButton.icon(
                          icon: const Icon(Icons.share_outlined, size: 18),
                          label: const Text('Sirf Backup Bhejein'),
                          onPressed: _busy
                              ? null
                              : () => _export(excel: false, pdf: false),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: FilledButton.icon(
                          icon: const Icon(Icons.share_outlined, size: 18),
                          label: const Text('Backup + Excel + PDF Bhejein'),
                          onPressed: _busy ? null : () => _export(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.upload_file, size: 18),
                          label: const Text('File se Restore (zip / json)'),
                          onPressed: _busy ? null : _importFile,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _busy
                                  ? null
                                  : () => _export(json: false, pdf: false),
                              child: const Text('Sirf Excel'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _busy
                                  ? null
                                  : () => _export(json: false, excel: false),
                              child: const Text('Sirf PDF'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Copy-Paste Backup (Backup Option)',
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        height: 42,
                        child: FilledButton.tonalIcon(
                          icon: const Icon(Icons.copy, size: 16),
                          label: const Text('Backup Text Copy Karo'),
                          onPressed: () async {
                            await Clipboard.setData(
                                                                ClipboardData(
                                    text: jsonEncode({
                              ...store.fullMap(),
                              'lending': widget.lend.toMap(),
                            })));
                            store.markBackup('Backup copy kiya');
                            if (context.mounted) {
                              snack(context, 'Backup text copy ho gaya');
                            }
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: restoreC,
                        maxLines: 3,
                        minLines: 2,
                        style: const TextStyle(fontSize: 12),
                        decoration: InputDecoration(
                          hintText: '{"app":"apna_pizza_corner", ...',
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () async {
                                final d = await Clipboard.getData(
                                    Clipboard.kTextPlain);
                                if (d?.text != null) restoreC.text = d!.text!;
                              },
                              child: const Text('Paste'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                  backgroundColor: kCoral),
                              onPressed: _restoreText,
                              child: const Text('Restore'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ===========================================================================
// 20. SETTINGS (Partners + Share + Recovery Code on PIN)
// ===========================================================================
class ShareSheet extends StatefulWidget {
  final Store store;
  const ShareSheet({super.key, required this.store});

  @override
  State<ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<ShareSheet> {
  late final Map<String, TextEditingController> cs = {
    for (final p in widget.store.partners)
      p.id: TextEditingController(text: plainAmount(p.pct)),
  };

  @override
  void dispose() {
    for (final c in cs.values) {
      c.dispose();
    }
    super.dispose();
  }

  double get _total {
    var t = 0.0;
    for (final c in cs.values) {
      t += parseAmount(c.text) ?? 0;
    }
    return t;
  }

  bool get _ok =>
      (_total - 100).abs() < 0.01 &&
      cs.values.every((c) => (parseAmount(c.text) ?? -1) >= 0);

  void _equal() {
    final ps = widget.store.partners;
    final eq = Store.equalShares(ps.length);
    for (var i = 0; i < ps.length; i++) {
      cs[ps[i].id]!.text = plainAmount(eq[i]);
    }
    setState(() {});
  }

  void _save() {
    widget.store.setShares({
      for (final e in cs.entries) e.key: parseAmount(e.value.text) ?? 0,
    });
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final total = _total;
    final ok = _ok;
    return SheetFrame(
      title: 'Share badlein',
      children: [
        for (final p in widget.store.partners)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextField(
              controller: cs[p.id],
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: appInput(context, '${p.name} (%)'),
            ),
          ),
        Row(
          children: [
            Expanded(
              child: Text(
                'Total: ${plainAmount(double.parse(total.toStringAsFixed(2)))}%'
                '${ok ? '' : '  (100 hona chahiye)'}',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: ok ? kGreen : kCoral),
              ),
            ),
            OutlinedButton(
              onPressed: _equal,
              child:
                  const Text('Barabar baantein', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        const SizedBox(height: 14),
        bigButton('Save', kPrimary, ok ? _save : null),
      ],
    );
  }
}

class SettingsPage extends StatefulWidget {
  final Store store;
  const SettingsPage({super.key, required this.store});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Store get store => widget.store;

  Future<void> _rename(
      String title, String current, void Function(String) set) async {
    final v = await promptText(context, title, label: title, initial: current);
    if (v != null && v.isNotEmpty) set(v);
  }

  Future<void> _addPartner() async {
    final v = await promptText(context, 'Naye partner ka naam', label: 'Naam');
    if (v == null || v.isEmpty) return;
    store.addPartner(v);
    if (mounted) {
      snack(context,
          'Share barabar baant diya. "Share badlein" se badal sakte hain.');
    }
  }

  Future<void> _deletePartner(Partner p) async {
    final others = store.partners.where((x) => x.id != p.id).toList();
    if (others.isEmpty) {
      snack(context, 'Kam se kam 1 partner rehna chahiye');
      return;
    }
    if (store.partnerInUse(p.id)) {
      final to = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text('${p.name} ki entries kisko dein?',
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          children: [
            for (final o in others)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, o.id),
                child: Text(o.name),
              ),
          ],
        ),
      );
      if (to == null) return;
      store.reassignPartner(p.id, to);
    } else {
      final ok = await confirmDialog(
        context,
        'Partner hatayein?',
        '${p.name} hat jayega aur baaki partners mein share barabar baant diya jayega.',
      );
      if (!ok) return;
    }
    final err = store.removePartner(p.id);
    if (!mounted) return;
    snack(context, err ?? 'Partner hata diya. Share barabar baant diya.');
  }

  Future<void> _setPin() async {
    if (store.hasPin) {
      final cur = await promptText(context, 'Purana PIN', pin: true);
      if (cur == null) return;
      if (!store.checkPin(cur)) {
        if (mounted) snack(context, 'Galat PIN');
        return;
      }
    }
    if (!mounted) return;
    final a = await promptText(context, 'Naya PIN (4 ank)', pin: true);
    if (a == null || a.length != 4) {
      if (mounted && a != null) snack(context, 'PIN 4 ank ka hona chahiye');
      return;
    }
    if (!mounted) return;
    final b = await promptText(context, 'PIN dobara daalein', pin: true);
    if (b != a) {
      if (mounted && b != null) snack(context, 'Dono PIN alag hain');
      return;
    }
    final recoveryCode = store.setPin(a);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('PIN Set Ho Gaya 🔐',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ye Recovery Code safe jagah likh lein. Agar kabhi PIN bhool gaye to isse bina data gawaye unlock ho jayega:',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: kPrimary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: kPrimary.withValues(alpha: 0.3)),
              ),
              child: SelectableText(
                recoveryCode,
                textAlign: TextAlign.center,
                style: numStyle(20, kPrimary),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: recoveryCode));
              snack(context, 'Recovery code copy ho gaya');
            },
            child: const Text('Copy Code'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Save Kar Liya'),
          ),
        ],
      ),
    );
  }

  Future<void> _removePin() async {
    final cur = await promptText(context, 'PIN daalein', pin: true);
    if (cur == null) return;
    if (!store.checkPin(cur)) {
      if (mounted) snack(context, 'Galat PIN');
      return;
    }
    store.removePin();
    if (mounted) snack(context, 'PIN lock hata diya');
  }

  Future<void> _clearData() async {
    if (store.hasPin) {
      final cur = await promptText(context, 'PIN daalein', pin: true);
      if (cur == null || !store.checkPin(cur)) {
        if (mounted && cur != null) snack(context, 'Galat PIN');
        return;
      }
    }
    if (!mounted) return;
    final ok = await confirmDialog(
      context,
      'Saari entries hatayein?',
      'Saari entries, khata aur din-close record hat jayenge.',
      yes: 'Haan, hatao',
    );
    if (ok) {
      store.clearTransactions();
      if (mounted) snack(context, 'Data hata diya gaya');
    }
  }

  Widget _partnersCard() {
    final total = double.parse(store.totalPct.toStringAsFixed(2));
    final ok = (total - 100).abs() < 0.01;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Partners',
                    style:
                        TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                Text('Total ${plainAmount(total)}%',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: ok ? kGreen : kCoral)),
              ],
            ),
            const SizedBox(height: 4),
            for (final p in store.partners)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(p.name, style: const TextStyle(fontSize: 13)),
                subtitle: Text('Share: ${plainAmount(p.pct)}%',
                    style: const TextStyle(fontSize: 11, color: kMuted)),
                onTap: () => _rename('Partner ka naam', p.name,
                    (v) => store.renamePartner(p.id, v)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.edit, size: 16),
                    IconButton(
                      icon: const Icon(Icons.delete_outline,
                          size: 19, color: kCoral),
                      onPressed: () => _deletePartner(p),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.person_add_alt_1, size: 16),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Partner jodo',
                          style: TextStyle(fontSize: 12)),
                    ),
                    onPressed: _addPartner,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.pie_chart_outline, size: 16),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Share badlein',
                          style: TextStyle(fontSize: 12)),
                    ),
                    onPressed: () => showAppSheet<void>(
                        context, (_) => ShareSheet(store: store)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          body: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Card(
                child: ListTile(
                  dense: true,
                  title: const Text('Dukaan ka naam',
                      style: TextStyle(fontSize: 13)),
                  subtitle: Text(store.shopName,
                      style: const TextStyle(fontSize: 12, color: kMuted)),
                  trailing: const Icon(Icons.edit, size: 16),
                  onTap: () => _rename(
                      'Dukaan ka naam', store.shopName, store.setShopName),
                ),
              ),
              const SizedBox(height: 10),
              Card(
                child: ListTile(
                  dense: true,
                  title: const Text('UPI ID (Payment Link ke liye)',
                      style: TextStyle(fontSize: 13)),
                  subtitle: Text(
                    store.upiId.isEmpty
                        ? 'Set nahi hai (jaise: name@ybl)'
                        : store.upiId,
                    style: const TextStyle(fontSize: 12, color: kMuted),
                  ),
                  trailing: const Icon(Icons.edit, size: 16),
                  onTap: () async {
                    final v = await promptText(
                      context,
                      'UPI ID',
                      label: 'jaise: apnapizza@ybl',
                      initial: store.upiId,
                    );
                    if (v != null) store.setUpiId(v);
                  },
                ),
              ),
              const SizedBox(height: 10),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      dense: true,
                      title: const Text('Dukaan ka Phone (Bill ke liye)',
                          style: TextStyle(fontSize: 13)),
                      subtitle: Text(
                        store.shopPhone.isEmpty
                            ? 'Set nahi hai'
                            : store.shopPhone,
                        style: const TextStyle(fontSize: 12, color: kMuted),
                      ),
                      trailing: const Icon(Icons.edit, size: 16),
                      onTap: () async {
                        final v = await promptText(
                          context,
                          'Dukaan ka Phone',
                          label: '10-digit mobile number',
                          initial: store.shopPhone,
                        );
                        if (v != null) store.setShopPhone(v);
                      },
                    ),
                    const Divider(),
                    ListTile(
                      dense: true,
                      title: const Text('Dukaan ka Address (Bill ke liye)',
                          style: TextStyle(fontSize: 13)),
                      subtitle: Text(
                        store.shopAddress.isEmpty
                            ? 'Set nahi hai'
                            : store.shopAddress,
                        style: const TextStyle(fontSize: 12, color: kMuted),
                      ),
                      trailing: const Icon(Icons.edit, size: 16),
                      onTap: () async {
                        final v = await promptText(
                          context,
                          'Dukaan ka Address',
                          label: 'Shop address',
                          initial: store.shopAddress,
                        );
                        if (v != null) store.setShopAddress(v);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _partnersCard(),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Theme',
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (final e in const [
                            MapEntry(0, 'Auto'),
                            MapEntry(1, 'Light'),
                            MapEntry(2, 'Dark'),
                          ]) ...[
                            if (e.key > 0) const SizedBox(width: 6),
                            Expanded(
                              child: pillChip(
                                context: context,
                                label: e.value,
                                selected: store.themeIdx == e.key,
                                onTap: () => store.setTheme(e.key),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      dense: true,
                      leading: Icon(store.hasPin ? Icons.lock : Icons.lock_open,
                          size: 19),
                      title: const Text('PIN lock',
                          style: TextStyle(fontSize: 13)),
                      subtitle: Text(store.hasPin ? 'Chalu hai' : 'Band hai',
                          style: const TextStyle(fontSize: 11, color: kMuted)),
                      trailing: FilledButton.tonal(
                        onPressed: _setPin,
                        child: Text(store.hasPin ? 'Badlein' : 'Lagayein',
                            style: const TextStyle(fontSize: 12)),
                      ),
                    ),
                    if (store.hasPin) ...[
                      const Divider(),
                      SwitchListTile(
                        dense: true,
                        secondary:
                            const Icon(Icons.fingerprint_rounded, size: 20),
                        title: const Text('Fingerprint Unlock',
                            style: TextStyle(fontSize: 13)),
                        subtitle: Text(
                            store.bioEnabled ? 'Chalu hai' : 'Band hai',
                            style:
                                const TextStyle(fontSize: 11, color: kMuted)),
                        value: store.bioEnabled,
                        onChanged: (v) => store.setBioEnabled(v),
                      ),
                      const Divider(),
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.lock_open, size: 19),
                        title: const Text('PIN hatayein',
                            style: TextStyle(fontSize: 13)),
                        onTap: _removePin,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Card(
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.delete_forever,
                      color: kCoral, size: 20),
                  title: const Text('Saari entries hatayein',
                      style: TextStyle(
                          fontSize: 13,
                          color: kCoral,
                          fontWeight: FontWeight.w600)),
                  onTap: _clearData,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
// ===========================================================================
// SETTLEMENT HISTORY
// ===========================================================================
class _BillItem {
  String name;
  double qty;
  double rate;
  _BillItem({required this.name, required this.qty, required this.rate});
  double get total => qty * rate;
}

class BillMakerPage extends StatefulWidget {
  final Store store;
  const BillMakerPage({super.key, required this.store});

  @override
  State<BillMakerPage> createState() => _BillMakerPageState();
}

class _BillMakerPageState extends State<BillMakerPage> {
  final custC = TextEditingController();
  final phoneC = TextEditingController();
  final itemC = TextEditingController();
  final qtyC = TextEditingController(text: '1');
  final rateC = TextEditingController();
  final discC = TextEditingController();

  bool isEstimate = false;
  bool isPaid = true;
  bool alsoAddSale = false;
  PaymentMode saleMode = PaymentMode.cash;
  bool _busy = false;
  final List<_BillItem> items = [];

  Store get store => widget.store;

  @override
  void dispose() {
    custC.dispose();
    phoneC.dispose();
    itemC.dispose();
    qtyC.dispose();
    rateC.dispose();
    discC.dispose();
    super.dispose();
  }

  double get _subTotal => items.fold<double>(0, (s, i) => s + i.total);
  double get _discount => parseAmount(discC.text) ?? 0;
  double get _grandTotal => math.max(0.0, _subTotal - _discount);

  void _addItem() {
    final name = itemC.text.trim();
    final qty = parseAmount(qtyC.text) ?? 1;
    final rate = parseAmount(rateC.text);
    if (name.isEmpty) {
      snack(context, 'Item ka naam daalein');
      return;
    }
    if (rate == null || rate <= 0 || qty <= 0) {
      snack(context, 'Sahi rate aur quantity daalein');
      return;
    }
    setState(() {
      items.add(_BillItem(name: name, qty: qty, rate: rate));
      itemC.clear();
      qtyC.text = '1';
      rateC.clear();
    });
  }

  void _addFromMenu(MenuDish d) {
    setState(() {
      final idx = items.indexWhere((x) => x.name == d.name && x.rate == d.price);
      if (idx >= 0) {
        items[idx].qty += 1;
      } else {
        items.add(_BillItem(name: d.name, qty: 1, rate: d.price));
      }
    });
  }

  Future<void> _generateAndShare() async {
    if (items.isEmpty) {
      snack(context, 'Kam se kam 1 item jodein');
      return;
    }
    setState(() => _busy = true);
    try {
      final now = DateTime.now();
      final docType = isEstimate ? 'ESTIMATE' : 'BILL / RECEIPT';
      final int? billNum = isEstimate ? null : store.nextBillNo();
      final bNo = billNum == null ? '' : 'Bill No: #$billNum  |  ';
      final cust = custC.text.trim();
      final phone = phoneC.text.trim();
      final doc = pw.Document(theme: await _pdfTheme());

      final rows = <List<String>>[
        for (var i = 0; i < items.length; i++)
          [
            '${i + 1}',
            items[i].name,
            plainAmount(items[i].qty),
            plainAmount(_r2(items[i].rate)),
            plainAmount(_r2(items[i].total)),
          ],
      ];

      doc.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (_) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(store.shopName,
                      style: pw.TextStyle(
                          fontSize: 20, fontWeight: pw.FontWeight.bold)),
                  if (store.shopPhone.isNotEmpty || store.shopAddress.isNotEmpty)
                    pw.Text(
                      [
                        if (store.shopPhone.isNotEmpty) 'Ph: ${store.shopPhone}',
                        if (store.shopAddress.isNotEmpty) store.shopAddress,
                      ].join('  |  '),
                      style: const pw.TextStyle(
                          fontSize: 9, color: PdfColors.grey700),
                    ),
                  pw.Text('${bNo}Date: ${formatDateTime(now)}',
                      style: const pw.TextStyle(fontSize: 9)),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 10, vertical: 5),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: PdfColors.grey600),
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Text(docType,
                        style: pw.TextStyle(
                            fontSize: 11, fontWeight: pw.FontWeight.bold)),
                  ),
                  if (!isEstimate) ...[
                    pw.SizedBox(height: 4),
                    pw.Text(
                      isPaid ? 'STATUS: PAID' : 'STATUS: UNPAID',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        color: isPaid ? PdfColors.green800 : PdfColors.red800,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          if (cust.isNotEmpty || phone.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text(
              'Customer: ${cust.isEmpty ? '-' : cust}${phone.isNotEmpty ? '  |  Phone: $phone' : ''}',
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
            ),
          ],
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: ['#', 'Item', 'Qty', 'Rate', 'Amount'],
            data: rows,
            headerStyle:
                pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            columnWidths: {
              0: const pw.FlexColumnWidth(0.7),
              1: const pw.FlexColumnWidth(4.5),
              2: const pw.FlexColumnWidth(1.2),
              3: const pw.FlexColumnWidth(1.6),
              4: const pw.FlexColumnWidth(1.8),
            },
            cellAlignments: {
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
              4: pw.Alignment.centerRight,
            },
          ),
          pw.SizedBox(height: 12),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                if (_discount > 0) ...[
                  pw.Text('Sub Total: ${_pm(_subTotal)}',
                      style: const pw.TextStyle(fontSize: 10)),
                  pw.Text('Discount: - ${_pm(_discount)}',
                      style: const pw.TextStyle(fontSize: 10)),
                  pw.SizedBox(height: 3),
                ],
                pw.Text('GRAND TOTAL: ${_pm(_grandTotal)}',
                    style: pw.TextStyle(
                        fontSize: 14, fontWeight: pw.FontWeight.bold)),
              ],
            ),
          ),
          if (store.upiId.isNotEmpty && (!isPaid || isEstimate)) ...[
            pw.SizedBox(height: 18),
            pw.Divider(color: PdfColors.grey400),
            pw.SizedBox(height: 6),
            pw.Text('UPI Payment ID: ${store.upiId}',
                style:
                    pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
          ],
          pw.SizedBox(height: 14),
          pw.Text('Dhanyavaad! Fir padharein.',
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
        ],
      ));

      final dir = await getTemporaryDirectory();
      final stamp = '${now.year}-${two(now.month)}-${two(now.day)}';
      final tag = cust.isEmpty ? 'bill' : _safeName(cust);
      final f = File('${dir.path}/${isEstimate ? 'estimate' : 'bill'}_${tag}_$stamp.pdf');
      await f.writeAsBytes(await doc.save());

      if (alsoAddSale && !isEstimate && isPaid && _grandTotal > 0) {
        store.addEntry(HisabEntry(
          id: newId(),
          type: EntryType.income,
          amount: _grandTotal,
          category: 'Daily Sale',
          note: cust.isEmpty ? 'Quick Bill #$billNum' : 'Bill #$billNum: $cust',
          paymentMode: saleMode,
          paidBy: kShop,
          createdBy: store.userName,
          date: now,
        ));
      }

      final upiBlock = (!isPaid || isEstimate)
          ? buildUpiReminderBlock(
              upiId: store.upiId,
              shopName: store.shopName,
              amount: _grandTotal,
              note: isEstimate ? 'Estimate' : 'Bill #$billNum Payment',
            )
          : '';
      await Share.shareXFiles(
        [XFile(f.path)],
        subject: '${store.shopName} - $docType (${formatDate(now)})',
        text:
            '${store.shopName} - $docType\nTotal: ${money(_grandTotal)}$upiBlock',
      );
    } catch (e) {
      if (mounted) snack(context, 'PDF nahi ban paayi: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Quick Bill / Estimate')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: pillChip(
                  context: context,
                  label: 'Bill / Receipt',
                  selected: !isEstimate,
                  onTap: () => setState(() => isEstimate = false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: pillChip(
                  context: context,
                  label: 'Estimate / Quote',
                  selected: isEstimate,
                  onTap: () => setState(() => isEstimate = true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  TextField(
                    controller: custC,
                    decoration: appInput(context, 'Customer ka naam (Optional)'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: phoneC,
                    keyboardType: TextInputType.phone,
                    decoration: appInput(context, 'Phone number (Optional)'),
                  ),
                ],
              ),
            ),
          ),
          if (store.menu.isNotEmpty) ...[
            sectionTitle('Menu se turant jodein (tap karein)'),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final d in store.menu)
                  pillChip(
                    context: context,
                    label: '${d.name} ₹${plainAmount(d.price)}',
                    selected: false,
                    onTap: () => _addFromMenu(d),
                  ),
              ],
            ),
          ],
          sectionTitle('Naya Item Jodein'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  TextField(
                    controller: itemC,
                    decoration: appInput(context, 'Item ka naam'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: qtyC,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: appInput(context, 'Qty'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: rateC,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: appInput(context, 'Rate (₹)'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _addItem,
                        child: const Text('+ Jodo'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (items.isNotEmpty) ...[
            sectionTitle('Bill Items (${items.length})'),
            for (var i = 0; i < items.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Card(
                  child: ListTile(
                    dense: true,
                    title: Text(items[i].name,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      '${plainAmount(items[i].qty)} × ${money(items[i].rate)}',
                      style: const TextStyle(fontSize: 11, color: kMuted),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(money(items[i].total),
                            style: numStyle(13, kPrimary)),
                        IconButton(
                          icon: const Icon(Icons.delete_outline,
                              size: 18, color: kCoral),
                          onPressed: () => setState(() => items.removeAt(i)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    TextField(
                      controller: discC,
                      onChanged: (_) => setState(() {}),
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: appInput(context, 'Discount (₹, Optional)'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Grand Total',
                            style: TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w700)),
                        Text(money(_grandTotal), style: numStyle(20, kGreen)),
                      ],
                    ),
                    if (!isEstimate) ...[
                      const Divider(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: pillChip(
                              context: context,
                              label: '✅ PAID',
                              selected: isPaid,
                              onTap: () => setState(() => isPaid = true),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: pillChip(
                              context: context,
                              label: '⏳ UNPAID',
                              selected: !isPaid,
                              onTap: () => setState(() {
                                isPaid = false;
                                alsoAddSale = false;
                              }),
                            ),
                          ),
                        ],
                      ),
                      if (isPaid) ...[
                        const SizedBox(height: 6),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          value: alsoAddSale,
                          onChanged: (v) => setState(() => alsoAddSale = v),
                          title: const Text('Aaya (Daily Sale) mein bhi jodo',
                              style: TextStyle(fontSize: 13)),
                        ),
                        if (alsoAddSale)
                          cashUpiRow(context, saleMode,
                              (m) => setState(() => saleMode = m)),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            bigButton(
              _busy
                  ? 'PDF ban rahi hai...'
                  : (isEstimate
                      ? 'PDF Estimate Share Karein'
                      : 'PDF Bill Share Karein'),
              kPrimary,
              _busy ? null : _generateAndShare,
              height: 48,
            ),
          ],
        ],
      ),
    );
  }
}

class SettleHistoryPage extends StatelessWidget {
  final Store store;
  const SettleHistoryPage({super.key, required this.store});

  Widget _kv(String k, String v, {Color? color, bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(k,
                style: const TextStyle(fontSize: 12, color: kMuted)),
          ),
          const SizedBox(width: 8),
          Text(v,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                  color: color)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final list = store.settles;
        return Scaffold(
          appBar: AppBar(title: const Text('Settlement History')),
          body: list.isEmpty
              ? emptyState(
                  Icons.handshake_outlined,
                  'Abhi koi settlement nahi hua',
                  'Home se "Settle" karne par yahan poora record dikhega')
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final r = list[i];
                    return DeletableCard(
                      dismissKey: ValueKey(r.id),
                      confirm: () => confirmDialog(
                          context,
                          'Settlement hatayein?',
                          'Is settlement ka record aur uski Nikaala/Poonji entries Hisab List se hat jayengi. Galla badlega.'),
                      onDelete: () => store.removeSettle(r.id),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Settlement (${r.period})',
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700)),
                            const SizedBox(height: 6),
                            _kv('Kab kiya', formatDateTime(r.time)),
                            _kv('Kisne kiya', r.by),
                            _kv('Entry date', formatDate(r.forDate)),
                            _kv('Mode',
                                r.mode == PaymentMode.cash ? 'Cash' : 'UPI'),
                            const Divider(height: 16),
                            _kv('Aaya', money(r.income)),
                            _kv('Kharcha', money(r.expense)),
                            const Divider(height: 16),
                            for (final l in r.lines)
                              _kv(
                                l.amount >= 0
                                    ? '${l.name} ko diya'
                                    : '${l.name} se liya',
                                money(l.amount.abs()),
                                color: l.amount >= 0 ? kAmber : kIndigo,
                                bold: true,
                              ),
                            const Divider(height: 16),
                            _kv('Galla pehle', money(r.gallaBefore)),
                            _kv('Galla baad mein', money(r.gallaAfter),
                                color: kPrimary, bold: true),
                            _kv('Cash baad mein', money(r.cashAfter)),
                            _kv('UPI baad mein', money(r.upiAfter)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}
// ===========================================================================
// REPORTS (Excel + PDF)
// ===========================================================================
String stmtDetail(Store store, HisabEntry e) {
  final b = StringBuffer('${typeLabel(e.type)}: ${e.category}');
  if (e.item.isNotEmpty) b.write(' (${e.item} x${plainAmount(e.qty)})');
  if (e.note.isNotEmpty) b.write(' - ${e.note}');
  final who = store.personName(e.paidBy);
  if (e.paidBy != kShop && e.type == EntryType.income) {
    b.write(' [paisa $who ke paas aaya, galla mein nahi]');
  } else if (e.paidBy != kShop && e.type == EntryType.expense) {
    b.write(' [$who ki jeb se, galla par asar nahi]');
  } else if (e.type == EntryType.drawing) {
    b.write(' [$who ne galle se nikaala]');
  } else if (e.type == EntryType.capital) {
    b.write(' [$who ne dukaan mein lagaya]');
  }
  return b.toString();
}
List<String> partnerPayLines(
    Store store, Summary s, String Function(double) fmt) {
  final names = <String>[];
  final bal = <double>[];
  for (final p in store.partners) {
    final f = (s.finalFor(p) * 100).round() / 100;
    if (f.abs() < 0.01) continue;
    names.add(p.name);
    bal.add(f);
  }
  final out = <String>[];
  while (true) {
    final d = bal.indexWhere((b) => b < -0.01);
    final c = bal.indexWhere((b) => b > 0.01);
    if (d < 0 || c < 0) break;
    final amt = math.min(-bal[d], bal[c]);
    out.add('${names[d]}, ${names[c]} ko ${fmt(amt)} dega');
    bal[d] += amt;
    bal[c] -= amt;
  }
  for (var i = 0; i < bal.length; i++) {
    if (bal[i] > 0.01) {
      out.add('${names[i]} ko galle se ${fmt(bal[i])} lena hai');
    } else if (bal[i] < -0.01) {
      out.add('${names[i]} ko galle mein ${fmt(-bal[i])} dena hai');
    }
  }
  if (out.isEmpty) out.add('Sab barabar hai, kisi ko kuch dena nahi');
  return out;
}
double _r2(double v) => (v * 100).round() / 100;
String _pm(double v) => money(v).replaceAll('₹', 'Rs ');

List<HisabEntry> _sortedEntries(Store store) =>
    [...store.entries]..sort((a, b) => a.date.compareTo(b.date));

List<int>? buildExcelBytes(Store store) {
  final ex = xl.Excel.createExcel();
  ex.rename('Sheet1', 'Summary');
  xl.CellValue t(String s) => xl.TextCellValue(s);
  xl.CellValue n(double v) => xl.DoubleCellValue(_r2(v));

  final g = store.galla();
  final all = store.summaryFor(store.entries);

  final sm = ex['Summary'];
  sm.appendRow([t('Dukaan'), t(store.shopName)]);
  sm.appendRow([t('Report banaya'), t(formatDateTime(DateTime.now()))]);
  sm.appendRow([t('')]);
  sm.appendRow([t('Galla Cash'), n(g[0])]);
  sm.appendRow([t('UPI / Bank'), n(g[1])]);
  sm.appendRow([t('Galla Total'), n(g[0] + g[1])]);
  sm.appendRow([t('Total Aaya'), n(all.income)]);
  sm.appendRow([t('Total Kharcha'), n(all.expense)]);
  sm.appendRow([t(all.net >= 0 ? 'Net Profit' : 'Net Loss'), n(all.net)]);
  sm.appendRow([t('Udhaar Lena'), n(store.totalReceivable())]);
  sm.appendRow([t('Udhaar Dena'), n(store.totalPayable())]);
  sm.appendRow([t('')]);
  sm.appendRow([t('Partner'), t('Share %'), t('Hisab (+ lena / - dena)')]);
  for (final p in store.partners) {
    sm.appendRow([t(p.name), n(p.pct), n(all.finalFor(p))]);
  }

    final en = ex['Statement'];
  en.appendRow([
    t('Date'), t('Detail'), t('Mode'), t('Amount'),
    t('Jama (galla mein aaya)'), t('Nikla (galla se gaya)'),
    t('Cash Balance'), t('UPI Balance'), t('Total Balance'), t('Entry kisne ki'),
  ]);
  var cash = 0.0;
  var upi = 0.0;
  var totIn = 0.0;
  var totOut = 0.0;
  en.appendRow([
    t(''), t('OPENING BALANCE'), t(''), t(''), t(''), t(''),
    n(0), n(0), n(0), t(''),
  ]);
  for (final e in _sortedEntries(store)) {
    final d = store.gallaSplit(e);
    cash += d[0];
    upi += d[1];
    final net = d[0] + d[1];
    if (net > 0.004) totIn += net;
    if (net < -0.004) totOut += -net;
    en.appendRow([
      t(formatDateTime(e.date)),
      t(stmtDetail(store, e)),
      t(e.paymentMode == PaymentMode.cash ? 'Cash' : 'UPI'),
      n(e.amount),
      net > 0.004 ? n(net) : t(''),
      net < -0.004 ? n(-net) : t(''),
      n(cash),
      n(upi),
      n(cash + upi),
      t(e.createdBy),
    ]);
  }
  en.appendRow([
    t(''), t('CLOSING BALANCE'), t(''), t(''),
    n(totIn), n(totOut), n(cash), n(upi), n(cash + upi), t(''),
  ]);

  final pt = ex['Partners'];
  pt.appendRow([
    t('Partner'), t('Share %'), t('Jeb se kharcha'),
    t('Paisa unke paas aaya'), t('Galle se nikaala'),
    t('Poonji lagayi'), t('Final hisab (+ lena / - dena)'),
  ]);
  var totPct = 0.0, totPocket = 0.0, totHeld = 0.0, totDraw = 0.0, totCap = 0.0, totFinal = 0.0;
  for (final p in store.partners) {
    final a = all.of(p.id);
    final f = all.finalFor(p);
    totPct += p.pct;
    totPocket += a.pocket;
    totHeld += a.held;
    totDraw += a.draw;
    totCap += a.cap;
    totFinal += f;
    pt.appendRow([
      t(p.name), n(p.pct), n(a.pocket), n(a.held), n(a.draw), n(a.cap), n(f),
    ]);
  }
  pt.appendRow([
    t('TOTAL'), n(totPct), n(totPocket), n(totHeld), n(totDraw), n(totCap), n(totFinal),
  ]);

    pt.appendRow([t('')]);
  pt.appendRow([t('Kisko kise dena hai')]);
  for (final l in partnerPayLines(store, all, money)) {
    pt.appendRow([t(l)]);
  }

  final kh = ex['Khata'];
  kh.appendRow([
    t('Party'), t('Type'), t('Date'), t('Entry'), t('Amount'), t('Note'),
    t('Balance baad mein'),
  ]);
  for (final p in store.parties) {
    final list = store.txns.where((x) => x.partyId == p.id).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    var bal = 0.0;
    for (final x in list) {
      bal += x.given ? x.amount : -x.amount;
      kh.appendRow([
        t(p.name),
        t(p.isCustomer ? 'Customer' : 'Supplier'),
        t(formatDateTime(x.date)),
        t(txnTitle(p, x.given)),
        n(x.amount),
        t(x.note),
        t('${money(bal.abs())} ${balanceLabel(p, bal)}'),
      ]);
    }
  }

  final kb = ex['Khata Balance'];
  kb.appendRow([t('Party'), t('Type'), t('Balance'), t('Matlab')]);
  for (final p in store.parties) {
    final b = store.balanceOf(p.id);
    kb.appendRow([
      t(p.name),
      t(p.isCustomer ? 'Customer' : 'Supplier'),
      n(b.abs()),
      t(balanceLabel(p, b)),
    ]);
  }
  final totLena = store.totalReceivable();
  final totDena = store.totalPayable();
  kb.appendRow([t('')]);
  kb.appendRow([t('TOTAL LENA HAI'), t(''), n(totLena), t('Lena hai')]);
  kb.appendRow([t('TOTAL DENA HAI'), t(''), n(totDena), t('Dena hai')]);
  kb.appendRow([
    t('OVERALL NET KHATA'),
    t(''),
    n((totLena - totDena).abs()),
    t(totLena >= totDena ? 'Net Lena hai' : 'Net Dena hai'),
  ]);

  final st = ex['Settlements'];
  st.appendRow([
    t('Kab kiya'), t('Entry date'), t('Period'), t('Kisne'), t('Mode'),
    t('Partner'), t('Diya / Liya'), t('Amount'), t('Galla pehle'),
    t('Galla baad mein'), t('Cash baad mein'), t('UPI baad mein'),
  ]);
  var totSettleDiya = 0.0, totSettleLiya = 0.0;
  for (final r in store.settles.reversed) {
    for (final l in r.lines) {
      if (l.amount >= 0) {
        totSettleDiya += l.amount;
      } else {
        totSettleLiya += l.amount.abs();
      }
      st.appendRow([
        t(formatDateTime(r.time)),
        t(formatDate(r.forDate)),
        t(r.period),
        t(r.by),
        t(r.mode == PaymentMode.cash ? 'Cash' : 'UPI'),
        t(l.name),
        t(l.amount >= 0 ? 'Partner ko diya' : 'Partner se liya'),
        n(l.amount.abs()),
        n(r.gallaBefore),
        n(r.gallaAfter),
        n(r.cashAfter),
        n(r.upiAfter),
      ]);
    }
  }
  st.appendRow([
    t('TOTAL'), t(''), t(''), t(''), t(''), t(''),
    t('Diya: ${_pm(totSettleDiya)} | Liya: ${_pm(totSettleLiya)}'),
    n(totSettleDiya + totSettleLiya), t(''), t(''), t(''), t(''),
  ]);

  final dc = ex['Din Close'];
  dc.appendRow([
    t('Date'), t('App ke hisab se cash'), t('Asli cash'), t('Fark'),
    t('Note'), t('Kisne'),
  ]);
  var totCloseDiff = 0.0;
  for (final c in store.closes.reversed) {
    totCloseDiff += c.diff;
    dc.appendRow([
      t(formatDateTime(c.date)),
      n(c.appCash),
      n(c.actualCash),
      n(c.diff),
      t(c.note),
      t(c.by),
    ]);
  }
  dc.appendRow([
    t('TOTAL FARK'), t(''), t(''), n(totCloseDiff), t(''), t(''),
  ]);

  return ex.save();
}

Future<List<int>> buildPdfBytes(Store store) async {
  final doc = pw.Document();
  final g = store.galla();
  final all = store.summaryFor(store.entries);

  pw.Widget h(String text) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
        child: pw.Text(text,
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
      );

  pw.Widget tbl(List<String> head, List<List<String>> data,
      {Map<int, pw.TableColumnWidth>? widths}) {
    return pw.TableHelper.fromTextArray(
      headers: head,
      data: data,
      columnWidths: widths,
      headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
      cellStyle: pw.TextStyle(fontSize: 8),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
    );
  }

    final stmtRows = <List<String>>[];
  var cash = 0.0;
  var upi = 0.0;
  var totIn = 0.0;
  var totOut = 0.0;
  stmtRows.add(['', 'OPENING BALANCE', '', '', '', '', '0', '0', '0']);
  for (final e in _sortedEntries(store)) {
    final d = store.gallaSplit(e);
    cash += d[0];
    upi += d[1];
    final net = d[0] + d[1];
    if (net > 0.004) totIn += net;
    if (net < -0.004) totOut += -net;
    stmtRows.add([
      formatDateTime(e.date),
      stmtDetail(store, e),
      e.paymentMode == PaymentMode.cash ? 'Cash' : 'UPI',
      plainAmount(e.amount),
      net > 0.004 ? plainAmount(_r2(net)) : '',
      net < -0.004 ? plainAmount(_r2(-net)) : '',
      plainAmount(_r2(cash)),
      plainAmount(_r2(upi)),
      plainAmount(_r2(cash + upi)),
    ]);
  }
  stmtRows.add([
    '', 'CLOSING BALANCE', '', '',
    plainAmount(_r2(totIn)),
    plainAmount(_r2(totOut)),
    plainAmount(_r2(cash)),
    plainAmount(_r2(upi)),
    plainAmount(_r2(cash + upi)),
  ]);

  final settleRows = <List<String>>[];
  var pdfSettleDiya = 0.0, pdfSettleLiya = 0.0;
  for (final r in store.settles.reversed) {
    for (final l in r.lines) {
      if (l.amount >= 0) {
        pdfSettleDiya += l.amount;
      } else {
        pdfSettleLiya += l.amount.abs();
      }
      settleRows.add([
        formatDateTime(r.time),
        r.period,
        r.by,
        r.mode == PaymentMode.cash ? 'Cash' : 'UPI',
        l.name,
        l.amount >= 0 ? 'Diya' : 'Liya',
        plainAmount(l.amount.abs()),
        plainAmount(_r2(r.gallaBefore)),
        plainAmount(_r2(r.gallaAfter)),
      ]);
    }
  }
  if (settleRows.isNotEmpty) {
    settleRows.add([
      'TOTAL', '', '', '', '',
      'Diya ${plainAmount(_r2(pdfSettleDiya))} / Liya ${plainAmount(_r2(pdfSettleLiya))}',
      plainAmount(_r2(pdfSettleDiya + pdfSettleLiya)), '', '',
    ]);
  }

  final khataRows = <List<String>>[];
  final khataStmtRows = <List<String>>[];
  for (final p in store.parties) {
    final b = store.balanceOf(p.id);
    khataRows.add([
      p.name,
      p.isCustomer ? 'Customer' : 'Supplier',
      plainAmount(_r2(b.abs())),
      balanceLabel(p, b),
    ]);
    final pTxns = store.txns.where((x) => x.partyId == p.id).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    var rb = 0.0;
    for (final x in pTxns) {
      rb += x.given ? x.amount : -x.amount;
      khataStmtRows.add([
        formatDate(x.date),
        p.name,
        txnTitle(p, x.given),
        plainAmount(_r2(x.amount)),
        '${plainAmount(_r2(rb.abs()))} ${balanceLabel(p, rb)}',
      ]);
    }
  }

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4.landscape,
    margin: const pw.EdgeInsets.all(24),
    build: (ctx) => [
      pw.Text(store.shopName,
          style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
      pw.Text('Report: ${formatDateTime(DateTime.now())}',
          style: pw.TextStyle(fontSize: 9)),
      h('Summary'),
      tbl(['Cheez', 'Amount'], [
        ['Galla Cash', _pm(g[0])],
        ['UPI / Bank', _pm(g[1])],
        ['Galla Total', _pm(g[0] + g[1])],
        ['Total Aaya', _pm(all.income)],
        ['Total Kharcha', _pm(all.expense)],
        [all.net >= 0 ? 'Net Profit' : 'Net Loss', _pm(all.net)],
        ['Udhaar Lena', _pm(store.totalReceivable())],
        ['Udhaar Dena', _pm(store.totalPayable())],
        for (final p in store.partners)
          ['${p.name} (${plainAmount(p.pct)}%)', _pm(all.finalFor(p))],
      ]),
            h('Partner Hisab'),
      tbl(
        [
          'Partner', 'Share %', 'Jeb se kharcha', 'Paisa unke paas aaya',
          'Galle se nikaala', 'Poonji lagayi', 'Final hisab',
        ],
        [
          for (final p in store.partners)
            [
              p.name,
              plainAmount(p.pct),
              plainAmount(_r2(all.of(p.id).pocket)),
              plainAmount(_r2(all.of(p.id).held)),
              plainAmount(_r2(all.of(p.id).draw)),
              plainAmount(_r2(all.of(p.id).cap)),
              plainAmount(_r2(all.finalFor(p))),
            ],
          [
            'TOTAL',
            plainAmount(_r2(store.partners.fold<double>(0, (s, p) => s + p.pct))),
            plainAmount(_r2(store.partners.fold<double>(0, (s, p) => s + all.of(p.id).pocket))),
            plainAmount(_r2(store.partners.fold<double>(0, (s, p) => s + all.of(p.id).held))),
            plainAmount(_r2(store.partners.fold<double>(0, (s, p) => s + all.of(p.id).draw))),
            plainAmount(_r2(store.partners.fold<double>(0, (s, p) => s + all.of(p.id).cap))),
            plainAmount(_r2(store.partners.fold<double>(0, (s, p) => s + all.finalFor(p)))),
          ],
        ],
      ),
            pw.SizedBox(height: 6),
      for (final l in partnerPayLines(store, all, _pm))
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 2),
          child: pw.Text(l,
              style: pw.TextStyle(
                  fontSize: 10, fontWeight: pw.FontWeight.bold)),
        ),
      if (settleRows.isNotEmpty) ...[
        h('Settlements'),
        tbl([
          'Kab', 'Period', 'Kisne', 'Mode', 'Partner', 'Diya/Liya',
          'Amount', 'Galla pehle', 'Galla baad',
        ], settleRows),
      ],
      if (khataRows.isNotEmpty) ...[
        h('Khata Balance'),
        tbl(['Party', 'Type', 'Balance', 'Matlab'], [
          ...khataRows,
          ['TOTAL LENA HAI', '', plainAmount(_r2(store.totalReceivable())), 'Lena hai'],
          ['TOTAL DENA HAI', '', plainAmount(_r2(store.totalPayable())), 'Dena hai'],
          [
            'NET KHATA',
            '',
            plainAmount(_r2((store.totalReceivable() - store.totalPayable()).abs())),
            store.totalReceivable() >= store.totalPayable() ? 'Net Lena' : 'Net Dena',
          ],
        ]),
      ],
      if (khataStmtRows.isNotEmpty) ...[
        h('Khata Statement'),
        tbl(['Date', 'Party', 'Entry', 'Amount', 'Balance'], [
          ...khataStmtRows,
          [
            'TOTAL',
            '${store.txns.length} entries',
            '',
            plainAmount(_r2(store.txns.fold<double>(0, (s, x) => s + x.amount))),
            'Lena ${_pm(store.totalReceivable())} | Dena ${_pm(store.totalPayable())}',
          ],
        ]),
      ],
            h('Statement (har entry ke baad galla balance)'),
      pw.TableHelper.fromTextArray(
        headers: [
          'Date', 'Detail', 'Mode', 'Amount', 'Jama', 'Nikla',
          'Cash Bal.', 'UPI Bal.', 'Total Bal.',
        ],
        data: stmtRows,
        columnWidths: {
          0: const pw.FlexColumnWidth(2.2),
          1: const pw.FlexColumnWidth(5.5),
          2: const pw.FlexColumnWidth(1),
          3: const pw.FlexColumnWidth(1.3),
          4: const pw.FlexColumnWidth(1.3),
          5: const pw.FlexColumnWidth(1.3),
          6: const pw.FlexColumnWidth(1.5),
          7: const pw.FlexColumnWidth(1.5),
          8: const pw.FlexColumnWidth(1.6),
        },
        cellAlignments: {
          3: pw.Alignment.centerRight,
          4: pw.Alignment.centerRight,
          5: pw.Alignment.centerRight,
          6: pw.Alignment.centerRight,
          7: pw.Alignment.centerRight,
          8: pw.Alignment.centerRight,
        },
        headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
        cellStyle: const pw.TextStyle(fontSize: 8),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
      ),
    ],
  ));

  return doc.save();
}
// ===========================================================================
// लेन-देन KHATA - PART 1 (naya, alag module)
// Models + byaj formula + LendingStore + module/role switch + photo + zip backup
// Is module ka Dukaan ke galla / profit / Store se koi link nahi hai.
//
// Naye packages (pubspec.yaml):
//   image_picker: ^1.1.2
//   archive: ^3.6.1
// Ye main.dart ke imports ke saath jodein:
//   import 'package:image_picker/image_picker.dart';
//   import 'package:archive/archive.dart';
// ===========================================================================

// ---------------------------------------------------------------------------
// 1. ENUMS
// ---------------------------------------------------------------------------
enum AppModule { shop, lending } // Dukaan Hisab | लेन-देन Khata
enum LendingRole { both, giver, taker } // main kaun hoon
enum RateUnit { perMonth, perYear } // perMonth = ₹ per 100 per month (saikda)
enum LoanTxnKind { disbursal, payment, waiver }

const String kLendingKey = 'lending_v1';
const String kModuleKey = 'active_module';

// ---------------------------------------------------------------------------
// 2. MODELS
// ---------------------------------------------------------------------------
class LoanAccount {
  final String id;
  String name;
  bool isLender; // true = maine diya (hara), false = maine liya (neela)
  double rate;
  RateUnit unit;
  bool compound;
  DateTime startDate;
  String note;
  bool closed;
    String phone;

  LoanAccount({
    required this.id,
    required this.name,
    required this.isLender,
    required this.rate,
    required this.unit,
    required this.compound,
    required this.startDate,
    this.note = '',
    this.closed = false,
    this.phone = '',
  });

  String get rateLabel => unit == RateUnit.perMonth
            ? '${plainAmount(rate)}% mahina'
      : '${plainAmount(rate)}% saal';

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'isLender': isLender,
        'rate': rate,
        'unit': unit.name,
        'compound': compound,
        'startDate': startDate.toIso8601String(),
        'note': note,
        'closed': closed,
        'phone': phone,
      };

  factory LoanAccount.fromJson(Map<String, dynamic> j) => LoanAccount(
        id: j['id'] as String,
        name: j['name'] as String,
        isLender: j['isLender'] as bool,
        rate: (j['rate'] as num).toDouble(),
        unit: RateUnit.values.byName(j['unit'] as String),
        compound: (j['compound'] ?? false) as bool,
        startDate: DateTime.parse(j['startDate'] as String),
        note: (j['note'] ?? '') as String,
        closed: (j['closed'] ?? false) as bool,
        phone: (j['phone'] ?? '') as String,
      );
}

class LoanTxn {
  final String id;
  final String loanId;
  final LoanTxnKind kind;
  final double amount;
  final DateTime date;
  final PaymentMode mode; // sirf jaankari ke liye, galla se link nahi
  final String note;

  LoanTxn({
    required this.id,
    required this.loanId,
    required this.kind,
    required this.amount,
    required this.date,
    this.mode = PaymentMode.cash,
    this.note = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'loanId': loanId,
        'kind': kind.name,
        'amount': amount,
        'date': date.toIso8601String(),
        'mode': mode.name,
        'note': note,
      };

  factory LoanTxn.fromJson(Map<String, dynamic> j) => LoanTxn(
        id: j['id'] as String,
        loanId: j['loanId'] as String,
        kind: LoanTxnKind.values.byName(j['kind'] as String),
        amount: (j['amount'] as num).toDouble(),
        date: DateTime.parse(j['date'] as String),
        mode: PaymentMode.values.byName((j['mode'] ?? 'cash') as String),
        note: (j['note'] ?? '') as String,
      );
}

// Girvi saaman: ek vivaran wali line + keemat + photo
class Collateral {
  final String id;
  final String loanId;
  String text; // "Sone ki chain 12g 22K", "Activa MP07..", "Khasra 45 ke kagaz"
  double value; // andaazan keemat (haath se)
  List<String> itemPhotos; // file ke naam (app ke photo folder mein)
  List<String> docPhotos;
  DateTime givenDate;
  DateTime? returnedDate; // null = abhi girvi par

  Collateral({
    required this.id,
    required this.loanId,
    required this.text,
    required this.value,
    List<String>? itemPhotos,
    List<String>? docPhotos,
    required this.givenDate,
    this.returnedDate,
  })  : itemPhotos = itemPhotos ?? <String>[],
        docPhotos = docPhotos ?? <String>[];

  bool get active => returnedDate == null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'loanId': loanId,
        'text': text,
        'value': value,
        'itemPhotos': itemPhotos,
        'docPhotos': docPhotos,
        'givenDate': givenDate.toIso8601String(),
        if (returnedDate != null) 'returnedDate': returnedDate!.toIso8601String(),
      };

  factory Collateral.fromJson(Map<String, dynamic> j) => Collateral(
        id: j['id'] as String,
        loanId: j['loanId'] as String,
        text: (j['text'] ?? '') as String,
        value: (j['value'] as num?)?.toDouble() ?? 0,
        itemPhotos: ((j['itemPhotos'] as List?) ?? const []).map((e) => e.toString()).toList(),
        docPhotos: ((j['docPhotos'] as List?) ?? const []).map((e) => e.toString()).toList(),
        givenDate: DateTime.parse(j['givenDate'] as String),
        returnedDate: j['returnedDate'] == null
            ? null
            : DateTime.parse(j['returnedDate'] as String),
      );
}

// Statement ki ek line
class LoanRow {
  final String txnId;
  final DateTime date;
  final String label;
  final double principalAdded;
  final double paid;
  final double interestPart;
  final double principalPart;
  final double principalBal;
  final double interestBal;
  LoanRow({
    required this.txnId,
    required this.date,
    required this.label,
    this.principalAdded = 0,
    this.paid = 0,
    this.interestPart = 0,
    this.principalPart = 0,
    required this.principalBal,
    required this.interestBal,
  });
  double get totalBal => principalBal + interestBal;
}

class LoanCalc {
  final List<LoanRow> rows;
  final double principal;
  final double interest;
  final double interestPaidTotal;
  final double principalGivenTotal;
  LoanCalc(this.rows, this.principal, this.interest, this.interestPaidTotal,
      this.principalGivenTotal);
  double get totalDue => principal + interest;
}

// ---------------------------------------------------------------------------
// 3. BYAJ FORMULA (din ke hisab se; mahina = 30 din, saal = 365 din)
//    Payment: pehle byaj, phir mool. Compound: har mahine ki tareekh par
//    baaki byaj mool jaisa ban jata hai (byaj par byaj).
// ---------------------------------------------------------------------------
DateTime _d0(DateTime d) => DateTime(d.year, d.month, d.day);
int _daysBetween(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day)
        .difference(DateTime.utc(a.year, a.month, a.day))
        .inDays;
DateTime _anniv(DateTime start, int k) =>
    DateTime(start.year, start.month + k, math.min(start.day, 28));

LoanCalc computeLoan(LoanAccount a, List<LoanTxn> all, DateTime asOf) {
  final txns = [...all]..sort((x, y) {
      final c = x.date.compareTo(y.date);
      return c != 0 ? c : x.kind.index.compareTo(y.kind.index);
    });
  final r = a.unit == RateUnit.perMonth ? a.rate / 100 / 30 : a.rate / 100 / 365;
  final start = _d0(a.startDate);

  double p = 0, c = 0, i = 0, paidI = 0, given = 0;
  var cursor = txns.isEmpty ? start : _d0(txns.first.date);
  final rows = <LoanRow>[];

  void accrue(DateTime to) {
    to = _d0(to);
    while (cursor.isBefore(to)) {
      var next = to;
      var hit = false;
      if (a.compound) {
        var k = (cursor.year - start.year) * 12 + cursor.month - start.month;
        var an = _anniv(start, k);
        if (!an.isAfter(cursor)) an = _anniv(start, ++k);
        if (!an.isAfter(to)) {
          next = an;
          hit = true;
        }
      }
      final days = _daysBetween(cursor, next);
      final base = math.max(0.0, p + (a.compound ? c : 0));
      i += base * r * days;
      cursor = next;
      if (hit) c = i;
    }
  }

  for (final t in txns) {
    accrue(t.date);
    if (t.kind == LoanTxnKind.disbursal) {
      final first = given == 0;
      p += t.amount;
      given += t.amount;
      rows.add(LoanRow(
        txnId: t.id,
        date: t.date,
        label: first ? 'Mool diya/liya' : 'Mool badhaya',
        principalAdded: t.amount,
        principalBal: p,
        interestBal: i,
      ));
    } else {
      var rest = t.amount;
      final toI = math.min(rest, i);
      i -= toI;
      rest -= toI;
      if (c > i) c = i;
      p -= rest; // zyada diya to mool negative (advance) ho sakta hai
            if (t.kind == LoanTxnKind.payment) paidI += toI;
      rows.add(LoanRow(
        txnId: t.id,
        date: t.date,
        label: t.kind == LoanTxnKind.waiver ? 'Maafi' : 'Payment',
        paid: t.amount,
        interestPart: toI,
        principalPart: rest,
        principalBal: p,
        interestBal: i,
      ));
    }
  }
  accrue(asOf.isBefore(cursor) ? cursor : asOf);
  return LoanCalc(rows, p, i, paidI, given);
}

// ---------------------------------------------------------------------------
// 4. LENDING STORE (Store se bilkul alag; apni SharedPreferences key)
// ---------------------------------------------------------------------------
class LendingStore extends ChangeNotifier {
  final List<LoanAccount> loans = [];
  final List<LoanTxn> txns = [];
  final List<Collateral> collaterals = [];

  // module / role settings
  AppModule module = AppModule.shop; // purane users ko seedha Dukaan Hisab
  LendingRole role = LendingRole.both;
  bool roleChosen = false; // pehli baar "main kaun hoon" poochhne ke liye
  bool viewGiver = true; // role == both hone par abhi kaunsa interface
  bool hideShop = false; // "Dukaan Hisab chhupao"
  String extraLabel = 'Byaj'; // extra rakam ka naam (Byaj / Sood / Bhaav ...)

  bool loaded = false;
  Timer? _timer;

  // Abhi kaunsa interface: true = Maine Diya (hara), false = Maine Liya (neela)
  bool get giverView => viewGiver;
  bool get showToggle => true;
  Color get accent => giverView ? kGreen : kIndigo;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // ---- load / save ----
  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final m = p.getString('active_module');
    if (m == 'lending') module = AppModule.lending;
    final raw = p.getString(kLendingKey);
    if (raw != null) {
      try {
        applyMap(Map<String, dynamic>.from(jsonDecode(raw) as Map));
      } catch (_) {
        await p.setString('${kLendingKey}_corrupt_backup', raw);
      }
    }
    if (hideShop && module == AppModule.shop) module = AppModule.lending;
    loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(kLendingKey, jsonEncode(toMap()));
    await p.setString(kModuleKey, module == AppModule.lending ? 'lending' : 'shop');
  }

  void commit() {
    notifyListeners();
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), () => unawaited(_save()));
    AutoBackupService.instance.markDirty();
  }

  Future<void> flushSave() async {
    _timer?.cancel();
    await _save();
  }

  Map<String, dynamic> toMap() => {
        'loans': loans.map((e) => e.toJson()).toList(),
        'txns': txns.map((e) => e.toJson()).toList(),
        'collaterals': collaterals.map((e) => e.toJson()).toList(),
        'settings': {
          'role': role.name,
          'roleChosen': roleChosen,
          'viewGiver': viewGiver,
          'hideShop': hideShop,
          'extraLabel': extraLabel,
        },
      };

  List<T> _list<T>(dynamic v, T Function(Map<String, dynamic>) f) {
    if (v is! List) return <T>[];
    return v.map((e) => f(Map<String, dynamic>.from(e as Map))).toList();
  }

  void applyMap(Map<String, dynamic> m) {
    final l = _list<LoanAccount>(m['loans'], LoanAccount.fromJson);
    final t = _list<LoanTxn>(m['txns'], LoanTxn.fromJson);
    final c = _list<Collateral>(m['collaterals'], Collateral.fromJson);
    loans..clear()..addAll(l);
    txns..clear()..addAll(t);
    collaterals..clear()..addAll(c);
    final s = m['settings'];
    if (s is Map) {
      final rn = (s['role'] ?? 'both').toString();
      role = LendingRole.values.firstWhere((x) => x.name == rn,
          orElse: () => LendingRole.both);
      roleChosen = (s['roleChosen'] ?? false) as bool;
      viewGiver = (s['viewGiver'] ?? true) as bool;
      hideShop = (s['hideShop'] ?? false) as bool;
      extraLabel = ((s['extraLabel'] ?? 'Byaj') as String).trim().isEmpty
          ? 'Byaj'
          : (s['extraLabel'] as String);
    }
  }

  // ---- settings ----
  void setModule(AppModule m) {
    if (m == AppModule.shop && hideShop) return;
    module = m;
    commit();
    unawaited(flushSave());
  }

  void setRole(LendingRole r) {
    role = r;
    roleChosen = true;
    commit();
  }

  void setView(bool giver) {
    viewGiver = giver;
    commit();
  }

  void setHideShop(bool v) {
    hideShop = v;
    if (v) module = AppModule.lending;
    commit();
  }

  void setExtraLabel(String v) {
    extraLabel = v.trim().isEmpty ? 'Byaj' : v.trim();
    commit();
  }

  // ---- loans ----
  LoanAccount? loanById(String id) {
    for (final l in loans) {
      if (l.id == id) return l;
    }
    return null;
  }

  List<LoanAccount> loansFor(bool giver) =>
      loans.where((l) => l.isLender == giver).toList();

  List<LoanTxn> txnsOf(String loanId) =>
      txns.where((t) => t.loanId == loanId).toList();

  List<Collateral> collateralsOf(String loanId) =>
      collaterals.where((c) => c.loanId == loanId).toList();

  LoanCalc calc(LoanAccount a, [DateTime? asOf]) =>
      computeLoan(a, txnsOf(a.id), asOf ?? DateTime.now());

  void addLoan(LoanAccount a, double firstAmount,
      {PaymentMode mode = PaymentMode.cash}) {
    loans.add(a);
    txns.add(LoanTxn(
      id: newId(),
      loanId: a.id,
      kind: LoanTxnKind.disbursal,
      amount: firstAmount,
      date: a.startDate,
      mode: mode,
    ));
    commit();
  }

  void editLoan(LoanAccount a) {
    final i = loans.indexWhere((x) => x.id == a.id);
    if (i < 0) return;
    loans[i] = a;
    commit();
  }

  void setClosed(String id, bool v) {
    final l = loanById(id);
    if (l == null) return;
    l.closed = v;
    commit();
  }

  void removeLoan(String id) {
    loans.removeWhere((x) => x.id == id);
    txns.removeWhere((x) => x.loanId == id);
    for (final c in collaterals.where((c) => c.loanId == id)) {
      unawaited(_deletePhotos([...c.itemPhotos, ...c.docPhotos]));
    }
    collaterals.removeWhere((c) => c.loanId == id);
    commit();
  }

  void addTxn(LoanTxn t) {
    txns.add(t);
    commit();
  }

  void updateTxn(LoanTxn t) {
    final i = txns.indexWhere((x) => x.id == t.id);
    if (i < 0) return;
    txns[i] = t;
    commit();
  }

  void removeTxn(String id) {
    txns.removeWhere((x) => x.id == id);
    commit();
  }

  // ---- girvi saaman ----
  void upsertCollateral(Collateral c) {
    final i = collaterals.indexWhere((x) => x.id == c.id);
    if (i >= 0) {
      collaterals[i] = c;
    } else {
      collaterals.add(c);
    }
    commit();
  }

  void returnCollateral(String id, DateTime when) {
    final i = collaterals.indexWhere((x) => x.id == id);
    if (i < 0) return;
    collaterals[i].returnedDate = when;
    commit();
  }

  void reopenCollateral(String id) {
    final i = collaterals.indexWhere((x) => x.id == id);
    if (i < 0) return;
    collaterals[i].returnedDate = null;
    commit();
  }

  void removeCollateral(String id) {
    final i = collaterals.indexWhere((x) => x.id == id);
    if (i < 0) return;
    unawaited(_deletePhotos([...collaterals[i].itemPhotos, ...collaterals[i].docPhotos]));
    collaterals.removeAt(i);
    commit();
  }

  // girvi ki keemat ke mukable baaki: 1.0 = poori keemat ke barabar
  double? coverageRatio(LoanAccount a) {
    final value = collateralsOf(a.id)
        .where((c) => c.active)
        .fold<double>(0, (s, c) => s + c.value);
    if (value <= 0) return null;
    return calc(a).totalDue / value;
  }

  // ---- totals (role ke hisab se dashboard ke liye) ----
  double outstanding(bool giver) => loansFor(giver)
      .where((l) => !l.closed)
      .fold<double>(0, (s, l) => s + math.max(0, calc(l).totalDue));

  double principalOut(bool giver) => loansFor(giver)
      .where((l) => !l.closed)
      .fold<double>(0, (s, l) => s + math.max(0, calc(l).principal));

  double extraPaid(bool giver) =>
      loansFor(giver).fold<double>(0, (s, l) => s + calc(l).interestPaidTotal);

  int activeCollateralCount(bool giver) => collaterals
      .where((c) => c.active && (loanById(c.loanId)?.isLender ?? false) == giver)
      .length;

  // ---- reminder ----
  String reminder(LoanAccount a, String owner, {String upiId = ''}) {
    final c = calc(a);
    final x = extraLabel.toLowerCase();
    if (a.isLender) {
      final upi = buildUpiReminderBlock(
        upiId: upiId,
        shopName: owner,
        amount: c.totalDue,
        note: 'लेन-देन Payment',
      );
      return 'Namaste ${a.name} ji, $owner ki taraf se yaad dila rahe hain. '
          'Aapka mool ${money(c.principal)} aur $x ${money(c.interest)} '
          '(kul ${money(c.totalDue)}) baaki hai. Dhanyavaad 🙏$upi';
    }
    return 'Namaste ${a.name} ji, hamara mool ${money(c.principal)} aur $x '
        '${money(c.interest)} (kul ${money(c.totalDue)}) aapko dena baaki hai. '
        'Jaldi bhej denge. Dhanyavaad 🙏';
  }

  void clearAll() {
    for (final c in collaterals) {
      unawaited(_deletePhotos([...c.itemPhotos, ...c.docPhotos]));
    }
    loans.clear();
    txns.clear();
    collaterals.clear();
    commit();
  }
}

// ---------------------------------------------------------------------------
// 5. PHOTOS (app ke private folder mein; data mein sirf file ka naam)
// ---------------------------------------------------------------------------
Future<Directory> photoDir() async {
  final base = await getApplicationDocumentsDirectory();
  final d = Directory('${base.path}/lending_photos');
  if (!await d.exists()) await d.create(recursive: true);
  return d;
}

Future<File> photoFile(String name) async => File('${(await photoDir()).path}/$name');

// camera ya gallery se photo lekar save karta hai; file ka naam lautata hai
Future<String?> pickAndSavePhoto({bool camera = false}) async {
  final x = await ImagePicker().pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    maxWidth: 1600,
    imageQuality: 80,
  );
  if (x == null) return null;
  final name = 'p_${newId()}.jpg';
  await File(x.path).copy((await photoFile(name)).path);
  return name;
}

Future<void> _deletePhotos(List<String> names) async {
  for (final n in names) {
    try {
      final f = await photoFile(n);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}

// ---------------------------------------------------------------------------
// 6. ZIP BACKUP (dono module + photos ek file mein; purana .json bhi restore hoga)
// ---------------------------------------------------------------------------
Future<List<int>> buildZipBackup(Store shop, LendingStore lend) async {
  final map = shop.fullMap()..['lending'] = lend.toMap();
  final jsonBytes = utf8.encode(jsonEncode(map));
  final zip = Archive()..addFile(ArchiveFile('backup.json', jsonBytes.length, jsonBytes));
  final names = <String>{
    for (final c in lend.collaterals) ...c.itemPhotos,
    for (final c in lend.collaterals) ...c.docPhotos,
    for (final e in shop.entries)
      if (e.photo.isNotEmpty) e.photo,
  };
  for (final n in names) {
    final f = await photoFile(n);
    if (await f.exists()) {
      final b = await f.readAsBytes();
      zip.addFile(ArchiveFile('photos/$n', b.length, b));
    }
  }
  return ZipEncoder().encode(zip)!;
}

// .zip ya purani .json, dono; error ho to message lautata hai, sahi ho to null
Future<String?> restoreBackupBytes(
    Store shop, LendingStore lend, List<int> bytes) async {
  String text;
  List<ArchiveFile> photos = [];
  final isZip = bytes.length > 3 && bytes[0] == 0x50 && bytes[1] == 0x4B;
  if (isZip) {
    final zip = ZipDecoder().decodeBytes(bytes);
    ArchiveFile? j;
    for (final f in zip.files) {
      if (f.isFile && f.name == 'backup.json') j = f;
      if (f.isFile && f.name.startsWith('photos/')) photos.add(f);
    }
    if (j == null) return 'Zip mein backup.json nahi mili';
    text = utf8.decode(j.content as List<int>);
  } else {
    text = utf8.decode(bytes);
  }

  final err = shop.restoreFrom(text); // 'lending' key ko ye ignore karta hai
  if (err != null) return err;

  try {
    final m = Map<String, dynamic>.from(jsonDecode(text.trim()) as Map);
    if (m['lending'] is Map) {
      lend.applyMap(Map<String, dynamic>.from(m['lending'] as Map));
      lend.commit();
      await lend.flushSave();
    } // purani backup mein 'lending' nahi hoti: लेन-देन ka data jaisa tha waisa rahega
  } catch (_) {
    return 'लेन-देन ka data padh nahi paaye';
  }
  for (final f in photos) {
    final name = f.name.substring('photos/'.length);
    await (await photoFile(name)).writeAsBytes(f.content as List<int>);
  }
  return null;
}

// ---------------------------------------------------------------------------
// 7. MODULE / ROLE SWITCH WIDGETS
// ---------------------------------------------------------------------------
// AppBar ke actions mein dono shells (HomeShell aur LendingShell) rakhein
class ModuleChip extends StatelessWidget {
  final LendingStore lend;
  const ModuleChip({super.key, required this.lend});

  @override
  Widget build(BuildContext context) {
    if (lend.hideShop) return const SizedBox.shrink();
    final inLending = lend.module == AppModule.lending;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onTap: () => lend.setModule(inLending ? AppModule.shop : AppModule.lending),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: surfaceOf(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderOf(context)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(inLending ? Icons.storefront_outlined : Icons.swap_horiz_rounded,
                size: 13, color: kPrimary),
            const SizedBox(width: 4),
            Text(inLending ? 'Dukaan Hisab' : 'लेन-देन',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}

// Sirf role == both hone par dikhta hai: Maine Diya | Maine Liya
class RoleToggle extends StatelessWidget {
  final LendingStore lend;
  const RoleToggle({super.key, required this.lend});

  @override
  Widget build(BuildContext context) {
    if (!lend.showToggle) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      child: Row(children: [
        Expanded(
          child: pillChip(
            context: context,
            label: 'Maine Diya',
            selected: lend.giverView,
            onTap: () => lend.setView(true),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: pillChip(
            context: context,
            label: 'Maine Liya',
            selected: !lend.giverView,
            onTap: () => lend.setView(false),
          ),
        ),
      ]),
    );
  }
}

// Pehli baar लेन-देन kholne par "main kaun hoon"
Future<void> askRoleIfNeeded(BuildContext context, LendingStore lend) async {
  if (lend.roleChosen) return;
  final r = await showModalBottomSheet<LendingRole>(
    context: context,
    isDismissible: false,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 6),
          child: Text('Aap kaise use karenge?',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
        ListTile(
          leading: const Icon(Icons.call_made, color: kGreen),
          title: const Text('Main paisa deta hoon'),
          onTap: () => Navigator.pop(ctx, LendingRole.giver),
        ),
        ListTile(
          leading: const Icon(Icons.call_received, color: kIndigo),
          title: const Text('Main paisa leta hoon'),
          onTap: () => Navigator.pop(ctx, LendingRole.taker),
        ),
        ListTile(
          leading: const Icon(Icons.swap_horiz_rounded, color: kPrimary),
          title: const Text('Dono kaam karta hoon (Recommended)'),
          onTap: () => Navigator.pop(ctx, LendingRole.both),
        ),
      ]),
    ),
  );
  lend.setRole(r ?? LendingRole.both);
}
// ===========================================================================
// LENA-DEN KHATA - PART 2: screens (LendingShell, khate, girvi, settings)
// Part 1 (lending_part1.dart) ke saath main.dart mein paste karein.
// ===========================================================================

Future<DateTime?> _pickDate(BuildContext context, DateTime initial) async {
  final p = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(2000),
    lastDate: DateTime.now().add(const Duration(days: 1)),
  );
  if (p == null) return null;
  return DateTime(p.year, p.month, p.day, initial.hour, initial.minute);
}

String _roleLabel(bool giver) => giver ? 'Maine Diya' : 'Maine Liya';

String _rowTitle(LoanAccount a, LoanRow r) {
  if (r.label == 'Maafi') return 'Baaki maaf kiya';
  if (r.label == 'Mool diya/liya') return a.isLender ? 'Mool diya' : 'Mool liya';
  if (r.label == 'Payment') return a.isLender ? 'Payment mili' : 'Payment di';
  return r.label;
}

// ---------------------------------------------------------------------------
// PHOTO WIDGETS
// ---------------------------------------------------------------------------
class LendPhoto extends StatelessWidget {
  final String name;
  final double size;
  final VoidCallback? onRemove;
  const LendPhoto(
      {super.key, required this.name, this.size = 64, this.onRemove});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File>(
      future: photoFile(name),
      builder: (context, snap) {
        final f = snap.data;
        final img = ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: f == null
              ? Container(width: size, height: size, color: kBorder)
              : Image.file(
                  f,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    width: size,
                    height: size,
                    color: kBorder,
                    child: const Icon(Icons.broken_image_outlined, size: 18),
                  ),
                ),
        );
        return Stack(
          clipBehavior: Clip.none,
          children: [
            GestureDetector(
              onTap: f == null
                  ? null
                  : () => showDialog<void>(
                        context: context,
                        builder: (_) => Dialog(
                          child: InteractiveViewer(child: Image.file(f)),
                        ),
                      ),
              child: img,
            ),
            if (onRemove != null)
              Positioned(
                right: -6,
                top: -6,
                child: GestureDetector(
                  onTap: onRemove,
                  child: const CircleAvatar(
                    radius: 10,
                    backgroundColor: kCoral,
                    child: Icon(Icons.close, size: 12, color: Colors.white),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// SHELL
// ---------------------------------------------------------------------------
class LendingShell extends StatefulWidget {
  final LendingStore lend;
  final Store shop;
  const LendingShell({super.key, required this.lend, required this.shop});

  @override
  State<LendingShell> createState() => _LendingShellState();
}

class _LendingShellState extends State<LendingShell> {
  LendingStore get lend => widget.lend;
  Store get shop => widget.shop;
  int _tab = 0;
  String _q = '';
  int _filter = 0; // 0 sab, 1 late, 2 girvi wale

   void _open(LoanAccount a) => Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => LoanDetailPage(lend: lend, shop: shop, loanId: a.id)),
      );

  Widget _hero() {
    final g = lend.giverView;
    final colors = g
        ? const [Color(0xFF2E8B57), Color(0xFF1F6B42)]
        : const [Color(0xFF4F46E5), Color(0xFF3730A3)];
    Widget pill(String t) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(t,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600)),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
            colors: colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(g ? 'Aapko wapas aana hai (mool + ${lend.extraLabel})' : 'Aapko dena hai (mool + ${lend.extraLabel})',
              style: const TextStyle(color: Colors.white70, fontSize: 12)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(money(lend.outstanding(g)),
                style: numStyle(28, Colors.white)),
          ),
          const SizedBox(height: 12),
          Row(children: [
            pill(g
                ? 'Bahar laga mool: ${money(lend.principalOut(g))}'
                : 'Baaki mool: ${money(lend.principalOut(g))}'),
            const SizedBox(width: 8),
            pill('${lend.extraLabel} ${g ? 'mila' : 'diya'}: ${money(lend.extraPaid(g))}'),
          ]),
        ],
      ),
    );
  }

  Widget _home() {
    final g = lend.giverView;
    final list = lend.loansFor(g).where((l) => !l.closed).toList()
      ..sort((a, b) => lend.calc(b).totalDue.compareTo(lend.calc(a).totalDue));
    final warn = list.where((l) => (lend.coverageRatio(l) ?? 0) >= 0.85).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
      children: [
        _hero(),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
              child: StatBox(
                  label: 'Chalu khate',
                  value: '${list.length}',
                  color: lend.accent)),
          const SizedBox(width: 8),
          Expanded(
              child: StatBox(
                  label: 'Girvi saaman',
                  value: '${lend.activeCollateralCount(g)}',
                  color: kAmber)),
        ]),
                Builder(builder: (_) {
          final ds = lend.dueSummary(g);
          if (list.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(children: [
              Expanded(
                  child: StatBox(
                      label: '${lend.extraLabel} baaki (is mahine tak)',
                      value: money(ds.amount),
                      color: lend.accent)),
              const SizedBox(width: 8),
              Expanded(
                  child: StatBox(
                      label: 'Late khate',
                      value: '${ds.late}',
                      color: ds.late > 0 ? kCoral : kGreen)),
            ]),
          );
        }),
        for (final l in warn) ...[
          const SizedBox(height: 10),
          AlertBanner(
            icon: Icons.warning_amber_rounded,
            color: kAmber,
            text: g
                ? '${l.name}: baaki girvi ki keemat ke paas pahunch gaya'
                : '${l.name}: baaki girvi ki keemat ke paas pahunch gaya',
            onTap: () => _open(l),
          ),
        ],
        if (list.isNotEmpty) sectionTitle('Sabse zyada baaki'),
        for (final l in list.take(5)) loanTile(context, lend, shop, l),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: emptyState(Icons.swap_horiz_rounded,
                'Abhi koi khata nahi',
                '"Khate" tab mein naya khata banayein'),
          ),
      ],
    );
  }

    Widget _khate() {
    final g = lend.giverView;
    final q = _q.trim().toLowerCase();
    bool match(LoanAccount l) {
      if (q.isNotEmpty && !l.name.toLowerCase().contains(q)) return false;
      if (_filter == 1) {
        final d = lend.dueOf(l);
        return d != null && d.late;
      }
      if (_filter == 2) return lend.collateralsOf(l.id).any((c) => c.active);
      return true;
    }

    int lateDays(LoanAccount l) => lend.dueOf(l)?.daysLate ?? 0;
    final base = lend.loansFor(g);
    final open = base.where((l) => !l.closed && match(l)).toList()
      ..sort((a, b) => lateDays(b).compareTo(lateDays(a)));
    final closed = base.where((l) => l.closed && match(l)).toList();

    Widget chip(String label, int v) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: pillChip(
            context: context,
            label: label,
            selected: _filter == v,
            onTap: () => setState(() => _filter = v),
          ),
        );

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
        child: Column(children: [
          TextField(
            onChanged: (v) => setState(() => _q = v),
            style: const TextStyle(fontSize: 13),
            decoration: appInput(context, 'Naam se dhundho',
                prefix: const Icon(Icons.search, size: 18), filled: true),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              chip('Sab', 0),
              chip('Late wale', 1),
              chip('Girvi wale', 2),
            ]),
          ),
        ]),
      ),
      Expanded(
        child: base.isEmpty
            ? emptyState(Icons.menu_book_outlined, 'Abhi koi khata nahi',
                'Neeche "Naya Khata" dabayein')
            : (open.isEmpty && closed.isEmpty)
                ? emptyState(Icons.search_off, 'Koi khata nahi mila')
                : ListView(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 90),
                    children: [
                      for (final l in open) loanTile(context, lend, shop, l),
                      if (closed.isNotEmpty) sectionTitle('Band khate'),
                      for (final l in closed) loanTile(context, lend, shop, l),
                    ],
                  ),
      ),
    ]);
  }

  Widget _more() {
    Widget tile(IconData icon, String title, String sub, Widget page) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            child: ListTile(
              dense: true,
              leading: Icon(icon, color: lend.accent),
              title: Text(title,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600)),
              subtitle: Text(sub,
                  style: const TextStyle(fontSize: 11, color: kMuted)),
              trailing:
                  const Icon(Icons.chevron_right, size: 18, color: kMuted),
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => page)),
            ),
          ),
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
      children: [
        tile(
          Icons.notifications_active_outlined,
          'Bulk Reminders',
          'Late & baaki khate - 1-tap WhatsApp',
          BulkReminderPage(store: shop, lend: lend),
        ),
        tile(Icons.diamond_outlined, 'Girvi Saaman',
            'Abhi girvi par kya kya hai', GirviListPage(lend: lend, shop: shop)),
                Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            child: ListTile(
              dense: true,
              leading: Icon(Icons.description_outlined, color: lend.accent),
              title: const Text('Report (Excel + PDF)',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              subtitle: const Text('Saare khate, statement aur girvi',
                  style: TextStyle(fontSize: 11, color: kMuted)),
              trailing: const Icon(Icons.share_outlined, size: 18, color: kMuted),
              onTap: () async {
                final m = await shareLendingReport(lend, shop.shopName);
                if (m != null && context.mounted) snack(context, m);
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            child: ListTile(
              dense: true,
              leading: Icon(
                AuthService.instance.isLoggedIn
                    ? Icons.cloud_done_outlined
                    : Icons.cloud_outlined,
                color: AuthService.instance.isLoggedIn ? kGreen : lend.accent,
              ),
              title: Text(
                AuthService.instance.isLoggedIn
                    ? 'Cloud Account (Connected)'
                    : 'Cloud Account (Google Login)',
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                AuthService.instance.isLoggedIn
                    ? AuthService.instance.currentEmail
                    : 'Google se login karke backup & sync chalu karein',
                style: const TextStyle(fontSize: 11, color: kMuted),
              ),
              trailing:
                  const Icon(Icons.chevron_right, size: 18, color: kMuted),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (ctx) => LoginPage(
                      onSkipOffline: () => Navigator.pop(ctx),
                    ),
                  ),
                );
                if (mounted) setState(() {});
              },
            ),
          ),
        ),
        tile(Icons.backup_outlined, 'Backup / Restore',
            'Dono module + photo, zip file mein',
            BackupPage(store: shop, lend: lend)),
        tile(Icons.settings_outlined, 'लेन-देन Settings',
            '"${lend.extraLabel}" ka naam, Dukaan Hisab chhupao',
            LendingSettingsPage(lend: lend, shop: shop)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _tab != 0) setState(() => _tab = 0);
      },
      child: ListenableBuilder(
        listenable: lend,
        builder: (context, _) {
          final g = lend.giverView;
          final body = _tab == 0 ? _home() : _tab == 1 ? _khate() : _more();
          return Scaffold(
            appBar: AppBar(
              titleSpacing: 14,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('लेन-देन Khata',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  Text(_roleLabel(g),
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: lend.accent)),
                ],
              ),
              actions: [ModuleChip(lend: lend)],
            ),
            body: Column(children: [
              RoleToggle(lend: lend),
              Expanded(child: body),
            ]),
            floatingActionButton: _tab == 1
                ? FloatingActionButton.extended(
                    backgroundColor: lend.accent,
                    onPressed: () => showAppSheet<void>(
                        context,
                        (_) => LoanSheet(lend: lend, isLender: g)),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Naya Khata',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600)),
                  )
                : null,
            bottomNavigationBar: NavigationBar(
              selectedIndex: _tab,
              indicatorColor: lend.accent.withValues(alpha: 0.18),
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: const [
                NavigationDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home),
                    label: 'Home'),
                NavigationDestination(
                    icon: Icon(Icons.menu_book_outlined),
                    selectedIcon: Icon(Icons.menu_book),
                    label: 'Khate'),
                NavigationDestination(
                    icon: Icon(Icons.grid_view_outlined),
                    selectedIcon: Icon(Icons.grid_view_rounded),
                    label: 'More'),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// LOAN TILE (list mein)
// ---------------------------------------------------------------------------
Widget loanTile(
    BuildContext context, LendingStore lend, Store shop, LoanAccount a) {
  final c = lend.calc(a);
  final col = a.isLender ? kGreen : kIndigo;
  final ratio = lend.coverageRatio(a);
  final girvi = lend.collateralsOf(a.id).where((x) => x.active).length;
  final high = ratio != null && ratio >= 0.85;
  final sub = StringBuffer(
      'Mool ${money(c.principal)} • ${lend.extraLabel} ${money(c.interest)}');
    if (girvi > 0) sub.write('\n💎 Girvi: $girvi saaman');
  final due = lend.dueOf(a);
  final late = due != null && due.late;
  if (late) sub.write('\n⏰ ${due.daysLate} din late');
  return Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Card(
      child: ListTile(
        dense: true,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  LoanDetailPage(lend: lend, shop: shop, loanId: a.id)),
        ),
        leading: CircleAvatar(
          radius: 18,
          backgroundColor: col.withValues(alpha: 0.12),
          child: Text(a.name.isEmpty ? '?' : a.name[0].toUpperCase(),
              style: TextStyle(
                  color: col, fontWeight: FontWeight.w700, fontSize: 14)),
        ),
        title: Text(a.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        subtitle: Text(sub.toString(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: high ? kAmber : kMuted)),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(money(c.totalDue), style: numStyle(14, a.closed ? kMuted : col)),
            Text(a.closed ? 'band' : 'kul baaki',
                style: TextStyle(fontSize: 10, color: a.closed ? kMuted : col)),
          ],
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// NAYA / EDIT KHATA SHEET
// ---------------------------------------------------------------------------
class LoanSheet extends StatefulWidget {
  final LendingStore lend;
  final bool isLender;
  final LoanAccount? existing;
  const LoanSheet(
      {super.key, required this.lend, required this.isLender, this.existing});

  @override
  State<LoanSheet> createState() => _LoanSheetState();
}

class _LoanSheetState extends State<LoanSheet> {
  late final TextEditingController nameC;
  late final TextEditingController amountC = TextEditingController();
  late final TextEditingController rateC;
  late final TextEditingController noteC;
  late final TextEditingController phoneC;
  final TextEditingController girviTextC = TextEditingController();
  final TextEditingController girviValC = TextEditingController();
  late RateUnit unit;
  late bool compound;
  late DateTime date;
  PaymentMode mode = PaymentMode.cash;
  bool withGirvi = false;

  bool get isEdit => widget.existing != null;
  LendingStore get lend => widget.lend;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    nameC = TextEditingController(text: e?.name ?? '');
    rateC = TextEditingController(text: e == null ? '' : plainAmount(e.rate));
    noteC = TextEditingController(text: e?.note ?? '');
    phoneC = TextEditingController(text: e?.phone ?? '');
    unit = e?.unit ?? RateUnit.perMonth;
    compound = e?.compound ?? false;
    date = e?.startDate ?? DateTime.now();
  }

  @override
  void dispose() {
    nameC.dispose();
    amountC.dispose();
    rateC.dispose();
    noteC.dispose();
    phoneC.dispose();
    girviTextC.dispose();
    girviValC.dispose();
    super.dispose();
  }

  void _save() {
    final name = nameC.text.trim();
    final rate = parseAmount(rateC.text);
    if (name.isEmpty) {
      snack(context, 'Naam daalein');
      return;
    }
    if (rate == null || rate < 0) {
      snack(context, '${lend.extraLabel} ki dar daalein (bina ${lend.extraLabel.toLowerCase()} ho to 0)');
      return;
    }
    final ex = widget.existing;
    if (ex != null) {
      ex
        ..name = name
        ..rate = rate
        ..unit = unit
        ..compound = compound
        ..startDate = date
        ..note = noteC.text.trim()
        ..phone = phoneC.text.trim();
      lend.editLoan(ex);
      Navigator.pop(context);
      return;
    }
    final amount = parseAmount(amountC.text);
    if (amount == null || amount <= 0) {
      snack(context, 'Sahi rakam daalein');
      return;
    }
    final a = LoanAccount(
      id: newId(),
      name: name,
      isLender: widget.isLender,
      rate: rate,
      unit: unit,
      compound: compound,
      startDate: date,
      note: noteC.text.trim(),
      phone: phoneC.text.trim(),
    );
    lend.addLoan(a, amount, mode: mode);
    final gt = girviTextC.text.trim();
    if (withGirvi && gt.isNotEmpty) {
      lend.upsertCollateral(Collateral(
        id: newId(),
        loanId: a.id,
        text: gt,
        value: parseAmount(girviValC.text) ?? 0,
        givenDate: date,
      ));
    }
    Navigator.pop(context);
    if (withGirvi) {
      snack(context, 'Photo jodne ke liye khate mein girvi saaman kholein');
    }
  }

  @override
  Widget build(BuildContext context) {
    final col = widget.isLender ? kGreen : kIndigo;
    final x = lend.extraLabel;
    return SheetFrame(
      title: isEdit
          ? 'Khata Edit'
          : (widget.isLender ? 'Naya Khata - Maine Diya' : 'Naya Khata - Maine Liya'),
      color: col,
      children: [
        TextField(
          controller: nameC,
          autofocus: !isEdit,
          decoration: appInput(context,
              widget.isLender ? 'Kisko diya (naam)' : 'Kisse liya (naam)',
              filled: true),
        ),
        if (!isEdit) ...[
          const SizedBox(height: 10),
          TextField(
            controller: amountC,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: numStyle(20, col),
            decoration: appInput(context, 'Mool rakam (₹)',
                prefix: const Icon(Icons.currency_rupee, size: 20),
                filled: true),
          ),
        ],
                const SizedBox(height: 10),
        TextField(
          controller: phoneC,
          keyboardType: TextInputType.phone,
          decoration: appInput(context, 'Phone number (WhatsApp ke liye, Optional)',
              filled: true),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: rateC,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: appInput(context, '$x ki dar', filled: true),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: pillChip(
              context: context,
                            label: '% mahina',
              selected: unit == RateUnit.perMonth,
              onTap: () => setState(() => unit = RateUnit.perMonth),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: pillChip(
              context: context,
              label: '% saal',
              selected: unit == RateUnit.perYear,
              onTap: () => setState(() => unit = RateUnit.perYear),
            ),
          ),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: compound,
          onChanged: (v) => setState(() => compound = v),
          title: Text('$x par bhi $x (compound)',
              style: const TextStyle(fontSize: 13)),
                    subtitle: Text('Band ho to sirf mool par $x lagega (simple)',
              style: TextStyle(fontSize: 11, color: kMuted)),
        ),
        Row(children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.calendar_today, size: 15),
            label: Text(formatDate(date), style: const TextStyle(fontSize: 12)),
            onPressed: () async {
              final d = await _pickDate(context, date);
              if (d != null) setState(() => date = d);
            },
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: noteC,
              decoration: appInput(context, 'Note (Optional)', filled: true),
            ),
          ),
        ]),
        if (!isEdit) ...[
          const SizedBox(height: 10),
          cashUpiRow(context, mode, (m) => setState(() => mode = m),
              upiLabel: '📱 UPI'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: withGirvi,
            onChanged: (v) => setState(() => withGirvi = v),
            title: const Text('Girvi ke saath', style: TextStyle(fontSize: 13)),
          ),
          if (withGirvi) ...[
            TextField(
              controller: girviTextC,
              decoration: appInput(context, 'Saaman (jaise sone ki chain 12g 22K)',
                  filled: true),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: girviValC,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration:
                  appInput(context, 'Andaazan keemat (₹)', filled: true),
            ),
          ],
        ],
        const SizedBox(height: 16),
        bigButton(isEdit ? 'Update' : 'Khata Banayein', col, _save),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// PAYMENT / MOOL SHEET
// ---------------------------------------------------------------------------
class LendTxnSheet extends StatefulWidget {
  final LendingStore lend;
  final LoanAccount loan;
  final LoanTxnKind kind;
  final LoanTxn? existing;
  const LendTxnSheet({
    super.key,
    required this.lend,
    required this.loan,
    required this.kind,
    this.existing,
  });

  @override
  State<LendTxnSheet> createState() => _LendTxnSheetState();
}

class _LendTxnSheetState extends State<LendTxnSheet> {
  late final TextEditingController amountC = TextEditingController(
      text: widget.existing == null ? '' : plainAmount(widget.existing!.amount));
  late final TextEditingController noteC =
      TextEditingController(text: widget.existing?.note ?? '');
  late DateTime date = widget.existing?.date ?? DateTime.now();
  late PaymentMode mode = widget.existing?.mode ?? PaymentMode.cash;

  bool get isEdit => widget.existing != null;
  bool get isPay => widget.kind != LoanTxnKind.disbursal;
  bool get isWaiver => widget.kind == LoanTxnKind.waiver;

  @override
  void dispose() {
    amountC.dispose();
    noteC.dispose();
    super.dispose();
  }

  String get _title {
    final a = widget.loan;
    if (isWaiver) return 'Baaki maaf';
    if (isPay) return a.isLender ? 'Payment mili' : 'Payment di';
    return a.isLender ? 'Mool badhaya' : 'Aur liya';
  }

  // payment se pehle dikhata hai ki kitna byaj mein jayega aur kitna mool mein
  String? _preview() {
    if (!isPay) return null;
    final amt = parseAmount(amountC.text);
    if (amt == null || amt <= 0) return null;
    final others = widget.lend
        .txnsOf(widget.loan.id)
        .where((t) => t.id != widget.existing?.id)
        .toList();
    final tmp = LoanTxn(
      id: '__tmp__',
      loanId: widget.loan.id,
      kind: widget.kind,
      amount: amt,
      date: date,
    );
    final c = computeLoan(widget.loan, [...others, tmp], DateTime.now());
    for (final r in c.rows) {
      if (r.txnId == '__tmp__') {
        return '${widget.lend.extraLabel} mein: ${money(r.interestPart)}   •   Mool mein: ${money(r.principalPart)}';
      }
    }
    return null;
  }

  void _save() {
    final amount = parseAmount(amountC.text);
    if (amount == null || amount <= 0) {
      snack(context, 'Sahi rakam daalein');
      return;
    }
        if (isWaiver) {
      final others = widget.lend
          .txnsOf(widget.loan.id)
          .where((t) => t.id != widget.existing?.id)
          .toList();
      final probe = computeLoan(
          widget.loan,
          [
            ...others,
            LoanTxn(
              id: '__w__',
              loanId: widget.loan.id,
              kind: LoanTxnKind.waiver,
              amount: amount,
              date: date,
            ),
          ],
          DateTime.now());
      if (probe.principal < -0.5) {
        snack(context, 'Maafi baaki rakam se zyada nahi ho sakti');
        return;
      }
    }
    final t = LoanTxn(
      id: widget.existing?.id ?? newId(),
      loanId: widget.loan.id,
      kind: widget.kind,
      amount: amount,
      date: date,
      mode: mode,
      note: noteC.text.trim(),
    );
    if (isEdit) {
      widget.lend.updateTxn(t);
    } else {
      widget.lend.addTxn(t);
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final col = widget.loan.isLender ? kGreen : kIndigo;
    final pv = _preview();
    return SheetFrame(
      title: '${isEdit ? 'Edit: ' : ''}$_title - ${widget.loan.name}',
      color: col,
      children: [
        TextField(
          controller: amountC,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: numStyle(20, col),
          decoration: appInput(context, 'Rakam (₹)',
              prefix: const Icon(Icons.currency_rupee, size: 20), filled: true),
        ),
        if (pv != null) ...[
          const SizedBox(height: 8),
          Text(pv,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: col)),
        ],
        const SizedBox(height: 10),
        Row(children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.calendar_today, size: 15),
            label: Text(formatDate(date), style: const TextStyle(fontSize: 12)),
            onPressed: () async {
              final d = await _pickDate(context, date);
              if (d != null) setState(() => date = d);
            },
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: noteC,
              decoration: appInput(context, 'Note (Optional)', filled: true),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        cashUpiRow(context, mode, (m) => setState(() => mode = m),
            upiLabel: '📱 UPI'),
        const SizedBox(height: 16),
        bigButton(isEdit ? 'Update' : 'Save', col, _save),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// GIRVI SAAMAN SHEET (photo ke saath)
// ---------------------------------------------------------------------------
class CollateralSheet extends StatefulWidget {
  final LendingStore lend;
  final LoanAccount loan;
  final Collateral? existing;
  const CollateralSheet(
      {super.key, required this.lend, required this.loan, this.existing});

  @override
  State<CollateralSheet> createState() => _CollateralSheetState();
}

class _CollateralSheetState extends State<CollateralSheet> {
  late final TextEditingController textC =
      TextEditingController(text: widget.existing?.text ?? '');
  late final TextEditingController valC = TextEditingController(
      text: widget.existing == null ? '' : plainAmount(widget.existing!.value));
  late DateTime date = widget.existing?.givenDate ?? DateTime.now();
  late List<String> itemPh = [...?widget.existing?.itemPhotos];
  late List<String> docPh = [...?widget.existing?.docPhotos];
  final List<String> _added = [];
  final List<String> _removed = [];
  bool _saved = false;

  bool get isEdit => widget.existing != null;
  LendingStore get lend => widget.lend;

  @override
  void dispose() {
    if (!_saved) unawaited(_deletePhotos(_added)); // cancel par nayi photo hatao
    textC.dispose();
    valC.dispose();
    super.dispose();
  }

  Future<void> _add(List<String> target) async {
    final cam = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Camera'),
            onTap: () => Navigator.pop(ctx, true),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Gallery'),
            onTap: () => Navigator.pop(ctx, false),
          ),
        ]),
      ),
    );
    if (cam == null) return;
    try {
      final n = await pickAndSavePhoto(camera: cam);
      if (n == null || !mounted) return;
      setState(() {
        target.add(n);
        _added.add(n);
      });
    } catch (e) {
      if (mounted) snack(context, 'Photo nahi mil payi: $e');
    }
  }

  void _removePhoto(List<String> target, String n) {
    setState(() {
      target.remove(n);
      if (_added.contains(n)) {
        _added.remove(n);
        unawaited(_deletePhotos([n]));
      } else {
        _removed.add(n);
      }
    });
  }

  void _save() {
    final t = textC.text.trim();
    if (t.isEmpty) {
      snack(context, 'Saaman ka vivaran likhein');
      return;
    }
    final ex = widget.existing;
    lend.upsertCollateral(Collateral(
      id: ex?.id ?? newId(),
      loanId: widget.loan.id,
      text: t,
      value: parseAmount(valC.text) ?? 0,
      itemPhotos: itemPh,
      docPhotos: docPh,
      givenDate: date,
      returnedDate: ex?.returnedDate,
    ));
    _saved = true;
    unawaited(_deletePhotos(_removed));
    Navigator.pop(context);
  }

  Widget _photoRow(String title, List<String> list) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(title,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final n in list)
            LendPhoto(name: n, onRemove: () => _removePhoto(list, n)),
          GestureDetector(
            onTap: () => _add(list),
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderOf(context)),
              ),
              child: const Icon(Icons.add_a_photo_outlined, color: kMuted),
            ),
          ),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ex = widget.existing;
    final lender = widget.loan.isLender;
    return SheetFrame(
      title: isEdit ? 'Girvi Saaman Edit' : 'Girvi Saaman Jodo',
      color: kAmber,
      children: [
        TextField(
          controller: textC,
          autofocus: !isEdit,
          maxLines: 2,
          minLines: 1,
          decoration: appInput(
              context, 'Vivaran (jaise sone ki chain 12g 22K / Activa MP07..)',
              filled: true),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: TextField(
              controller: valC,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration:
                  appInput(context, 'Andaazan keemat (₹)', filled: true),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.calendar_today, size: 15),
            label: Text(formatDate(date), style: const TextStyle(fontSize: 12)),
            onPressed: () async {
              final d = await _pickDate(context, date);
              if (d != null) setState(() => date = d);
            },
          ),
        ]),
        _photoRow('Saaman ki photo', itemPh),
        _photoRow('Kagaz ki photo', docPh),
        const SizedBox(height: 16),
        bigButton(isEdit ? 'Update' : 'Save', kAmber, _save),
        if (ex != null) ...[
          const SizedBox(height: 8),
          if (ex.active)
            OutlinedButton(
              onPressed: () {
                lend.returnCollateral(ex.id, DateTime.now());
                _saved = true;
                Navigator.pop(context);
              },
              child: Text(lender ? 'Saaman wapas diya' : 'Saaman wapas mila'),
            )
          else
            OutlinedButton(
              onPressed: () {
                lend.reopenCollateral(ex.id);
                _saved = true;
                Navigator.pop(context);
              },
              child: const Text('Phir girvi par dikhao'),
            ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () async {
              final ok = await confirmDialog(context, 'Saaman hatayein?',
                  'Ye saaman aur uski photo hamesha ke liye hat jayegi.');
              if (!ok || !context.mounted) return;
              lend.removeCollateral(ex.id);
              _saved = true;
              Navigator.pop(context);
            },
            child: const Text('Saaman hatayein',
                style: TextStyle(color: kCoral)),
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// KHATA DETAIL PAGE
// ---------------------------------------------------------------------------
class LoanDetailPage extends StatelessWidget {
  final LendingStore lend;
  final Store shop;
  final String loanId;
  const LoanDetailPage(
      {super.key, required this.lend, required this.shop, required this.loanId});

  void _txn(BuildContext context, LoanAccount a, LoanTxnKind k,
      {LoanTxn? existing}) {
    showAppSheet<void>(
      context,
      (_) => LendTxnSheet(lend: lend, loan: a, kind: k, existing: existing),
    );
  }

  Widget _girviCard(BuildContext context, LoanAccount a, Collateral c) {
    final photos = [...c.itemPhotos, ...c.docPhotos];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => showAppSheet<void>(
              context, (_) => CollateralSheet(lend: lend, loan: a, existing: c)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                    child: Text(c.text,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (c.active ? kAmber : kGreen).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      c.active
                          ? 'Girvi par'
                          : 'Chhud gaya ${formatDate(c.returnedDate!)}',
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: c.active ? kAmber : kGreen),
                    ),
                  ),
                ]),
                const SizedBox(height: 4),
                Text(
                  '${c.value > 0 ? 'Keemat ${money(c.value)} • ' : ''}${a.isLender ? 'Mere paas hai' : 'Unke paas hai'} • ${formatDate(c.givenDate)}',
                  style: const TextStyle(fontSize: 11, color: kMuted),
                ),
                if (photos.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 56,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final n in photos)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: LendPhoto(name: n, size: 56),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: lend,
      builder: (context, _) {
        final a = lend.loanById(loanId);
        if (a == null) {
          return const Scaffold(body: Center(child: Text('Khata nahi mila')));
        }
        final c = lend.calc(a);
        final col = a.isLender ? kGreen : kIndigo;
        final x = lend.extraLabel;
        final girvi = lend.collateralsOf(a.id)
          ..sort((p, q) => q.givenDate.compareTo(p.givenDate));
        final ratio = lend.coverageRatio(a);
        final rows = c.rows.reversed.toList();

        return Scaffold(
          appBar: AppBar(
            title: Text(a.name),
            actions: [
              PopupMenuButton<int>(
                onSelected: (v) async {
                                    if (v == 4) {
                    final m = await shareLoanPdf(lend, shop.shopName, a);
                    if (m != null && context.mounted) snack(context, m);
                  } else if (v == 0) {
                    Clipboard.setData(ClipboardData(
                        text: lend.reminder(a, shop.shopName, upiId: shop.upiId)));
                    snack(context, 'Message copy ho gaya');
                  } else if (v == 1) {
                    showAppSheet<void>(
                        context,
                        (_) => LoanSheet(
                            lend: lend, isLender: a.isLender, existing: a));
                  } else if (v == 2) {
                  await closeLoanFlow(context, lend, a);
                  } else if (v == 3) {
                    final ok = await confirmDialog(context, 'Khata hatayein?',
                        '${a.name} ka poora khata, saari entries aur girvi ki photo hat jayengi.');
                    if (ok && context.mounted) {
                      Navigator.pop(context);
                      lend.removeLoan(a.id);
                    }
                  }
                },
                itemBuilder: (_) => [
                                    const PopupMenuItem(value: 4, child: Text('Statement PDF bhejein')),
                  const PopupMenuItem(value: 0, child: Text('Reminder message copy')),
                  const PopupMenuItem(value: 1, child: Text('Khata edit')),
                  PopupMenuItem(
                      value: 2,
                      child: Text(a.closed ? 'Khata phir kholein' : 'Khata band karein')),
                  const PopupMenuItem(value: 3, child: Text('Khata hatayein')),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: col.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: col.withValues(alpha: 0.3)),
                ),
                child: Column(children: [
                  Text(a.isLender ? 'Aapko wapas aana hai' : 'Aapko dena hai',
                      style: TextStyle(
                          color: col, fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(money(c.totalDue), style: numStyle(26, col)),
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: Column(children: [
                        const Text('Mool',
                            style: TextStyle(fontSize: 11, color: kMuted)),
                        Text(money(c.principal), style: numStyle(14, col)),
                      ]),
                    ),
                    Expanded(
                      child: Column(children: [
                        Text('$x (abhi tak)',
                            style: const TextStyle(fontSize: 11, color: kMuted)),
                        Text(money(c.interest), style: numStyle(14, col)),
                      ]),
                    ),
                    Expanded(
                      child: Column(children: [
                        Text('$x ${a.isLender ? 'mila' : 'diya'}',
                            style: const TextStyle(fontSize: 11, color: kMuted)),
                        Text(money(c.interestPaidTotal), style: numStyle(14, col)),
                      ]),
                    ),
                  ]),
                ]),
              ),
              const SizedBox(height: 8),
              Text(
                '${a.rateLabel} • ${a.compound ? '$x par $x' : 'simple'} • ${formatDate(a.startDate)} se${a.closed ? ' • BAND' : ''}'
                '${a.note.isNotEmpty ? '\n${a.note}' : ''}',
                style: const TextStyle(fontSize: 11, color: kMuted),
              ),
                            Builder(builder: (_) {
                final d = lend.dueOf(a);
                if (d == null) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    d.late
                        ? '⏰ ${d.daysLate} din late (due ${formatDate(d.date)}) • mahine ka $x ≈ ${money(d.monthlyExtra)}'
                        : 'Agli due: ${formatDate(d.date)} • mahine ka $x ≈ ${money(d.monthlyExtra)}',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: d.late ? kCoral : col),
                  ),
                );
              }),
              if (ratio != null && ratio >= 0.85) ...[
                const SizedBox(height: 10),
                AlertBanner(
                  icon: Icons.warning_amber_rounded,
                  color: kAmber,
                  text:
                      'Baaki ${money(c.totalDue)} hai, girvi ki keemat ${money(lend.collateralsOf(a.id).where((q) => q.active).fold<double>(0, (s, q) => s + q.value))}. Zamaanat kam padne wali hai.',
                  onTap: () {},
                ),
              ],
              Row(children: [
                Expanded(child: sectionTitle('Girvi saaman')),
                TextButton.icon(
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Jodo', style: TextStyle(fontSize: 12)),
                  onPressed: () => showAppSheet<void>(
                    context,
                    (_) => CollateralSheet(lend: lend, loan: a),
                  ),
                ),
              ]),
              if (girvi.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(bottom: 4),
                  child: Text('Koi girvi nahi',
                      style: TextStyle(fontSize: 12, color: kMuted)),
                ),
              for (final g in girvi) _girviCard(context, a, g),
              sectionTitle('Statement (tap karke edit, swipe karke delete)'),
              for (final r in rows)
                DeletableCard(
                  dismissKey: ValueKey(r.txnId),
                  confirm: () => confirmDialog(context, 'Hatayein?',
                      'Ye entry hat jayegi aur $x dobara jodi jayegi.'),
                  onDelete: () => lend.removeTxn(r.txnId),
                  child: ListTile(
                    dense: true,
                    onTap: () {
                      final t = lend.txns.firstWhere((t) => t.id == r.txnId);
                      _txn(context, a, t.kind, existing: t);
                    },
                    title: Text(_rowTitle(a, r),
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      '${formatDate(r.date)}'
                      '${r.paid > 0 ? '\n$x ${money(r.interestPart)} • Mool ${money(r.principalPart)}' : ''}',
                      style: const TextStyle(fontSize: 11, color: kMuted),
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          money(r.paid > 0 ? r.paid : r.principalAdded),
                                                    style: numStyle(
                              14,
                              r.label == 'Maafi'
                                  ? kCoral
                                  : (r.paid > 0 ? kGreen : kAmber)),
                        ),
                        Text('baaki ${money(r.totalBal)}',
                            style: const TextStyle(fontSize: 10, color: kMuted)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
              child: Row(children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: FilledButton.tonal(
                      onPressed: () => _txn(context, a, LoanTxnKind.disbursal),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(a.isLender ? 'Mool badhao' : 'Aur liya',
                            style: const TextStyle(fontSize: 12)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: col),
                      onPressed: () => _txn(context, a, LoanTxnKind.payment),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(a.isLender ? 'Payment mili' : 'Payment di',
                            style: const TextStyle(fontSize: 12)),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// GIRVI LIST PAGE (abhi girvi par sab saaman, current role ke hisab se)
// ---------------------------------------------------------------------------
class GirviListPage extends StatelessWidget {
  final LendingStore lend;
  final Store shop;
  const GirviListPage({super.key, required this.lend, required this.shop});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: lend,
      builder: (context, _) {
        final g = lend.giverView;
        final list = lend.collaterals.where((c) {
          final l = lend.loanById(c.loanId);
          return l != null && l.isLender == g && c.active;
        }).toList()
          ..sort((a, b) => b.givenDate.compareTo(a.givenDate));
        final total = list.fold<double>(0, (s, c) => s + c.value);
        return Scaffold(
          appBar: AppBar(title: Text('Girvi Saaman (${_roleLabel(g)})')),
          body: list.isEmpty
              ? emptyState(Icons.diamond_outlined, 'Abhi kuch girvi par nahi',
                  'Khate ke andar se girvi saaman jodein')
              : ListView(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                  children: [
                    StatBox(
                        label: 'Kul keemat (${list.length} saaman)',
                        value: money(total),
                        color: kAmber),
                    const SizedBox(height: 10),
                    for (final c in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: ListTile(
                            dense: true,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => LoanDetailPage(
                                    lend: lend, shop: shop, loanId: c.loanId),
                              ),
                            ),
                            leading: c.itemPhotos.isNotEmpty
                                ? LendPhoto(name: c.itemPhotos.first, size: 40)
                                : const Icon(Icons.diamond_outlined,
                                    color: kAmber),
                            title: Text(c.text,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w600)),
                            subtitle: Text(
                                '${lend.loanById(c.loanId)?.name ?? ''} • ${formatDate(c.givenDate)}',
                                style: const TextStyle(
                                    fontSize: 11, color: kMuted)),
                            trailing: Text(c.value > 0 ? money(c.value) : '-',
                                style: numStyle(13, kAmber)),
                          ),
                        ),
                      ),
                  ],
                ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// लेन-देन SETTINGS
// ---------------------------------------------------------------------------
class LendingSettingsPage extends StatelessWidget {
  final LendingStore lend;
  final Store shop;
  const LendingSettingsPage({super.key, required this.lend, required this.shop});

  Future<bool> _pinOk(BuildContext context) async {
    if (!shop.hasPin) return true;
    final cur = await promptText(context, 'PIN daalein', pin: true);
    if (cur == null) return false;
    if (!shop.checkPin(cur)) {
      if (context.mounted) snack(context, 'Galat PIN');
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: lend,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('लेन-देन Settings')),
          body: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              
              Card(
                child: ListTile(
                  dense: true,
                  title: const Text('Extra rakam ka naam',
                      style: TextStyle(fontSize: 13)),
                  subtitle: Text(
                      '"${lend.extraLabel}" (jaise Byaj, Sood, Bhaav, Extra)',
                      style: const TextStyle(fontSize: 11, color: kMuted)),
                  trailing: const Icon(Icons.edit, size: 16),
                  onTap: () async {
                    final v = await promptText(context, 'Extra rakam ka naam',
                        label: 'Naam', initial: lend.extraLabel);
                    if (v != null) lend.setExtraLabel(v);
                  },
                ),
              ),
              const SizedBox(height: 10),
              Card(
                child: SwitchListTile(
                  dense: true,
                  value: lend.hideShop,
                  title: const Text('Dukaan Hisab chhupao',
                      style: TextStyle(fontSize: 13)),
                  subtitle: const Text(
                      'Sirf लेन-देन dikhega. Dukaan ka data safe rahega.',
                      style: TextStyle(fontSize: 11, color: kMuted)),
                  onChanged: (v) async {
                    if (v && !await _pinOk(context)) return;
                    lend.setHideShop(v);
                  },
                ),
              ),
              const SizedBox(height: 10),
              Card(
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.delete_forever,
                      color: kCoral, size: 20),
                  title: const Text('लेन-देन ka saara data hatayein',
                      style: TextStyle(
                          fontSize: 13,
                          color: kCoral,
                          fontWeight: FontWeight.w600)),
                  onTap: () async {
                    if (!await _pinOk(context) || !context.mounted) return;
                    final ok = await confirmDialog(
                        context,
                        'Saara data hatayein?',
                        'Saare khate, entries aur girvi ki photo hat jayengi. Dukaan Hisab ko kuch nahi hoga.',
                        yes: 'Haan, hatao');
                    if (ok) {
                      lend.clearAll();
                      if (context.mounted) snack(context, 'लेन-देन ka data hat gaya');
                    }
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// BACKUP HELPERS (BackupPage ke _export / _importFile ki jagah)
// ---------------------------------------------------------------------------
Future<void> shareZipBackup(Store shop, LendingStore lend) async {
  final dir = await getTemporaryDirectory();
  final now = DateTime.now();
  final stamp = '${now.year}-${two(now.month)}-${two(now.day)}';
  final f = File('${dir.path}/munim_backup_$stamp.zip');
  await f.writeAsBytes(await buildZipBackup(shop, lend));
  await Share.shareXFiles(
    [XFile(f.path)],
    subject: '${shop.shopName} Backup (${formatDate(now)})',
    text: '${shop.shopName} ka backup (Dukaan + लेन-देन + photo). Safe jagah save karein.',
  );
  shop.markBackup('Backup (zip) share kiya');
}

// null = user ne cancel kiya; warna message lautata hai
Future<String?> importBackupFile(
    BuildContext context, Store shop, LendingStore lend) async {
  final res = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['zip', 'json', 'txt'],
  );
  if (res == null || res.files.isEmpty) return null;
  final path = res.files.single.path;
  if (path == null) return null;
  if (!context.mounted) return null;
  final ok = await confirmDialog(
    context,
    'File se Restore karein?',
    'Abhi ka Dukaan data chuni hui file se badal jayega. Agar file mein लेन-देन ka data hai to wo bhi badlega; nahi hai to लेन-देन jaisa hai waisa rahega.',
    yes: 'Haan, restore karo',
  );
  if (!ok) return null;
  final err = await restoreBackupBytes(shop, lend, await File(path).readAsBytes());
  return err ?? 'Restore ho gaya ✅';
}
// ===========================================================================
// LENA-DEN KHATA - PART 3: due / late hisab + PDF + Excel statement
// Part 1 aur Part 2 ke saath main.dart mein paste karein.
// (_r2, _pm, _d0, _daysBetween, _anniv pehle se main.dart / Part 1 mein hain)
// ===========================================================================

// ---------------------------------------------------------------------------
// 1. DUE / LATE
//    Due tareekh: khate ki shuruaati tareekh ke din par har mahine.
//    Last payment (ya khata shuru hone) ke baad jo agli due tareekh aati hai,
//    uske nikal jane par bhi payment na aayi ho to khata "late" hai.
// ---------------------------------------------------------------------------
class LoanDue {
  final DateTime date; // agli (ya nikal chuki) due tareekh
  final bool late;
  final int daysLate;
  final double monthlyExtra; // mool par ek mahine ka andaazan extra
  LoanDue(this.date, this.late, this.daysLate, this.monthlyExtra);
}

class DueSummary {
  final int late;
  final double amount;
  DueSummary(this.late, this.amount);
}

extension LoanDueX on LendingStore {
  LoanDue? dueOf(LoanAccount a, [DateTime? now]) {
    if (a.closed) return null;
    final c = calc(a, now);
    if (c.principal <= 0 && c.interest < 0.5) return null;
    final today = _d0(now ?? DateTime.now());
    final start = _d0(a.startDate);

    DateTime ref = start;
    for (final t in txnsOf(a.id)) {
      if (t.kind == LoanTxnKind.payment && _d0(t.date).isAfter(ref)) {
        ref = _d0(t.date);
      }
    }
    var k = (ref.year - start.year) * 12 + ref.month - start.month;
    var an = _anniv(start, k);
    if (!an.isAfter(ref)) an = _anniv(start, k + 1);

    final late = an.isBefore(today);
    final p = math.max(0.0, c.principal);
    final monthly = a.unit == RateUnit.perMonth
        ? p * a.rate / 100
        : p * a.rate / 100 / 12;
    return LoanDue(an, late, late ? _daysBetween(an, today) : 0, monthly);
  }

  // current role ke khate: kitne late hain, aur is mahine (ya pehle) ka kitna extra baaki
  DueSummary dueSummary(bool giver) {
    final now = DateTime.now();
    var late = 0;
    var amount = 0.0;
    for (final l in loansFor(giver)) {
      final d = dueOf(l, now);
      if (d == null) continue;
      final thisMonth = d.date.year == now.year && d.date.month == now.month;
      if (d.late) late++;
      if (d.late || thisMonth) amount += math.max(0, calc(l, now).interest);
    }
    return DueSummary(late, amount);
  }
}

// ---------------------------------------------------------------------------
// 2. PDF (ek ya zyada khate; dono party ko dikhane layak statement)
// ---------------------------------------------------------------------------
Future<List<int>> buildLoansPdf(
    LendingStore lend, String owner, List<LoanAccount> loans) async {
  final doc = pw.Document(theme: await _pdfTheme());
  final x = lend.extraLabel;
  final now = DateTime.now();

  pw.Widget h(String text) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 12, bottom: 5),
        child: pw.Text(text,
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
      );

  pw.Widget tbl(List<String> head, List<List<String>> data,
      {Map<int, pw.TableColumnWidth>? widths, Map<int, pw.Alignment>? align}) {
    return pw.TableHelper.fromTextArray(
      headers: head,
      data: data,
      columnWidths: widths,
      cellAlignments: align,
      headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
      cellStyle: pw.TextStyle(fontSize: 8),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
    );
  }

  for (final a in loans) {
    final c = lend.calc(a, now);
    final girvi = lend.collateralsOf(a.id)
      ..sort((p, q) => p.givenDate.compareTo(q.givenDate));
    final due = lend.dueOf(a, now);
    final sm = lend.summaryOf(a, now);

    final rows = <List<String>>[];
    for (final r in c.rows) {
      rows.add([
        formatDate(r.date),
        _rowTitle(a, r),
        plainAmount(_r2(r.paid > 0 ? r.paid : r.principalAdded)),
        r.paid > 0 ? plainAmount(_r2(r.interestPart)) : '',
        r.paid > 0 ? plainAmount(_r2(r.principalPart)) : '',
        plainAmount(_r2(r.principalBal)),
        plainAmount(_r2(r.interestBal)),
        plainAmount(_r2(r.totalBal)),
      ]);
    }
    rows.add([
      formatDate(now),
      'Aaj tak ka hisab',
      '',
      '',
      '',
      plainAmount(_r2(c.principal)),
      plainAmount(_r2(c.interest)),
      plainAmount(_r2(c.totalDue)),
    ]);

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (ctx) => [
        pw.Text('$owner - लेन-देन Khata',
            style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold)),
        pw.Text('Statement: ${formatDateTime(now)}',
            style: const pw.TextStyle(fontSize: 9)),
        h('Khata: ${a.name} (${a.isLender ? 'paisa diya gaya' : 'paisa liya gaya'})'),
        tbl(['Cheez', 'Vivaran'], [
          ['$x ki dar', a.rateLabel],
          ['Tarika', a.compound ? '$x par $x (compound)' : 'Simple (sirf mool par)'],
          ['Shuru', formatDate(a.startDate)],
          ['Mool baaki', _pm(c.principal)],
          ['$x baaki (abhi tak)', _pm(c.interest)],
          ['Kul baaki', _pm(c.totalDue)],
          ['$x ${a.isLender ? 'mila' : 'diya'} (ab tak)', _pm(c.interestPaidTotal)],
          ['Kul mool ${a.isLender ? 'diya' : 'liya'}', _pm(sm.given)],
          ['Kul payment ${a.isLender ? 'mili' : 'di'}', _pm(sm.paid)],
          if (sm.waived > 0.004) ['Maaf kiya', _pm(sm.waived)],
          if (due != null)
            [
              due.late ? 'Late' : 'Agli due tareekh',
              due.late
                  ? '${due.daysLate} din (due ${formatDate(due.date)})'
                  : formatDate(due.date)
            ],
          if (a.note.isNotEmpty) ['Note', a.note],
        ], widths: {
          0: const pw.FlexColumnWidth(2),
          1: const pw.FlexColumnWidth(4),
        }),
        h('Statement'),
        tbl(
          [
            'Date', 'Vivaran', 'Rakam', '$x mein', 'Mool mein', 'Mool baaki',
            '$x baaki', 'Kul baaki',
          ],
          rows,
          widths: {
            0: const pw.FlexColumnWidth(1.6),
            1: const pw.FlexColumnWidth(2.4),
            2: const pw.FlexColumnWidth(1.3),
            3: const pw.FlexColumnWidth(1.3),
            4: const pw.FlexColumnWidth(1.3),
            5: const pw.FlexColumnWidth(1.5),
            6: const pw.FlexColumnWidth(1.5),
            7: const pw.FlexColumnWidth(1.5),
          },
          align: {
            for (var i = 2; i < 8; i++) i: pw.Alignment.centerRight,
          },
        ),
        if (girvi.isNotEmpty) ...[
          h('Girvi saaman'),
          tbl(
            ['Saaman', 'Keemat', 'Kab rakha', 'Sthiti'],
            [
              for (final g in girvi)
                [
                  g.text,
                  g.value > 0 ? plainAmount(_r2(g.value)) : '-',
                  formatDate(g.givenDate),
                  g.active ? 'Girvi par' : 'Chhud gaya ${formatDate(g.returnedDate!)}',
                ],
            ],
            widths: {
              0: const pw.FlexColumnWidth(4),
              1: const pw.FlexColumnWidth(1.4),
              2: const pw.FlexColumnWidth(1.6),
              3: const pw.FlexColumnWidth(2.2),
            },
          ),
        ],
        pw.SizedBox(height: 14),
        pw.Text(
          'Ye hisab app mein darj entries se bana record hai. Dono party apni '
          'entries se milan kar lein.',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
        ),
      ],
    ));
  }
  return doc.save();
}

// ---------------------------------------------------------------------------
// 3. EXCEL (saare khate: Khate, Statement, Girvi)
// ---------------------------------------------------------------------------
List<int>? buildLendingExcelBytes(LendingStore lend, String owner) {
  final ex = xl.Excel.createExcel();
  ex.rename('Sheet1', 'Khate');
  xl.CellValue t(String s) => xl.TextCellValue(s);
  xl.CellValue n(double v) => xl.DoubleCellValue(_r2(v));
  final x = lend.extraLabel;
  final now = DateTime.now();

  final kh = ex['Khate'];
  kh.appendRow([t(owner), t('लेन-देन Khata')]);
  kh.appendRow([t('Report banaya'), t(formatDateTime(now))]);
  kh.appendRow([t('')]);
  kh.appendRow([
    t('Naam'), t('Kaun'), t('Dar'), t('Tarika'), t('Shuru'), t('Mool baaki'),
    t('$x baaki'), t('Kul baaki'), t('$x mila/diya'), t('Sthiti'), t('Note'),
  ]);
  for (final a in lend.loans) {
    final c = lend.calc(a, now);
    final d = lend.dueOf(a, now);
    kh.appendRow([
      t(a.name),
      t(a.isLender ? 'Maine diya' : 'Maine liya'),
      t(a.rateLabel),
      t(a.compound ? 'Compound' : 'Simple'),
      t(formatDate(a.startDate)),
      n(c.principal),
      n(c.interest),
      n(c.totalDue),
      n(c.interestPaidTotal),
      t(a.closed
          ? 'Band'
          : (d != null && d.late ? 'Late ${d.daysLate} din' : 'Chalu')),
      t(a.note),
    ]);
  }
  kh.appendRow([t('')]);
  kh.appendRow([t('Maine diya - kul baaki'), n(lend.outstanding(true))]);
  kh.appendRow([t('Maine liya - kul baaki'), n(lend.outstanding(false))]);

  final st = ex['Statement'];
  st.appendRow([
    t('Khata'), t('Kaun'), t('Date'), t('Vivaran'), t('Rakam'), t('$x mein'),
    t('Mool mein'), t('Mool baaki'), t('$x baaki'), t('Kul baaki'),
  ]);
  for (final a in lend.loans) {
    final c = lend.calc(a, now);
    for (final r in c.rows) {
      st.appendRow([
        t(a.name),
        t(a.isLender ? 'Maine diya' : 'Maine liya'),
        t(formatDate(r.date)),
        t(_rowTitle(a, r)),
        n(r.paid > 0 ? r.paid : r.principalAdded),
        r.paid > 0 ? n(r.interestPart) : t(''),
        r.paid > 0 ? n(r.principalPart) : t(''),
        n(r.principalBal),
        n(r.interestBal),
        n(r.totalBal),
      ]);
    }
    st.appendRow([
      t(a.name), t(''), t(formatDate(now)), t('Aaj tak ka hisab'), t(''), t(''),
      t(''), n(c.principal), n(c.interest), n(c.totalDue),
    ]);
  }

  final gv = ex['Girvi'];
  gv.appendRow([
    t('Khata'), t('Kaun'), t('Saaman'), t('Keemat'), t('Kab rakha'), t('Sthiti'),
    t('Photo'),
  ]);
  for (final cc in lend.collaterals) {
    final a = lend.loanById(cc.loanId);
    if (a == null) continue;
    gv.appendRow([
      t(a.name),
      t(a.isLender ? 'Mere paas' : 'Unke paas'),
      t(cc.text),
      n(cc.value),
      t(formatDate(cc.givenDate)),
      t(cc.active ? 'Girvi par' : 'Chhud gaya ${formatDate(cc.returnedDate!)}'),
      t('${cc.itemPhotos.length + cc.docPhotos.length} photo (backup zip mein)'),
    ]);
  }
  return ex.save();
}

// ---------------------------------------------------------------------------
// 4. SHARE
// ---------------------------------------------------------------------------
String _safeName(String s) {
  final r = s.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
  return r.isEmpty ? 'khata' : r;
}

// ek khata ka PDF statement bhejna; error ho to message lautata hai
Future<String?> shareLoanPdf(
    LendingStore lend, String owner, LoanAccount a) async {
  try {
    final dir = await getTemporaryDirectory();
    final now = DateTime.now();
    final stamp = '${now.year}-${two(now.month)}-${two(now.day)}';
    final f = File('${dir.path}/khata_${_safeName(a.name)}_$stamp.pdf');
    await f.writeAsBytes(await buildLoansPdf(lend, owner, [a]));
    await Share.shareXFiles(
      [XFile(f.path)],
      subject: '${a.name} - Khata statement (${formatDate(now)})',
      text: lend.reminder(a, owner),
    );
    return null;
  } catch (e) {
    return 'Statement nahi ban paaya: $e';
  }
}

// saare khate: Excel + PDF
Future<String?> shareLendingReport(LendingStore lend, String owner,
    {bool excel = true, bool pdf = true}) async {
  try {
    final dir = await getTemporaryDirectory();
    final now = DateTime.now();
    final stamp = '${now.year}-${two(now.month)}-${two(now.day)}';
    final files = <XFile>[];
    if (excel) {
      final b = buildLendingExcelBytes(lend, owner);
      if (b != null) {
        final f = File('${dir.path}/lena_dena_report_$stamp.xlsx');
        await f.writeAsBytes(b);
        files.add(XFile(f.path));
      }
    }
    if (pdf && lend.loans.isNotEmpty) {
      final f = File('${dir.path}/lena_dena_report_$stamp.pdf');
      await f.writeAsBytes(await buildLoansPdf(lend, owner, lend.loans));
      files.add(XFile(f.path));
    }
    if (files.isEmpty) return 'Abhi koi khata nahi hai';
    await Share.shareXFiles(files,
        subject: '$owner - लेन-देन report (${formatDate(now)})');
    return null;
  } catch (e) {
    return 'Report nahi ban paayi: $e';
  }
}
// ===== UPDATE 1: summary, band karna, WhatsApp, PDF font =====
class LoanSummary {
  final double given, paid, interestPaid, principalPaid, waived, due;
  LoanSummary(this.given, this.paid, this.interestPaid, this.principalPaid,
      this.waived, this.due);
}

extension LoanSummaryX on LendingStore {
  LoanSummary summaryOf(LoanAccount a, [DateTime? now]) {
    final c = calc(a, now);
    var paid = 0.0, pi = 0.0, pp = 0.0, w = 0.0;
    for (final r in c.rows) {
      if (r.label == 'Payment') {
        paid += r.paid;
        pi += r.interestPart;
        pp += r.principalPart;
      } else if (r.label == 'Maafi') {
        w += r.paid;
      }
    }
    return LoanSummary(c.principalGivenTotal, paid, pi, pp, w, c.totalDue);
  }
}

Future<void> closeLoanFlow(
    BuildContext context, LendingStore lend, LoanAccount a) async {
  if (a.closed) {
    lend.setClosed(a.id, false);
    return;
  }
  final s = lend.summaryOf(a);
  final x = lend.extraLabel;
  final girvi = lend.collateralsOf(a.id).where((c) => c.active).length;
  Widget row(String k, String v, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
                child: Text(k,
                    style: const TextStyle(fontSize: 12, color: kMuted))),
            const SizedBox(width: 8),
            Text(v,
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700, color: color)),
          ],
        ),
      );
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Khata band: ${a.name}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            row(a.isLender ? 'Kul mool diya' : 'Kul mool liya', money(s.given)),
            row(a.isLender ? 'Kul payment mili' : 'Kul payment di',
                money(s.paid)),
            row('Isme $x', money(s.interestPaid)),
            row('Isme mool', money(s.principalPaid)),
            if (s.waived > 0.004)
              row('Maaf kiya', money(s.waived), color: kAmber),
            const Divider(height: 18),
            row('Abhi baaki', money(s.due),
                color: s.due.abs() < 1 ? kGreen : kCoral),
            if (s.due.abs() >= 1)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('Abhi rakam baaki hai. Phir bhi band karein?',
                    style: TextStyle(fontSize: 12, color: kCoral)),
              ),
            if (girvi > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                    '$girvi saaman abhi girvi par hai. ${a.isLender ? 'Wapas dena' : 'Wapas lena'} na bhoolein.',
                    style: const TextStyle(fontSize: 12, color: kAmber)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Nahi')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Khata band karo')),
      ],
    ),
  );
  if (ok == true) lend.setClosed(a.id, true);
}

Future<void> whatsappReminder(BuildContext context, LendingStore lend,
    String owner, LoanAccount a, {String upiId = ''}) async {
  var phone = a.phone.trim();
  if (phone.isEmpty) {
    final v = await promptText(context, 'Phone number',
        label: '${a.name} ka number');
    if (v == null || v.trim().isEmpty) return;
    phone = v.trim();
    a.phone = phone;
    lend.editLoan(a);
  }
  var digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.length == 10) digits = '91$digits'; // India ka code
  final uri = Uri.parse(
      'https://wa.me/$digits?text=${Uri.encodeComponent(lend.reminder(a, owner, upiId: upiId))}');
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) snack(context, 'WhatsApp nahi khul paaya');
  } catch (_) {
    if (context.mounted) snack(context, 'WhatsApp nahi khul paaya');
  }
}

Future<pw.ThemeData?> _pdfTheme() async {
  try {
    final base = pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'));
    final deva = pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSansDevanagari-Regular.ttf'));
    return pw.ThemeData.withFont(base: base, bold: base, fontFallback: [deva]);
  } catch (_) {
    return null; // font nahi mila to purana (sirf Roman) PDF
  }
}
// ===========================================================================
// FIRST-TIME ONBOARDING (Warm Terracotta & Ochre Craft)
// ===========================================================================
class _HeaderCurveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path();
    path.lineTo(0, size.height - 26);
    path.quadraticBezierTo(
      size.width / 2,
      size.height + 18,
      size.width,
      size.height - 26,
    );
    path.lineTo(size.width, 0);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _TriangleBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    const step = 14.0;
    final path = Path();
    for (double x = 0; x < size.width + step; x += step) {
      path.moveTo(x, size.height);
      path.lineTo(x + step / 2, 0);
      path.lineTo(x + step, size.height);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class OnboardingPage extends StatefulWidget {
  final Store store;
  final LendingStore lend;
  const OnboardingPage({super.key, required this.store, required this.lend});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final nameC = TextEditingController();
  final List<TextEditingController> partnerCs = [
    TextEditingController(),
    TextEditingController(),
  ];
  bool isPartnership = false;
  AppModule startModule = AppModule.shop;

  @override
  void dispose() {
    nameC.dispose();
    for (final c in partnerCs) {
      c.dispose();
    }
    super.dispose();
  }

  void _addPartnerField() {
    setState(() => partnerCs.add(TextEditingController()));
  }

  void _removePartnerField(int index) {
    if (partnerCs.length <= 2) return;
    setState(() {
      partnerCs[index].dispose();
      partnerCs.removeAt(index);
    });
  }

  void _start() {
    final name = nameC.text.trim();
    if (startModule == AppModule.shop && name.isEmpty) {
      snack(context, 'Apni dukaan ya business ka naam daalein');
      return;
    }
    widget.store.completeOnboarding(
      name: name.isEmpty ? 'Munim' : name,
      partnership: startModule == AppModule.shop && isPartnership,
      partnerNames: partnerCs.map((c) => c.text.trim()).toList(),
    );
    widget.lend.setModule(startModule);
  }

  Widget _modeCard({
    required IconData icon,
    required String title,
    String? badge,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final bg = selected ? const Color(0xFFFFF8F2) : const Color(0xFFFFFBF5);
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? kPrimary : borderOf(context),
              width: selected ? 1.8 : 1,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: kPrimary.withValues(alpha: 0.12),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: selected
                      ? kPrimary.withValues(alpha: 0.14)
                      : kGold.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 24,
                  color: selected ? kPrimary : const Color(0xFFB37412),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? kPrimary : null,
                ),
              ),
              if (badge != null) ...[
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: kGold.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF8C5808),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _typeCard(IconData icon, String label, bool value) {
    final selected = isPartnership == value;
    return Expanded(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          GestureDetector(
            onTap: () => setState(() => isPartnership = value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
              decoration: BoxDecoration(
                color: selected ? const Color(0xFFFFF4E0) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: selected ? kGold : kBorder,
                  width: selected ? 1.6 : 1,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 17,
                    color: selected ? const Color(0xFF9E620A) : kMuted,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? kInk : kMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (selected)
            const Positioned(
              right: -4,
              top: -5,
              child: CircleAvatar(
                radius: 8,
                backgroundColor: kGold,
                child: Icon(Icons.check, size: 11, color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: buildTheme(Brightness.light),
      child: Builder(
        builder: (context) => Scaffold(
      body: Column(
        children: [
          // Curved Terracotta Header
          ClipPath(
            clipper: _HeaderCurveClipper(),
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [kPrimary, kPrimaryDark],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    SizedBox(
                      height: 12,
                      width: double.infinity,
                      child: CustomPaint(painter: _TriangleBorderPainter()),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 38),
                      child: Column(
                        children: [
                          // Golden Coin ₹ Emblem
                          Container(
                            width: 66,
                            height: 66,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(
                                colors: [Color(0xFFF6C667), Color(0xFFD99326)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              border: Border.all(
                                color: const Color(0xFFFDE6B3),
                                width: 3,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.22),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: const Text(
                              '₹',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 34,
                                fontWeight: FontWeight.w800,
                                height: 1,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Munim mein swagat hai',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Aapke vyapar ka sabse bharosemand saathi',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFFF9E5D8),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Scrollable Setup Form
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              children: [
                const Text(
                  'Kya hisab rakhna hai?',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _modeCard(
                        icon: Icons.storefront_rounded,
                        title: 'Dukaan Hisab',
                        badge: 'Bikri & Khata',
                        selected: startModule == AppModule.shop,
                        onTap: () =>
                            setState(() => startModule = AppModule.shop),
                      ),
                      const SizedBox(width: 12),
                      _modeCard(
                        icon: Icons.swap_horiz_rounded,
                        title: 'लेन-देन',
                        badge: 'Byaj & Girvi',
                        selected: startModule == AppModule.lending,
                        onTap: () =>
                            setState(() => startModule = AppModule.lending),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Business Setup',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: nameC,
                          textCapitalization: TextCapitalization.words,
                          decoration: appInput(
                            context,
                            startModule == AppModule.shop
                                ? 'Dukaan / Business ka naam'
                                : 'Aapka naam (Optional)',
                            prefix: Icon(
                              startModule == AppModule.shop
                                  ? Icons.store_outlined
                                  : Icons.person_outline,
                              size: 18,
                              color: kPrimary,
                            ),
                            filled: true,
                          ),
                        ),
                        if (startModule == AppModule.shop) ...[
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              _typeCard(Icons.person_outline, 'Sirf Main', false),
                              const SizedBox(width: 10),
                              _typeCard(Icons.handshake_outlined, 'Partnership', true),
                            ],
                          ),
                          if (isPartnership) ...[
                            const SizedBox(height: 14),
                            for (var i = 0; i < partnerCs.length; i++)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: partnerCs[i],
                                        textCapitalization:
                                            TextCapitalization.words,
                                        decoration: appInput(
                                          context,
                                          'Partner ${i + 1} ka naam',
                                          prefix: const Icon(
                                            Icons.person_outline,
                                            size: 18,
                                            color: kGold,
                                          ),
                                          filled: true,
                                        ),
                                      ),
                                    ),
                                    if (i >= 2) ...[
                                      const SizedBox(width: 6),
                                      IconButton(
                                        tooltip: 'Remove partner',
                                        style: IconButton.styleFrom(
                                          backgroundColor:
                                              kCoral.withValues(alpha: 0.1),
                                        ),
                                        icon: const Icon(
                                          Icons.close_rounded,
                                          size: 18,
                                          color: kCoral,
                                        ),
                                        onPressed: () =>
                                            _removePartnerField(i),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            SizedBox(
                              width: double.infinity,
                              height: 42,
                              child: OutlinedButton.icon(
                                onPressed: _addPartnerField,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: kPrimary,
                                  side: BorderSide(color: borderOf(context)),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.add_circle_outline_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  'Partner jodein (${partnerCs.length + 1}th)',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [kPrimary, kGold],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: kPrimary.withValues(alpha: 0.28),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _start,
                child: const Text(
                  'Shuru Karein  →',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      ),
      ),
    );
  }
}
// ===========================================================================
// BULK REMINDER SCREEN (1-Tap WhatsApp - Khata + लेन-देन)
// ===========================================================================
class BulkReminderPage extends StatelessWidget {
  final Store store;
  final LendingStore lend;
  const BulkReminderPage({super.key, required this.store, required this.lend});

  Future<void> _sendCustomerReminder(BuildContext context, Party p, double bal) async {
    final msg =
        'Namaste ${p.name} ji, ${store.shopName} ki taraf se yaad dila rahe hain ki aapka ${money(bal)} baaki hai. Kripya jaldi bhej dein. Dhanyavaad 🙏';
    final phone = await promptText(
      context,
      '${p.name} ka WhatsApp number',
      label: '10-digit mobile number',
    );
    if (phone == null || phone.trim().isEmpty) return;
    var digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 10) digits = '91$digits';
    final uri = Uri.parse(
      'https://wa.me/$digits?text=${Uri.encodeComponent(msg)}',
    );
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) snack(context, 'WhatsApp nahi khul paaya');
    } catch (_) {
      if (context.mounted) snack(context, 'WhatsApp nahi khul paaya');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([store, lend]),
      builder: (context, _) {
        final customers = store.parties
            .where((p) => p.isCustomer && store.balanceOf(p.id) > 0.5)
            .toList()
          ..sort((a, b) =>
              store.balanceOf(b.id).compareTo(store.balanceOf(a.id)));

        final borrowers = lend.loans
            .where((l) => l.isLender && !l.closed && lend.calc(l).totalDue > 0.5)
            .toList()
          ..sort((a, b) =>
              (lend.dueOf(b)?.daysLate ?? 0).compareTo(lend.dueOf(a)?.daysLate ?? 0));

        final empty = customers.isEmpty && borrowers.isEmpty;

        return Scaffold(
          appBar: AppBar(title: const Text('Bulk Reminders')),
          body: empty
              ? emptyState(
                  Icons.check_circle_outline_rounded,
                  'Koi baaki nahi hai',
                  'Jab kisi customer ya borrower ka paisa baaki hoga, yahan list dikhegi',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                  children: [
                    if (borrowers.isNotEmpty) ...[
                      sectionTitle('लेन-देन (${borrowers.length})'),
                      for (final l in borrowers)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Card(
                            child: ListTile(
                              dense: true,
                              title: Text(
                                l.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Builder(
                                builder: (_) {
                                  final due = lend.dueOf(l);
                                  final lateText = (due != null && due.late)
                                      ? ' • ${due.daysLate} din late'
                                      : '';
                                  return Text(
                                    'Baaki: ${money(lend.calc(l).totalDue)}$lateText',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: (due != null && due.late)
                                          ? kCoral
                                          : kMuted,
                                      fontWeight: (due != null && due.late)
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                    ),
                                  );
                                },
                              ),
                              trailing: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: kGreen,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                ),
                                icon: const Icon(Icons.send_rounded, size: 14),
                                label: const Text(
                                  'WhatsApp',
                                  style: TextStyle(fontSize: 11.5),
                                ),
                                onPressed: () => whatsappReminder(
                                  context,
                                  lend,
                                  store.shopName,
                                  l,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                    if (customers.isNotEmpty) ...[
                      sectionTitle('Dukaan Khata (${customers.length})'),
                      for (final p in customers)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Card(
                            child: ListTile(
                              dense: true,
                              title: Text(
                                p.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                'Baaki: ${money(store.balanceOf(p.id))}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: kMuted,
                                ),
                              ),
                              trailing: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: kGreen,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                ),
                                icon: const Icon(Icons.send_rounded, size: 14),
                                label: const Text(
                                  'WhatsApp',
                                  style: TextStyle(fontSize: 11.5),
                                ),
                                onPressed: () => _sendCustomerReminder(
                                  context,
                                  p,
                                  store.balanceOf(p.id),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
        );
      },
    );
  }
}
// ===========================================================================
// OFFLINE LOCAL NOTIFICATIONS (Daily 11 PM + Weekly Backup)
// ===========================================================================
class LocalNoti {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static Future<void> init() async {
    try {
      tz.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      await _plugin.initialize(
        settings: const InitializationSettings(android: androidInit),
      );

      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.requestNotificationsPermission();

      await scheduleDailyHisab();
      await scheduleWeeklyBackup();
    } catch (_) {
      // Emulator / unsupported platform par app crash na ho
    }
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'munim_reminders',
      'Munim Reminders',
      channelDescription: 'Roz ka hisab aur weekly backup reminders',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  static tz.TZDateTime _nextTime(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var t = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!t.isAfter(now)) t = t.add(const Duration(days: 1));
    return t;
  }

  static Future<void> scheduleDailyHisab() async {
    await _plugin.zonedSchedule(
      id: 101,
      title: 'Aaj ka hisab darj karein? 📒',
      body: 'Munim khol kar aaj ki bikri aur kharcha update kar lein.',
      scheduledDate: _nextTime(23, 0),
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  static Future<void> scheduleWeeklyBackup() async {
    final nextWeek =
        tz.TZDateTime.now(tz.local).add(const Duration(days: 7));
    await _plugin.zonedSchedule(
      id: 102,
      title: 'Munim Backup Reminder 💾',
      body: 'Aapke data ki safety ke liye is hafte ka ZIP backup le lein.',
      scheduledDate: nextWeek,
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
    );
  }
}
// ===========================================================================
// OFFLINE BIOMETRIC LOCK (Fingerprint / Face / Device Lock)
// ===========================================================================
class BiometricAuth {
  static final LocalAuthentication _auth = LocalAuthentication();

  static Future<bool> canUse() async {
    try {
      final supported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      return supported || canCheck;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> unlock() async {
    try {
      final ok = await _auth.authenticate(
        localizedReason: 'Munim kholne ke liye apna fingerprint lagayein',
        persistAcrossBackgrounding: true,
      );
      return ok;
    } on LocalAuthException catch (_) {
      return false;
    } catch (_) {
      return false;
    }
  }
}
