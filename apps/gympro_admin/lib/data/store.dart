import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime _ts(dynamic v) => v is Timestamp ? v.toDate() : DateTime.now();
DateTime? _tsN(dynamic v) => v is Timestamp ? v.toDate() : null;
int _int(dynamic v) => (v as num?)?.toInt() ?? 0;
String _str(dynamic v) => (v ?? '').toString();

/// Telefon raqamini yagona ko'rinishga keltiradi: faqat raqamlar, 998 bilan
String phoneKey(String p) {
  var d = p.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.length == 9) d = '998$d';
  return d;
}

class Member {
  final String id, first, last, phone;
  final DateTime createdAt;
  bool archived;
  String? uid; // a'zo ilovasidagi Firebase hisobi
  Member(this.id, this.first, this.last, this.phone, this.createdAt, {this.archived = false, this.uid});
  String get name => '$first $last'.trim();
}

class Plan {
  String name;
  int days, price;
  Plan(this.name, this.days, this.price);
}

class Sub {
  final String id, memberId, planName;
  final int days, price;
  final DateTime start, end;
  Sub(this.id, this.memberId, this.planName, this.days, this.price, this.start, this.end);
}

class Payment {
  final String id;
  final int receiptNo;
  final String? memberId;
  final String guest;
  final String kind; // subscription | oneTime | debt
  final int amount;
  final String method;
  final DateTime at;
  bool cancelled;
  String cancelReason;
  Payment(this.id, this.receiptNo, this.memberId, this.guest, this.kind, this.amount, this.method, this.at,
      {this.cancelled = false, this.cancelReason = ''});
}

class Visit {
  final String id;
  final String? memberId;
  final String guest;
  final String method; // manual | phone_qr
  final DateTime inAt;
  DateTime? outAt;
  final String status; // ok | denied
  final String? denyReason;
  Visit(this.id, this.memberId, this.guest, this.method, this.inAt, this.status, {this.outAt, this.denyReason});
}

class Expense {
  final String id, category, note;
  final int amount;
  final DateTime at;
  Expense(this.id, this.category, this.note, this.amount, this.at);
}

class Staff {
  String name, email, role;
  Staff(this.name, this.email, this.role);
}

class Req {
  final String id, memberId, memberUid, planName;
  final int price;
  final DateTime createdAt;
  String status; // new | done | rejected
  Req(this.id, this.memberId, this.memberUid, this.planName, this.price, this.createdAt, this.status);
}

enum SubStatus { none, active, expiring, expired, future }

enum CheckInResult { ok, already, denied }

typedef _Docs = List<QueryDocumentSnapshot<Map<String, dynamic>>>;

/// Ma'lumotlar ombori: Firestore'dan jonli o'qiydi (gyms/{zal}/...), o'zgarishlarni shu yerga yozadi.
class Store extends ChangeNotifier {
  final members = <Member>[];
  final subs = <Sub>[];
  final payments = <Payment>[];
  final visits = <Visit>[];
  final expenses = <Expense>[];
  final closedDays = <String>{};
  final staff = <Staff>[];
  final requests = <Req>[];
  Map<String, int> _lastPrices = {};
  final plans = <Plan>[
    Plan('1 oylik', 30, 300000),
    Plan('3 oylik', 90, 800000),
    Plan('6 oylik', 180, 1500000),
    Plan('12 oylik', 365, 2700000),
  ];
  int oneTimePrice = 30000;
  int warnDays = 3;

  /// Oxirgi sinxronlash xatosi (masalan permission-denied). Debug Console'da ham chiqadi.
  String? syncError;

  String? _gym;
  bool _canEditPlans = false;
  final _subs = <StreamSubscription>[];
  List<String> _planIds = [];
  int _seq = 0;
  int _receipt = 1;

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> _c(String name) =>
      _db.collection('gyms').doc(_gym).collection(name);

