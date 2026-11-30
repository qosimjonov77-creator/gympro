import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';
import '../services/notifier.dart';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime? _tsN(dynamic v) => v is Timestamp ? v.toDate() : null;
DateTime _ts(dynamic v) => _tsN(v) ?? DateTime.now();
int _int(dynamic v) => (v as num?)?.toInt() ?? 0;
String _str(dynamic v) => (v ?? '').toString();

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

class _SubRow {
  final String planName;
  final int price;
  final DateTime start, end;
  const _SubRow(this.planName, this.price, this.start, this.end);
}

class _PayRow {
  final int receipt, amount;
  final String method, kind;
  final DateTime at;
  final bool cancelled;
  const _PayRow(this.receipt, this.amount, this.method, this.kind, this.at, this.cancelled);
}

/// Holat xotirada, oxirgi surati Hive'da (my_status).
/// Kirgan a'zo uchun ma'lumot Firestore'dan jonli keladi (attach), qolganda mahalliy (test) rejim.
class MemberStore extends ChangeNotifier {
  // sessiya
  bool onboarded = false;
  bool loggedIn = false;
  String phone = '';
  String name = '';

  // Firestore bog'lanishi (a'zo kirgandan keyin)
  String? gymId, memberId, memberUid;

  // obuna
  String? subPlan;
  DateTime? subStart, subEnd;
  int subPrice = 0, subPaid = 0;
  int warnDays = 3;

  // zal sozlamalari (entrance/current dan keladi)
  double? gymLat, gymLng;
  int radiusM = 150;
  String receptionPhone = '';

  final visits = <Visit>[];
  final payments = <Pay>[];
  final requests = <ExtendRequest>[];
  final plans = <Plan>[
    const Plan('1 oylik', 30, 300000),
    const Plan('3 oylik', 90, 800000),
    const Plan('6 oylik', 180, 1500000),
    const Plan('12 oylik', 365, 2700000),
  ];
  final announcements = <Announcement>[
    Announcement('Xush kelibsiz!', 'GymPro a\'zolar ilovasiga xush kelibsiz. QR orqali zalga kiring.',
        DateTime.now().subtract(const Duration(days: 1))),
  ];
  ScanResult? lastScan;
  String? syncError;
  int _receipt = 1;
  int _seq = 0;

  // ---------- Firestore ----------
  final _streams = <StreamSubscription>[];
  List<_SubRow> _subRows = [];
  List<_PayRow> _payRows = [];
  String? _pendingToken;
  List<Announcement> _notifRows = [];
  Future<void>? _lastWrite;
  Object? _writeError;

  bool get _attached => _streams.isNotEmpty && gymId != null && memberId != null && memberUid != null;

  DocumentReference<Map<String, dynamic>> get _gymRef => FirebaseFirestore.instance.collection('gyms').doc(gymId);
  CollectionReference<Map<String, dynamic>> get _visitsCol => _gymRef.collection('visits');

  void attach({required String gym, required String member, required String uid}) {
    if (_attached && gymId == gym && memberId == member && memberUid == uid) return;
    _detachStreams();
    gymId = gym;
    memberId = member;
    memberUid = uid;
    final g = _gymRef;

    void watch<T>(Stream<T> s, String label, void Function(T) apply) {
      _streams.add(s.listen(apply, onError: (Object e) => _fail(label, e)));
    }

    watch(g.collection('members').doc(member).snapshots(), 'a\'zo', (s) {
      final d = s.data();
      if (d != null) {
        final n = '${d['first'] ?? ''} ${d['last'] ?? ''}'.trim();
        if (n.isNotEmpty) name = n;
      }
      notifyListeners();
    });
    watch(g.collection('subscriptions').where('memberId', isEqualTo: member).snapshots(), 'obunalar', (q) {
      _subRows = [
        for (final d in q.docs) _SubRow(_str(d['planName']), _int(d['price']), _ts(d['start']), _ts(d['end']))
      ];
      _recompute();
    });
    watch(g.collection('payments').where('memberId', isEqualTo: member).snapshots(), 'to\'lovlar', (q) {
      _payRows = [
        for (final d in q.docs)
          _PayRow(_int(d['receiptNo']), _int(d['amount']), _str(d['method']), _str(d['kind']), _ts(d['at']),
              d['cancelled'] == true)
      ];
      _recompute();
    });
    watch(g.collection('visits').where('memberId', isEqualTo: member).snapshots(), 'tashriflar', (q) {
      visits
        ..clear()
        ..addAll([
          for (final d in q.docs)
            Visit(d.id, _ts(d['inAt']), _str(d['status']) == 'ok', d['denyReason'] as String?, _str(d['method']),
                outAt: _tsN(d['outAt']), rating: (d['rating'] as num?)?.toInt())
        ]);
      visits.sort((a, b) => a.inAt.compareTo(b.inAt));
      notifyListeners();
    });
    watch(g.collection('requests').where('memberUid', isEqualTo: uid).snapshots(), 'so\'rovlar', (q) {
      requests
        ..clear()
        ..addAll([
          for (final d in q.docs)
            ExtendRequest(_str(d['planName']), _int(d['price']), _ts(d['createdAt']), status: _str(d['status']))
        ]);
      requests.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      notifyListeners();
    });
    watch(g.collection('plans').snapshots(), 'tariflar', (q) {
      if (q.docs.isEmpty) return;
      final list = [...q.docs]..sort((a, b) => _int(a['order']).compareTo(_int(b['order'])));
      plans
        ..clear()
        ..addAll([for (final d in list) Plan(_str(d['name']), _int(d['days']), _int(d['price']))]);
      notifyListeners();
    });
    watch(g.collection('notifications').where('memberUid', isEqualTo: uid).snapshots(), 'xabarlar', (q) {
      announcements.removeWhere(_notifRows.contains);
      _notifRows = [for (final d in q.docs) Announcement(_str(d['title']), _str(d['body']), _ts(d['at']))];
      announcements.addAll(_notifRows);
      announcements.sort((x, y) => y.at.compareTo(x.at));
      notifyListeners();
    });
    watch(g.collection('announcements').snapshots(), 'e\'lonlar', (q) {
      if (q.docs.isEmpty) return;
      announcements
        ..clear()
        ..addAll([for (final d in q.docs) Announcement(_str(d['title']), _str(d['body']), _ts(d['at']))]);
      announcements.addAll(_notifRows);
      announcements.sort((a, b) => b.at.compareTo(a.at));
      notifyListeners();
    });
  }

