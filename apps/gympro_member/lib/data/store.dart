import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';
import '../services/notifier.dart';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

class Plan {
  final String name;
  final int days, price;
  const Plan(this.name, this.days, this.price);
}

class Visit {
  final String id;
  final DateTime inAt;
  DateTime? outAt;
  final bool ok;
  final String? reason;
  final String method; // phone_qr
  int? rating;
  Visit(this.id, this.inAt, this.ok, this.reason, this.method, {this.outAt, this.rating});
}

class Pay {
  final int receipt;
  final int amount;
  final String method, note;
  final DateTime at;
  Pay(this.receipt, this.amount, this.method, this.note, this.at);
}

class ExtendRequest {
  final String planName;
  final int price;
  final DateTime createdAt;
  String status; // new | done | rejected
  ExtendRequest(this.planName, this.price, this.createdAt, {this.status = 'new'});
}

class Announcement {
  final String title, body;
  final DateTime at;
  const Announcement(this.title, this.body, this.at);
}

class ScanResult {
  final bool ok;
  final String reason;
  final bool canExtend;
  const ScanResult(this.ok, this.reason, {this.canExtend = false});
}

enum SubStatus { none, active, expiring, expired, future }

/// Holat xotirada, oxirgi surati Hive'da (my_status). Haqiqiy manba keyinchalik Firestore bo'ladi.
class MemberStore extends ChangeNotifier {
  // sessiya
  bool onboarded = false;
  bool loggedIn = false;
  String phone = '';
  String name = '';

  // obuna
  String? subPlan;
  DateTime? subStart, subEnd;
  int subPrice = 0, subPaid = 0;
  int warnDays = 3;

  // zal sozlamalari (haqiqiyda gyms/{g} va entrance/current dan keladi)
  double? gymLat, gymLng;
  int radiusM = 150;
  String receptionPhone = '';

  final visits = <Visit>[];
  final payments = <Pay>[];
  final requests = <ExtendRequest>[];
  final plans = const [
    Plan('1 oylik', 30, 300000),
    Plan('3 oylik', 90, 800000),
    Plan('6 oylik', 180, 1500000),
    Plan('12 oylik', 365, 2700000),
  ];
  final announcements = <Announcement>[
    Announcement('Xush kelibsiz!', 'GymPro a\'zolar ilovasiga xush kelibsiz. QR orqali zalga kiring.',
        DateTime.now().subtract(const Duration(days: 1))),
  ];
  ScanResult? lastScan;
  int _receipt = 1;
  int _seq = 0;

  // ---------- Hive ----------
  Box<String>? _box;

  Future<void> load() async {
    try {
      _box = await Hive.openBox<String>('my_status');
      final raw = _box!.get('state');
      if (raw != null) _fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('store.load: $e');
    }
    _reschedule();
    super.notifyListeners();
  }

  @override
  void notifyListeners() {
    super.notifyListeners();
    _box?.put('state', jsonEncode(_toJson()));
  }

  void _reschedule() =>
      Notifier.reschedule(subEnd: loggedIn ? subEnd : null, warnDays: warnDays);

  void _subChanged() {
    _reschedule();
    notifyListeners();
  }

  Map<String, dynamic> _toJson() => {
        'onboarded': onboarded,
        'loggedIn': loggedIn,
        'phone': phone,
        'name': name,
        'subPlan': subPlan,
        'subStart': subStart?.toIso8601String(),
        'subEnd': subEnd?.toIso8601String(),
        'subPrice': subPrice,
        'subPaid': subPaid,
        'warnDays': warnDays,
        'gymLat': gymLat,
        'gymLng': gymLng,
        'receptionPhone': receptionPhone,
        'receipt': _receipt,
        'seq': _seq,
        'visits': [
          for (final v in visits)
            {
              'id': v.id,
              'inAt': v.inAt.toIso8601String(),
              'outAt': v.outAt?.toIso8601String(),
              'ok': v.ok,
              'reason': v.reason,
              'method': v.method,
              'rating': v.rating,
            }
        ],
        'payments': [
          for (final p in payments)
            {
              'receipt': p.receipt,
              'amount': p.amount,
              'method': p.method,
              'note': p.note,
              'at': p.at.toIso8601String(),
            }
        ],
        'requests': [
          for (final r in requests)
            {
              'planName': r.planName,
              'price': r.price,
              'createdAt': r.createdAt.toIso8601String(),
              'status': r.status,
            }
        ],
      };