  // ---------- ulanish ----------
  void attach(String gymId, {bool canEditPlans = false}) {
    _canEditPlans = canEditPlans;
    if (_gym == gymId) return;
    detach();
    _gym = gymId;

    _listen('members', _c('members').snapshots(), (docs) {
      members
        ..clear()
        ..addAll([
          for (final d in docs)
            Member(d.id, _str(d['first']), _str(d['last']), _str(d['phone']), _ts(d['createdAt']),
                archived: d['archived'] == true, uid: d['uid'] as String?)
        ]);
    });
    _listen('subscriptions', _c('subscriptions').snapshots(), (docs) {
      subs
        ..clear()
        ..addAll([
          for (final d in docs)
            Sub(d.id, _str(d['memberId']), _str(d['planName']), _int(d['days']), _int(d['price']),
                _ts(d['start']), _ts(d['end']))
        ]);
    });
    _listen('payments', _c('payments').snapshots(), (docs) {
      payments
        ..clear()
        ..addAll([
          for (final d in docs)
            Payment(d.id, _int(d['receiptNo']), d['memberId'] as String?, _str(d['guest']), _str(d['kind']),
                _int(d['amount']), _str(d['method']), _ts(d['at']),
                cancelled: d['cancelled'] == true, cancelReason: _str(d['cancelReason']))
        ]);
      payments.sort((a, b) => a.at.compareTo(b.at));
      final mx = payments.fold<int>(0, (a, p) => p.receiptNo > a ? p.receiptNo : a);
      if (mx + 1 > _receipt) _receipt = mx + 1;
    });
    _listen('visits', _c('visits').snapshots(), (docs) {
      visits
        ..clear()
        ..addAll([
          for (final d in docs)
            Visit(d.id, d['memberId'] as String?, _str(d['guest']), _str(d['method']), _ts(d['inAt']),
                _str(d['status']),
                outAt: _tsN(d['outAt']), denyReason: d['denyReason'] as String?)
        ]);
      visits.sort((a, b) => a.inAt.compareTo(b.inAt));
    });
    _listen('expenses', _c('expenses').snapshots(), (docs) {
      expenses
        ..clear()
        ..addAll([
          for (final d in docs)
            Expense(d.id, _str(d['category']), _str(d['note']), _int(d['amount']), _ts(d['at']))
        ]);
    });
    _listen('dailyStats', _c('dailyStats').snapshots(), (docs) {
      closedDays
        ..clear()
        ..addAll([
          for (final d in docs)
            if (d['closed'] == true) d.id
        ]);
    });
    _listen('plans', _c('plans').snapshots(), (docs) {
      _planIds = [for (final d in docs) d.id];
      if (docs.isEmpty) {
        _lastPrices = _priceMap();
        return; // bo'sh bo'lsa, standart tariflar qoladi
      }
      final list = [...docs]..sort((a, b) => _int(a['order']).compareTo(_int(b['order'])));
      plans
        ..clear()
        ..addAll([for (final d in list) Plan(_str(d['name']), _int(d['days']), _int(d['price']))]);
      _lastPrices = _priceMap();
    });
    _listen('requests', _c('requests').snapshots(), (docs) {
      requests
        ..clear()
        ..addAll([
          for (final d in docs)
            Req(d.id, _str(d['memberId']), _str(d['memberUid']), _str(d['planName']), _int(d['price']),
                _ts(d['createdAt']), _str(d['status']))
        ]);
      requests.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    });
    _listen('staff', _c('staff').snapshots(), (docs) {
      staff
        ..clear()
        ..addAll([
          for (final d in docs) Staff(_str(d['name']), _str(d['email']), _roleLabel(_str(d['role'])))
        ]);
    });
    _subs.add(_c('counters').doc('settings').snapshots().listen((s) {
      final d = s.data();
      if (d != null) {
        oneTimePrice = _int(d['oneTimePrice']) > 0 ? _int(d['oneTimePrice']) : oneTimePrice;
        warnDays = d['warnDays'] is num ? _int(d['warnDays']) : warnDays;
        _lastPrices = _priceMap();
      }
      notifyListeners();
    }, onError: (e) => _fail('sozlamalar', e)));
  }

