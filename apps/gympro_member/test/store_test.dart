import 'package:flutter_test/flutter_test.dart';
import 'package:gympro_member/data/store.dart';

void main() {
  const plan = Plan('1 oylik', 30, 300000);

  test('Tugash sanasi = boshlanish + (kunlar - 1): 18.11.2026 dan 1 oylik -> 17.12.2026', () {
    final s = MemberStore();
    s.setSubscription(plan, DateTime(2026, 11, 18), 200000);
    expect(s.subEnd, DateTime(2026, 12, 17));
  });

  test('Qisman to\'lov 200 000 / 300 000 da qarz 100 000', () {
    final s = MemberStore();
    s.setSubscription(plan, DateTime(2026, 11, 18), 200000);
    expect(s.debt, 100000);
  });

  test('Qarz manfiy bo\'lmaydi', () {
    final s = MemberStore();
    s.setSubscription(plan, DateTime.now(), 500000);
    expect(s.debt, 0);
  });

  test('Faol obuna bilan QR kirish qabul qilinadi', () {
    final s = MemberStore()..demoSell(plan);
    final r = s.scan('gympro://in?g=demo&t=abc');
    expect(r.ok, isTrue);
    expect(s.openVisit, isNotNull);
  });

  test('Tugagan obunada kirish rad etiladi va uzaytirish taklif qilinadi', () {
    final s = MemberStore()
      ..demoSell(plan)
      ..demoExpire();
    final r = s.scan('gympro://in?g=demo&t=abc');
    expect(r.ok, isFalse);
    expect(r.canExtend, isTrue);
    expect(s.openVisit, isNull);
  });

  test('Obunasiz a\'zo rad etiladi', () {
    final r = MemberStore().scan('gympro://in?g=demo&t=abc');
    expect(r.ok, isFalse);
    expect(r.canExtend, isTrue);
  });

  test('Eskirgan QR rad etiladi', () {
    final s = MemberStore()..demoSell(plan);
    final old = DateTime.now().subtract(const Duration(minutes: 5)).millisecondsSinceEpoch;
    final r = s.scan('gympro://in?g=demo&t=abc&x=$old');
    expect(r.ok, isFalse);
    expect(r.reason, contains('eskirgan'));
  });

  test('Yangi QR (muddati o\'tmagan) qabul qilinadi', () {
    final s = MemberStore()..demoSell(plan);
    final fresh = DateTime.now().add(const Duration(seconds: 20)).millisecondsSinceEpoch;
    expect(s.scan('gympro://in?g=demo&t=abc&x=$fresh').ok, isTrue);
  });

  test('Noto\'g\'ri QR rad etiladi', () {
    final s = MemberStore()..demoSell(plan);
    expect(s.scan('salom').ok, isFalse);
    expect(s.scan('https://example.com').ok, isFalse);
  });

  test('Allaqachon kirgan a\'zo qayta kira olmaydi', () {
    final s = MemberStore()..demoSell(plan);
    expect(s.scan('gympro://in?g=demo&t=abc').ok, isTrue);
    final r = s.scan('gympro://in?g=demo&t=def');
    expect(r.ok, isFalse);
    expect(r.reason, contains('allaqachon'));
  });

  test('Zaldan 150 m dan uzoqda rad etiladi, yaqinda qabul qilinadi', () {
    final s = MemberStore()..demoSell(plan);
    expect(s.scan('gympro://in?g=demo&t=abc', distanceM: 400).ok, isFalse);
    expect(s.scan('gympro://in?g=demo&t=abc', distanceM: 40).ok, isTrue);
  });

  test('Joylashuv aniqlanmasa rad etiladi', () {
    final s = MemberStore()..demoSell(plan);
    expect(s.scan('gympro://in?g=demo&t=abc', distanceM: -1).ok, isFalse);
  });

  test('Chiqish tashrifni yopadi va bahoni saqlaydi', () {
    final s = MemberStore()..demoSell(plan);
    s.scan('gympro://in?g=demo&t=abc');
    s.checkOut(5);
    expect(s.openVisit, isNull);
    expect(s.visits.first.rating, 5);
  });

  test('Obuna tugashiga 2 kun qolsa holat "Tugayapti"', () {
    final s = MemberStore()
      ..demoSell(plan)
      ..demoExpireSoon();
    expect(s.status, SubStatus.expiring);
  });
}