  DateTime? _dt(dynamic s) => s == null ? null : DateTime.parse(s as String);

  void _fromJson(Map<String, dynamic> j) {
    onboarded = j['onboarded'] as bool? ?? false;
    loggedIn = j['loggedIn'] as bool? ?? false;
    phone = j['phone'] as String? ?? '';
    name = j['name'] as String? ?? '';
    subPlan = j['subPlan'] as String?;
    subStart = _dt(j['subStart']);
    subEnd = _dt(j['subEnd']);
    subPrice = j['subPrice'] as int? ?? 0;
    subPaid = j['subPaid'] as int? ?? 0;
    warnDays = j['warnDays'] as int? ?? 3;
    gymLat = (j['gymLat'] as num?)?.toDouble();
    gymLng = (j['gymLng'] as num?)?.toDouble();
    receptionPhone = j['receptionPhone'] as String? ?? '';
    _receipt = j['receipt'] as int? ?? 1;
    _seq = j['seq'] as int? ?? 0;
    visits
      ..clear()
      ..addAll([
        for (final v in (j['visits'] as List? ?? []))
          Visit(v['id'] as String, DateTime.parse(v['inAt'] as String), v['ok'] as bool, v['reason'] as String?,
              v['method'] as String,
              outAt: _dt(v['outAt']), rating: v['rating'] as int?)
      ]);
    payments
      ..clear()
      ..addAll([
        for (final p in (j['payments'] as List? ?? []))
          Pay(p['receipt'] as int, p['amount'] as int, p['method'] as String, p['note'] as String,
              DateTime.parse(p['at'] as String))
      ]);
    requests
      ..clear()
      ..addAll([
        for (final r in (j['requests'] as List? ?? []))
          ExtendRequest(r['planName'] as String, r['price'] as int, DateTime.parse(r['createdAt'] as String),
              status: r['status'] as String)
      ]);
  }

  // ---------- sessiya ----------
  void finishOnboarding() {
    onboarded = true;
    notifyListeners();
  }

  void login(String phone, String name) {
    this.phone = phone;
    this.name = name.trim().isEmpty ? 'A\'zo' : name.trim();
    loggedIn = true;
    _subChanged();
  }

  void logout() {
    loggedIn = false;
    phone = '';
    name = '';
    subPlan = null;
    subStart = null;
    subEnd = null;
    subPrice = 0;
    subPaid = 0;
    visits.clear();
    payments.clear();
    requests.clear();
    lastScan = null;
    _subChanged();
  }

  // ---------- obuna holati ----------
  SubStatus get status {
    if (subEnd == null || subStart == null) return SubStatus.none;
    final today = dateOnly(DateTime.now());
    if (subStart!.isAfter(today)) return SubStatus.future;
    if (subEnd!.isBefore(today)) return SubStatus.expired;
    return daysLeft <= warnDays ? SubStatus.expiring : SubStatus.active;
  }

  String get statusLabel => switch (status) {
        SubStatus.none => 'Obuna yo\'q',
        SubStatus.active => 'Faol',
        SubStatus.expiring => 'Tugayapti',
        SubStatus.expired => 'Tugagan',
        SubStatus.future => 'Kelajakda',
      };

  /// Tugash kuni ham kiradi
  int get daysLeft {
    if (subEnd == null) return 0;
    final d = subEnd!.difference(dateOnly(DateTime.now())).inDays + 1;
    return d < 0 ? 0 : d;
  }

  int get totalDays => (subStart == null || subEnd == null) ? 1 : subEnd!.difference(subStart!).inDays + 1;
  int get debt => (subPrice - subPaid) < 0 ? 0 : subPrice - subPaid;
  bool get canEnter => status == SubStatus.active || status == SubStatus.expiring;

  // ---------- skaner ----------
  Visit? get openVisit {
    for (final v in visits) {
      if (v.ok && v.outAt == null) return v;
    }
    return null;
  }

  ScanResult _deny(String reason, {bool canExtend = false}) {
    visits.add(Visit('v${_seq++}', DateTime.now(), false, reason, 'phone_qr'));
    lastScan = ScanResult(false, reason, canExtend: canExtend);
    notifyListeners();
    return lastScan!;
  }