  void _detachStreams() {
    for (final s in _streams) {
      s.cancel();
    }
    _streams.clear();
  }

  void _fail(String what, Object e) {
    syncError = '$what: $e';
    debugPrint('Store sync xatosi -> $syncError');
    notifyListeners();
  }

  /// Firestore'dan kelgan obuna va to'lovlardan mahalliy maydonlarni hisoblaydi
  void _recompute() {
    if (_subRows.isEmpty) {
      subPlan = null;
      subStart = null;
      subEnd = null;
      subPrice = 0;
    } else {
      final today = dateOnly(DateTime.now());
      final live = _subRows.where((s) => !s.end.isBefore(today)).toList();
      final base = live.isEmpty ? [_subRows.reduce((a, b) => a.end.isAfter(b.end) ? a : b)] : live;
      _SubRow? cur;
      for (final s in base) {
        if (!s.start.isAfter(today) && !s.end.isBefore(today)) cur = s;
      }
      cur ??= base.reduce((a, b) => a.end.isAfter(b.end) ? a : b);
      subPlan = cur.planName;
      subStart = base.map((s) => s.start).reduce((a, b) => a.isBefore(b) ? a : b);
      subEnd = base.map((s) => s.end).reduce((a, b) => a.isAfter(b) ? a : b);
      subPrice = _subRows.fold<int>(0, (a, s) => a + s.price);
    }
    subPaid = _payRows.where((p) => !p.cancelled && p.kind != 'oneTime').fold<int>(0, (a, p) => a + p.amount);
    payments
      ..clear()
      ..addAll([
        for (final p in _payRows)
          if (!p.cancelled) Pay(p.receipt, p.amount, p.method, p.kind == 'debt' ? 'Qarz to\'lovi' : 'Obuna', p.at)
      ]);
    payments.sort((a, b) => a.at.compareTo(b.at));
    _subChanged();
  }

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
    // Firebase sessiyasi tugagan bo'lsa, qayta kirish kerak
    try {
      final u = FirebaseAuth.instance.currentUser;
      if (loggedIn && memberId != null) {
        if (u == null || u.uid != memberUid) {
          loggedIn = false;
        } else {
          attach(gym: gymId!, member: memberId!, uid: memberUid!);
        }
      }
    } catch (e) {
      debugPrint('store.load firebase: $e');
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
        'gymId': gymId,
        'memberId': memberId,
        'memberUid': memberUid,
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
    gymId = j['gymId'] as String?;
    memberId = j['memberId'] as String?;
    memberUid = j['memberUid'] as String?;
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
    _detachStreams();
    try {
      FirebaseAuth.instance.signOut();
    } catch (_) {}
    loggedIn = false;
    phone = '';
    name = '';
    gymId = null;
    memberId = null;
    memberUid = null;
    subPlan = null;
    subStart = null;
    subEnd = null;
    subPrice = 0;
    subPaid = 0;
    _subRows = [];
    _payRows = [];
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

  String _newVisitId() => _attached ? _visitsCol.doc().id : 'v${_seq++}';

  /// Tashrifni Firestore'ga yozadi. Natija _lastWrite / _writeError da.
  void _persistVisit(Visit v) {
    if (!_attached) return;
    _writeError = null;
    _lastWrite = _visitsCol.doc(v.id).set({
      'memberId': memberId,
      'memberUid': memberUid,
      'guest': '',
      'method': 'phone_qr',
      'inAt': Timestamp.fromDate(v.inAt),
      'outAt': null,
      'status': v.ok ? 'ok' : 'denied',
      'denyReason': v.reason,
      'tokenId': v.ok ? _pendingToken : null,
    }).catchError((Object e) {
      _writeError = e;
    });
  }

  ScanResult _deny(String reason, {bool canExtend = false}) {
    final v = Visit(_newVisitId(), DateTime.now(), false, reason, 'phone_qr');
    visits.add(v);
    _persistVisit(v);
    lastScan = ScanResult(false, reason, canExtend: canExtend);
    notifyListeners();
    return lastScan!;
  }

  /// QR: gympro://in?g={gym}&t={token}[&x={tugash ms}]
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
    final v = Visit(_newVisitId(), DateTime.now(), true, null, 'phone_qr');
    visits.add(v);
    _persistVisit(v);
    lastScan = const ScanResult(true, '');
    notifyListeners();
    return lastScan!;
  }