  void detach() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _gym = null;
    members.clear();
    subs.clear();
    payments.clear();
    visits.clear();
    expenses.clear();
    closedDays.clear();
    staff.clear();
    requests.clear();
    notifyListeners();
  }

  String _roleLabel(String r) => switch (r) {
        'owner' => 'Egasi',
        'admin' => 'Administrator',
        'reception' => 'Qabulxona',
        'trainer' => 'Trener',
        _ => r,
      };

  void _listen(String label, Stream<QuerySnapshot<Map<String, dynamic>>> stream, void Function(_Docs) apply) {
    _subs.add(stream.listen((snap) {
      apply(snap.docs);
      notifyListeners();
    }, onError: (e) => _fail(label, e)));
  }

  void _fail(String what, Object e) {
    syncError = '$what: $e';
    debugPrint('Store sync xatosi -> $syncError');
    notifyListeners();
  }

  Future<void> _run(Future<void> f, String what) async {
    try {
      await f;
    } catch (e) {
      _fail('$what saqlanmadi', e);
    }
  }

  /// Sozlamalar ekrani tariflar/narxlarni o'zgartirgach shuni chaqiradi
  void changed() {
    _announcePriceChanges();
    notifyListeners();
    if (_gym == null) return;
    _run(
        _c('counters')
            .doc('settings')
            .set({'oneTimePrice': oneTimePrice, 'warnDays': warnDays}, SetOptions(merge: true)),
        'sozlamalar');
    if (_canEditPlans) _run(_savePlans(), 'tariflar');
  }

  Future<void> _savePlans() async {
    final batch = _db.batch();
    final keep = <String>{};
    for (var i = 0; i < plans.length; i++) {
      final id = 'p$i';
      keep.add(id);
      batch.set(_c('plans').doc(id),
          {'name': plans[i].name, 'days': plans[i].days, 'price': plans[i].price, 'order': i});
    }
    for (final id in _planIds) {
      if (!keep.contains(id)) batch.delete(_c('plans').doc(id));
    }
    await batch.commit();
  }

  // ---------- a'zolar ----------
  Member? memberById(String id) {
    for (final m in members) {
      if (m.id == id) return m;
    }
    return null;
  }

  String memberName(String? id) => id == null ? '' : (memberById(id)?.name ?? '—');

  List<Member> get activeMembers => members.where((m) => !m.archived).toList();

  String addMember(String first, String last, String phone) {
    final ref = _c('members').doc();
    final m = Member(ref.id, first.trim(), last.trim(), phone.trim(), DateTime.now());
    members.add(m);
    notifyListeners();
    _run(
        ref.set({
          'first': m.first,
          'last': m.last,
          'phone': m.phone,
          'createdAt': Timestamp.fromDate(m.createdAt),
          'archived': false,
          'uid': null,
        }),
        'a\'zo');
    // mijoz ilovasi shu raqam orqali a'zoni topadi
    final key = phoneKey(m.phone);
    if (key.isNotEmpty) {
      _run(_db.collection('memberPhones').doc(key).set({'gymId': _gym, 'memberId': m.id}), 'a\'zo raqami');
    }
    return m.id;
  }

  void archive(String id) {
    memberById(id)?.archived = true;
    notifyListeners();
    _run(_c('members').doc(id).update({'archived': true}), 'arxivlash');
  }

  // ---------- obuna holati ----------
  List<Sub> subsOf(String id) => subs.where((s) => s.memberId == id).toList();

  DateTime? subEndOf(String id) {
    final own = subsOf(id);
    if (own.isEmpty) return null;
    return own.map((s) => s.end).reduce((a, b) => a.isAfter(b) ? a : b);
  }

  SubStatus statusOf(String id) {
    final today = dateOnly(DateTime.now());
    final own = subsOf(id);
    if (own.isEmpty) return SubStatus.none;
    final end = subEndOf(id)!;
    final covering = own.any((s) => !s.start.isAfter(today) && !s.end.isBefore(today));
    if (covering) {
      return end.difference(today).inDays <= warnDays ? SubStatus.expiring : SubStatus.active;
    }
    if (own.any((s) => s.start.isAfter(today))) return SubStatus.future;
    return SubStatus.expired;
  }

  String statusLabel(String id) => switch (statusOf(id)) {
        SubStatus.none => 'Obunasiz',
        SubStatus.active => 'Faol',
        SubStatus.expiring => 'Tugayapti',
        SubStatus.expired => 'Tugagan',
        SubStatus.future => 'Kelajakda',
      };

  /// Qarz = narxlar yig'indisi - (bekor qilinmagan) to'lovlar, manfiy emas
  int debtOf(String id) {
    final price = subsOf(id).fold<int>(0, (a, s) => a + s.price);
    final paid = payments
        .where((p) => p.memberId == id && !p.cancelled && p.kind != 'oneTime')
        .fold<int>(0, (a, p) => a + p.amount);
    final d = price - paid;
    return d < 0 ? 0 : d;
  }

  /// a'zo hujjatiga obuna keshi yoziladi (subStart, subEnd): mijoz QR kirishida
  /// Firestore qoidalari shu maydonlarga qarab obuna faolligini tekshiradi
  void _cacheMember(String memberId, WriteBatch batch) {
    final own = subsOf(memberId);
    if (own.isEmpty) return;
    final today = dateOnly(DateTime.now());
    final live = own.where((s) => !s.end.isBefore(today)).toList();
    final base = live.isEmpty ? [own.reduce((a, b) => a.end.isAfter(b.end) ? a : b)] : live;
    final start = base.map((s) => s.start).reduce((a, b) => a.isBefore(b) ? a : b);
    final end = base.map((s) => s.end).reduce((a, b) => a.isAfter(b) ? a : b);
    batch.update(_c('members').doc(memberId), {
      'subStart': Timestamp.fromDate(start),
      'subEnd': Timestamp.fromDate(end),
    });
  }

  // ---------- sotuv va to'lov ----------
  int sell({
    required String memberId,
    required Plan plan,
    required DateTime start,
    required int paid,
    required String method,
  }) {
    final s = dateOnly(start);
    final end = s.add(Duration(days: plan.days - 1));
    final mUid = memberById(memberId)?.uid;
    final subRef = _c('subscriptions').doc();
    subs.add(Sub(subRef.id, memberId, plan.name, plan.days, plan.price, s, end));
    final receipt = _receipt++;
    final batch = _db.batch();
    batch.set(subRef, {
      'memberId': memberId,
      'memberUid': mUid,
      'planName': plan.name,
      'days': plan.days,
      'price': plan.price,
      'start': Timestamp.fromDate(s),
      'end': Timestamp.fromDate(end),
      'createdAt': Timestamp.now(),
    });
    _cacheMember(memberId, batch);
    if (paid > 0) {
      final payRef = _c('payments').doc();
      final now = DateTime.now();
      payments.add(Payment(payRef.id, receipt, memberId, '', 'subscription', paid, method, now));
      batch.set(payRef, _payData(receipt, memberId, mUid, '', 'subscription', paid, method, now));
    }
    notifyListeners();
    _run(batch.commit(), 'sotuv');
    return receipt;
  }

  Map<String, dynamic> _payData(
          int receipt, String? memberId, String? memberUid, String guest, String kind, int amount,
          String method, DateTime at) =>
      {
        'receiptNo': receipt,
        'memberId': memberId,
        'memberUid': memberUid,
        'guest': guest,
        'kind': kind,
        'amount': amount,
        'method': method,
        'at': Timestamp.fromDate(at),
        'cancelled': false,
        'cancelReason': '',
      };

  void payDebt(String memberId, int amount, String method) {
    final debt = debtOf(memberId);
    final a = amount > debt ? debt : amount;
    if (a <= 0) return;
    final ref = _c('payments').doc();
    final receipt = _receipt++;
    final now = DateTime.now();
    payments.add(Payment(ref.id, receipt, memberId, '', 'debt', a, method, now));
    notifyListeners();
    _run(ref.set(_payData(receipt, memberId, memberById(memberId)?.uid, '', 'debt', a, method, now)),
        'qarz to\'lovi');
  }

  void cancelPayment(String id, String reason) {
    for (final p in payments) {
      if (p.id == id) {
        p.cancelled = true;
        p.cancelReason = reason;
      }
    }
    notifyListeners();
    _run(
        _c('payments').doc(id).update({
          'cancelled': true,
          'cancelReason': reason,
          'cancelledBy': FirebaseAuth.instance.currentUser?.uid,
          'cancelledAt': Timestamp.now(),
        }),
        'to\'lovni bekor qilish');
  }

  // ---------- so'rovlar va xabarlar ----------
  int get pendingRequests => requests.where((r) => r.status == 'new').length;

  void notifyMember(String memberId, String title, String body, {String? uid}) {
    _run(
        _c('notifications').doc().set({
          'memberId': memberId,
          'memberUid': uid ?? memberById(memberId)?.uid,
          'title': title,
          'body': body,
          'at': Timestamp.now(),
        }),
        'xabar');
  }

  void announce(String title, String body) {
    _run(_c('announcements').doc().set({'title': title, 'body': body, 'at': Timestamp.now()}), 'e\'lon');
  }

  /// Obuna so'rovini tasdiqlaydi: sotuv yoziladi, mijozga xabar ketadi.
  bool approveRequest(String id, {required int paid, required String method}) {
    final i = requests.indexWhere((r) => r.id == id);
    if (i < 0 || requests[i].status != 'new') return false;
    final r = requests[i];
    final pi = plans.indexWhere((p) => p.name == r.planName);
    if (pi < 0) return false;
    final plan = plans[pi];
    final today = dateOnly(DateTime.now());
    final end = subEndOf(r.memberId);
    final start = (end != null && !end.isBefore(today)) ? end.add(const Duration(days: 1)) : today;
    sell(memberId: r.memberId, plan: plan, start: start, paid: paid, method: method);
    r.status = 'done';
    notifyListeners();
    _run(_c('requests').doc(id).update({'status': 'done', 'handledAt': Timestamp.now()}), 'so\'rov');
    notifyMember(r.memberId, 'Obuna tasdiqlandi', '${plan.name} obunangiz faollashtirildi.', uid: r.memberUid);
    return true;
  }

  void rejectRequest(String id, String reason) {
    final i = requests.indexWhere((r) => r.id == id);
    if (i < 0 || requests[i].status != 'new') return;
    final r = requests[i];
    r.status = 'rejected';
    notifyListeners();
    _run(_c('requests').doc(id).update({'status': 'rejected', 'reason': reason, 'handledAt': Timestamp.now()}),
        'so\'rov');
    notifyMember(r.memberId, 'Obuna so\'rovi rad etildi',
        reason.isEmpty ? 'So\'rovingiz rad etildi. Qabulxonaga murojaat qiling.' : reason,
        uid: r.memberUid);
  }

  Map<String, int> _priceMap() => {for (final p in plans) p.name: p.price, 'Bir martalik': oneTimePrice};

  void _announcePriceChanges() {
    final now = _priceMap();
    if (_gym != null && _canEditPlans && _lastPrices.isNotEmpty) {
      final lines = <String>[];
      now.forEach((k, v) {
        final o = _lastPrices[k];
        if (o == null) {
          lines.add('$k: yangi tarif, $v so\'m');
        } else if (o != v) {
          lines.add('$k: $o -> $v so\'m');
        }
      });
      if (lines.isNotEmpty) announce('Narxlar yangilandi', lines.join('\n'));
    }
    _lastPrices = now;
  }

  // ---------- tashriflar ----------
  Visit? openVisitOf(String memberId) {
    for (final v in visits) {
      if (v.memberId == memberId && v.outAt == null && v.status == 'ok') return v;
    }
    return null;
  }

  void _addVisit(Visit v, {String? memberUid}) {
    visits.add(v);
    notifyListeners();
    _run(
        _c('visits').doc(v.id).set({
          'memberId': v.memberId,
          'memberUid': memberUid,
          'guest': v.guest,
          'method': v.method,
          'inAt': Timestamp.fromDate(v.inAt),
          'outAt': null,
          'status': v.status,
          'denyReason': v.denyReason,
        }),
        'tashrif');
  }

  CheckInResult checkIn(String memberId) {
    if (openVisitOf(memberId) != null) return CheckInResult.already;
    final st = statusOf(memberId);
    final mUid = memberById(memberId)?.uid;
    final id = _c('visits').doc().id;
    if (st == SubStatus.none || st == SubStatus.expired || st == SubStatus.future) {
      _addVisit(
          Visit(id, memberId, '', 'manual', DateTime.now(), 'denied',
              denyReason: st == SubStatus.none ? 'obuna yo\'q' : 'obuna tugagan'),
          memberUid: mUid);
      return CheckInResult.denied;
    }
    _addVisit(Visit(id, memberId, '', 'manual', DateTime.now(), 'ok'), memberUid: mUid);
    return CheckInResult.ok;
  }

  void oneTimeVisit(String guest, int amount, String method) {
    final now = DateTime.now();
    _addVisit(Visit(_c('visits').doc().id, null, guest, 'manual', now, 'ok'));
    if (amount > 0) {
      final ref = _c('payments').doc();
      final receipt = _receipt++;
      payments.add(Payment(ref.id, receipt, null, guest, 'oneTime', amount, method, now));
      notifyListeners();
      _run(ref.set(_payData(receipt, null, null, guest, 'oneTime', amount, method, now)), 'bir martalik to\'lov');
    }
  }

  void checkOut(String visitId) {
    final now = DateTime.now();
    for (final v in visits) {
      if (v.id == visitId) v.outAt = now;
    }
    notifyListeners();
    _run(_c('visits').doc(visitId).update({'outAt': Timestamp.fromDate(now)}), 'chiqish');
  }

  List<Visit> visitsOnDay(String key) =>
      visits.where((v) => dayKey(v.inAt) == key).toList()..sort((a, b) => b.inAt.compareTo(a.inAt));

  int okVisitsOn(String key) => visits.where((v) => v.status == 'ok' && dayKey(v.inAt) == key).length;

  List<Visit> insideNow() {
    final today = dayKey(DateTime.now());
    return visits.where((v) => v.status == 'ok' && v.outAt == null && dayKey(v.inAt) == today).toList();
  }

  // ---------- moliya ----------
  void addExpense(String category, String note, int amount) {
    final ref = _c('expenses').doc();
    final now = DateTime.now();
    expenses.add(Expense(ref.id, category, note, amount, now));
    notifyListeners();
    _run(
        ref.set({'category': category, 'note': note, 'amount': amount, 'at': Timestamp.fromDate(now)}),
        'xarajat');
  }

  void closeDay() {
    final now = DateTime.now();
    final batch = _db.batch();
    for (final v in visits) {
      if (v.outAt == null && v.status == 'ok') {
        v.outAt = now;
        batch.update(_c('visits').doc(v.id), {'outAt': Timestamp.fromDate(now)});
      }
    }
    final key = dayKey(now);
    closedDays.add(key);
    batch.set(_c('dailyStats').doc(key), {'closed': true, 'closedAt': Timestamp.fromDate(now)},
        SetOptions(merge: true));
    notifyListeners();
    _run(batch.commit(), 'kunni yopish');
  }

  int _sumPay(bool Function(Payment) test) =>
      payments.where((p) => !p.cancelled && test(p)).fold<int>(0, (a, p) => a + p.amount);

  int subIncomeOn(String key) => _sumPay((p) => p.kind != 'oneTime' && dayKey(p.at) == key);
  int oneIncomeOn(String key) => _sumPay((p) => p.kind == 'oneTime' && dayKey(p.at) == key);
  int incomeOn(String key) => subIncomeOn(key) + oneIncomeOn(key);
  int expenseOn(String key) =>
      expenses.where((e) => dayKey(e.at) == key).fold<int>(0, (a, e) => a + e.amount);

  int monthIncome(int year, int month) =>
      _sumPay((p) => p.at.year == year && p.at.month == month);
  int monthExpense(int year, int month) => expenses
      .where((e) => e.at.year == year && e.at.month == month)
      .fold<int>(0, (a, e) => a + e.amount);
  int monthByMethod(int year, int month, String method) =>
      _sumPay((p) => p.at.year == year && p.at.month == month && p.method == method);
}

final store = Store();