  /// QR: gympro://in?g={gym}&t={token}[&x={tugash ms}]
  /// x bo'lsa va 10 soniyalik qo'shimcha muddat o'tgan bo'lsa, QR eskirgan hisoblanadi.
  /// [distanceM]: null = tekshirilmaydi, < 0 = joylashuv aniqlanmadi.
  ScanResult scan(String raw, {double? distanceM}) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != 'gympro' || uri.host != 'in' || (uri.queryParameters['t'] ?? '').isEmpty) {
      return _deny('QR noto\'g\'ri. Zal eshigidagi QR\'ni skaner qiling');
    }
    final x = int.tryParse(uri.queryParameters['x'] ?? '');
    if (x != null && DateTime.now().millisecondsSinceEpoch > x + 10000) {
      return _deny('QR eskirgan. Ekrandagi yangi QR\'ni skaner qiling');
    }
    if (openVisit != null) return _deny('Siz allaqachon kirgansiz');
    if (distanceM != null) {
      if (distanceM < 0) return _deny('Joylashuvni aniqlab bo\'lmadi. Joylashuvga ruxsat bering');
      if (distanceM > radiusM) return _deny('Siz zaldan uzoqdasiz (${distanceM.round()} m)');
    }
    if (!canEnter) {
      return _deny(status == SubStatus.none ? 'Obunangiz yo\'q' : 'Obuna muddati tugagan', canExtend: true);
    }
    visits.add(Visit('v${_seq++}', DateTime.now(), true, null, 'phone_qr'));
    lastScan = const ScanResult(true, '');
    notifyListeners();
    return lastScan!;
  }

  void checkOut(int? rating) {
    final v = openVisit;
    if (v == null) return;
    v.outAt = DateTime.now();
    v.rating = rating;
    notifyListeners();
  }

  // ---------- tashriflar statistikasi ----------
  List<Visit> visitsInMonth(int y, int m) =>
      visits.where((v) => v.ok && v.inAt.year == y && v.inAt.month == m).toList();

  int avgMinutes(int y, int m) {
    final done = visitsInMonth(y, m).where((v) => v.outAt != null).toList();
    if (done.isEmpty) return 0;
    final total = done.fold<int>(0, (a, v) => a + v.outAt!.difference(v.inAt).inMinutes);
    return (total / done.length).round();
  }

  // ---------- uzaytirish so'rovi ----------
  void requestExtend(Plan p) {
    requests.add(ExtendRequest(p.name, p.price, DateTime.now()));
    notifyListeners();
  }

  // ---------- eslatmalar ----------
  List<(String, String, bool)> get reminders {
    final r = <(String, String, bool)>[];
    if (status == SubStatus.expiring) {
      r.add(('Obuna tez orada tugaydi', '$daysLeft kun qoldi (${subEnd == null ? '' : _d(subEnd!)})', true));
    } else if (status == SubStatus.expired) {
      r.add(('Obuna tugagan', 'Uzaytirish uchun so\'rov yuboring', true));
    }
    if (debt > 0) r.add(('Qarzingiz bor', '$debt so\'m', true));
    return r;
  }

  String _d(DateTime d) => '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  void setWarnDays(int d) {
    warnDays = d;
    _subChanged();
  }

  void setReceptionPhone(String p) {
    receptionPhone = p.trim();
    notifyListeners();
  }

  void setGym(double lat, double lng) {
    gymLat = lat;
    gymLng = lng;
    notifyListeners();
  }

  void clearGym() {
    gymLat = null;
    gymLng = null;
    notifyListeners();
  }

  // ---------- obuna berish (hozircha demo; haqiqiyda admin sotadi) ----------
  /// Tugash = boshlanish + (kunlar - 1)
  void setSubscription(Plan p, DateTime start, int paid) {
    final s = dateOnly(start);
    subPlan = p.name;
    subStart = s;
    subEnd = s.add(Duration(days: p.days - 1));
    subPrice = p.price;
    subPaid = paid;
    if (paid > 0) payments.add(Pay(_receipt++, paid, 'Naqd', p.name, DateTime.now()));
    _subChanged();
  }

  void demoSell(Plan p) => setSubscription(p, DateTime.now(), p.price);

  void demoExpire() {
    if (subEnd == null) return;
    final y = dateOnly(DateTime.now()).subtract(const Duration(days: 1));
    subEnd = y;
    if (subStart != null && subStart!.isAfter(y)) subStart = y;
    _subChanged();
  }

  void demoExpireSoon() {
    if (subEnd == null) return;
    subEnd = dateOnly(DateTime.now()).add(const Duration(days: 2));
    _subChanged();
  }

  void demoDebt() {
    if (subPlan == null) return;
    subPaid = (subPrice / 2).round();
    notifyListeners();
  }
}

final store = MemberStore();
