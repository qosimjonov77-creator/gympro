import 'package:flutter_test/flutter_test.dart';
import 'package:gympro_admin/data/store.dart';

void main() {
  late Store s;
  late String id;

  setUp(() {
    s = Store();
    id = s.addMember('Ali', 'Valiyev', '+998901234567');
  });

  test('1 oylik obuna 18.11.2026 dan: tugash 17.12.2026, qisman to\'lovda qarz 100 000', () {
    s.sell(memberId: id, plan: s.plans[0], start: DateTime(2026, 11, 18), paid: 200000, method: 'Naqd');
    expect(s.subEndOf(id), DateTime(2026, 12, 17));
    expect(s.debtOf(id), 100000);
  });

  test('Qarz to\'langach qarz 0 bo\'ladi', () {
    s.sell(memberId: id, plan: s.plans[0], start: DateTime.now(), paid: 200000, method: 'Naqd');
    s.payDebt(id, 100000, 'Naqd');
    expect(s.debtOf(id), 0);
  });

  test('Tushum to\'lov qabul qilingan kunga yoziladi', () {
    s.sell(memberId: id, plan: s.plans[0], start: DateTime.now(), paid: 200000, method: 'Naqd');
    s.payDebt(id, 100000, 'Naqd');
    expect(s.incomeOn(dayKey(DateTime.now())), 300000);
    expect(s.incomeOn('2000-01-01'), 0);
  });

  test('Bekor qilingan to\'lov statistikadan ayiriladi, yozuvi qoladi', () {
    s.sell(memberId: id, plan: s.plans[0], start: DateTime.now(), paid: 300000, method: 'Naqd');
    final p = s.payments.first;
    s.cancelPayment(p.id, 'Xato kiritilgan');
    expect(s.incomeOn(dayKey(DateTime.now())), 0);
    expect(s.payments.length, 1);
    expect(s.payments.first.cancelled, isTrue);
    expect(s.payments.first.cancelReason, 'Xato kiritilgan');
  });

  test('Bekor qilingan to\'lov qarzga qaytadi', () {
    s.sell(memberId: id, plan: s.plans[0], start: DateTime.now(), paid: 300000, method: 'Naqd');
    s.cancelPayment(s.payments.first.id, 'Xato');
    expect(s.debtOf(id), 300000);
  });

  test('Tugagan obunali a\'zo check-in da rad etiladi', () {
    s.sell(memberId: id, plan: s.plans[0], start: DateTime(2026, 1, 1), paid: 300000, method: 'Naqd');
    expect(s.statusOf(id), SubStatus.expired);
    expect(s.checkIn(id), CheckInResult.denied);
  });

  test('Obunasiz a\'zo check-in da rad etiladi', () {
    expect(s.checkIn(id), CheckInResult.denied);
  });

  test('Faol obunali a\'zo check-in qiladi, ikkinchi marta "allaqachon"', () {
    s.sell(memberId: id, plan: s.plans[0], start: DateTime.now(), paid: 300000, method: 'Naqd');
    expect(s.checkIn(id), CheckInResult.ok);
    expect(s.checkIn(id), CheckInResult.already);
  });

  test('Kunlik foyda = tushum - xarajat', () {
    s.sell(memberId: id, plan: s.plans[0], start: DateTime.now(), paid: 300000, method: 'Naqd');
    s.addExpense('Ijara', '', 100000);
    final k = dayKey(DateTime.now());
    expect(s.incomeOn(k) - s.expenseOn(k), 200000);
  });

  test('Kunni yopish ochiq tashriflarni yopadi', () {
    s.sell(memberId: id, plan: s.plans[0], start: DateTime.now(), paid: 300000, method: 'Naqd');
    s.checkIn(id);
    s.closeDay();
    expect(s.insideNow(), isEmpty);
    expect(s.closedDays, contains(dayKey(DateTime.now())));
  });

  test('Faol obuna bo\'lsa, yangi obuna eski tugagandan keyin boshlanadi (statusOf)', () {
    s.sell(memberId: id, plan: s.plans[0], start: DateTime.now(), paid: 300000, method: 'Naqd');
    final firstEnd = s.subEndOf(id)!;
    s.sell(memberId: id, plan: s.plans[0], start: firstEnd.add(const Duration(days: 1)), paid: 300000, method: 'Naqd');
    expect(s.subEndOf(id), firstEnd.add(const Duration(days: 30)));
  });
}