  /// Haqiqiy kirish: tokenni zalning entrance/current hujjati bilan solishtiradi,
  /// keyin tashrifni yozadi (Firestore qoidalari buni serverda yana tekshiradi).
  Future<ScanResult> scanRemote(String raw, {Future<double?> Function()? distance}) async {
    if (!_attached) {
      return scan(raw, distanceM: distance == null ? null : await distance());
    }
    final uri = Uri.tryParse(raw.trim());
    final t = uri?.queryParameters['t'] ?? '';
    if (uri == null || uri.scheme != 'gympro' || uri.host != 'in' || t.isEmpty) {
      return scan(raw); // format xatosi shu yerning o'zida rad etiladi
    }
    final qrGym = uri.queryParameters['g'];
    if (qrGym != null && qrGym.isNotEmpty && qrGym != gymId) {
      return _deny('Bu boshqa zalning QR kodi');
    }
    try {
      final e = (await _gymRef.collection('entrance').doc('current').get()).data();
      if (e == null) return _deny('Kirish ekrani hozir yoqilmagan');
      final now = DateTime.now();
      final exp = _tsN(e['expiresAt']);
      final prevExp = _tsN(e['prevExpiresAt']);
      final okCur = e['token'] == t && exp != null && now.isBefore(exp);
      final okPrev = e['prevToken'] == t && prevExp != null && now.isBefore(prevExp);
      if (!okCur && !okPrev) return _deny('QR eskirgan. Ekrandagi yangi QR\'ni skaner qiling');
      if (e['lat'] is num && e['lng'] is num) {
        gymLat = (e['lat'] as num).toDouble();
        gymLng = (e['lng'] as num).toDouble();
      }
      if (e['radiusM'] is num) radiusM = (e['radiusM'] as num).toInt();
    } on FirebaseException catch (e) {
      return _deny('Zal bilan bog\'lanib bo\'lmadi (${e.code})');
    }
    final dist = distance == null ? null : await distance();
    _pendingToken = t;
    final r = scan(raw, distanceM: dist);
    if (!r.ok) return r;
    final vid = openVisit?.id;
    await _lastWrite;
    if (_writeError != null) {
      debugPrint('Tashrif yozilmadi: $_writeError');
      visits.removeWhere((v) => v.id == vid);
      lastScan = const ScanResult(false, 'Kirish tasdiqlanmadi: QR eskirgan yoki obunangiz faol emas');
      notifyListeners();
      return lastScan!;
    }
    return r;
  }

  void checkOut(int? rating) {
    final v = openVisit;
    if (v == null) return;
    v.outAt = DateTime.now();
    v.rating = rating;
    notifyListeners();
    if (_attached) {
      _visitsCol.doc(v.id).update({
        'outAt': Timestamp.fromDate(v.outAt!),
        'rating': rating,
      }).catchError((Object e) => _fail('chiqish', e));
    }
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
    final now = DateTime.now();
    requests.add(ExtendRequest(p.name, p.price, now));
    notifyListeners();
    if (_attached) {
      _gymRef.collection('requests').doc().set({
        'memberId': memberId,
        'memberUid': memberUid,
        'planName': p.name,
        'price': p.price,
        'status': 'new',
        'createdAt': Timestamp.fromDate(now),
      }).catchError((Object e) => _fail('so\'rov', e));
    }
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

  // ---------- obuna berish (faqat mahalliy test rejimi; haqiqiyda admin sotadi) ----------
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
