import 'package:flutter/foundation.dart';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class Member {
  final String id, first, last, phone;
  final DateTime createdAt;
  bool archived;
  Member(this.id, this.first, this.last, this.phone, this.createdAt, {this.archived = false});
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

enum SubStatus { none, active, expiring, expired, future }

enum CheckInResult { ok, already, denied }

/// Vaqtincha xotiradagi ma'lumotlar ombori. Firebase ulanganda repository bilan almashtiriladi.
class Store extends ChangeNotifier {
  final members = <Member>[];
  final subs = <Sub>[];
  final payments = <Payment>[];
  final visits = <Visit>[];
  final expenses = <Expense>[];
  final closedDays = <String>{};
  final staff = <Staff>[Staff('Siz', '', 'Egasi')];
  final plans = <Plan>[
    Plan('1 oylik', 30, 300000),
    Plan('3 oylik', 90, 800000),
    Plan('6 oylik', 180, 1500000),
    Plan('12 oylik', 365, 2700000),
  ];
  int oneTimePrice = 30000;
  int warnDays = 3;

  int _seq = 0;
  int _receipt = 1;
  String _id() => '${DateTime.now().microsecondsSinceEpoch}_${_seq++}';

  void changed() => notifyListeners();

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
    final m = Member(_id(), first.trim(), last.trim(), phone.trim(), DateTime.now());
    members.add(m);
    notifyListeners();
    return m.id;
  }

  void archive(String id) {
    memberById(id)?.archived = true;
    notifyListeners();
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

  // ---------- sotuv va to'lov ----------
  int sell({
    required String memberId,
    required Plan plan,
    required DateTime start,
    required int paid,
    required String method,
  }) {
    final s = dateOnly(start);
    subs.add(Sub(_id(), memberId, plan.name, plan.days, plan.price, s, s.add(Duration(days: plan.days - 1))));
    final receipt = _receipt++;
    if (paid > 0) {
      payments.add(Payment(_id(), receipt, memberId, '', 'subscription', paid, method, DateTime.now()));
    }
    notifyListeners();
    return receipt;
  }

  void payDebt(String memberId, int amount, String method) {
    final debt = debtOf(memberId);
    final a = amount > debt ? debt : amount;
    if (a <= 0) return;
    payments.add(Payment(_id(), _receipt++, memberId, '', 'debt', a, method, DateTime.now()));
    notifyListeners();
  }

  void cancelPayment(String id, String reason) {
    for (final p in payments) {
      if (p.id == id) {
        p.cancelled = true;
        p.cancelReason = reason;
      }
    }
    notifyListeners();
  }

  // ---------- tashriflar ----------
  Visit? openVisitOf(String memberId) {
    for (final v in visits) {
      if (v.memberId == memberId && v.outAt == null && v.status == 'ok') return v;
    }
    return null;
  }

  CheckInResult checkIn(String memberId) {
    if (openVisitOf(memberId) != null) return CheckInResult.already;
    final st = statusOf(memberId);
    if (st == SubStatus.none || st == SubStatus.expired || st == SubStatus.future) {
      visits.add(Visit(_id(), memberId, '', 'manual', DateTime.now(), 'denied',
          denyReason: st == SubStatus.none ? 'obuna yo\'q' : 'obuna tugagan'));
      notifyListeners();
      return CheckInResult.denied;
    }
    visits.add(Visit(_id(), memberId, '', 'manual', DateTime.now(), 'ok'));
    notifyListeners();
    return CheckInResult.ok;
  }

  void oneTimeVisit(String guest, int amount, String method) {
    final now = DateTime.now();
    visits.add(Visit(_id(), null, guest, 'manual', now, 'ok'));
    if (amount > 0) {
      payments.add(Payment(_id(), _receipt++, null, guest, 'oneTime', amount, method, now));
    }
    notifyListeners();
  }

  void checkOut(String visitId) {
    for (final v in visits) {
      if (v.id == visitId) v.outAt = DateTime.now();
    }
    notifyListeners();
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
    expenses.add(Expense(_id(), category, note, amount, DateTime.now()));
    notifyListeners();
  }

  void closeDay() {
    final now = DateTime.now();
    for (final v in visits) {
      if (v.outAt == null && v.status == 'ok') v.outAt = now;
    }
    closedDays.add(dayKey(now));
    notifyListeners();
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
