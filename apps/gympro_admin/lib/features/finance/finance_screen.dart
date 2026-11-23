import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../data/store.dart';
import '../../shared/widgets.dart';

class FinanceScreen extends StatelessWidget {
  const FinanceScreen({super.key});

  static const _months = [
    '', 'Yanvar', 'Fevral', 'Mart', 'Aprel', 'May', 'Iyun',
    'Iyul', 'Avgust', 'Sentyabr', 'Oktyabr', 'Noyabr', 'Dekabr'
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final now = DateTime.now();
          final profit = store.monthIncome(now.year, now.month) - store.monthExpense(now.year, now.month);
          final pays = store.payments
              .where((p) => p.at.year == now.year && p.at.month == now.month)
              .toList()
              .reversed
              .toList();
          final exps = store.expenses
              .where((e) => e.at.year == now.year && e.at.month == now.month)
              .toList()
              .reversed
              .toList();
          final closed = store.closedDays.contains(dayKey(now));

          return PageBody(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              PageHeader('Moliya', subtitle: '${_months[now.month]} ${now.year}', actions: [
                GhostButton('Eksport', onPressed: () => _export(context)),
                GhostButton('Xarajat', onPressed: () => _expense(context)),
                LimeButton(closed ? 'Kun yopilgan' : 'Kunni yopish',
                    icon: Icons.lock_outline, onPressed: closed ? null : () => _closeDay(context)),
              ]),
              AppCard(
                color: AppColors.ink,
                child: Row(children: [
                  Expanded(child: _dark('Oy boshidan foyda', fmt(profit), AppColors.lime)),
                  Expanded(child: _dark('Naqd', fmt(store.monthByMethod(now.year, now.month, 'Naqd')), Colors.white)),
                  Expanded(child: _dark('Karta', fmt(store.monthByMethod(now.year, now.month, 'Karta')), Colors.white)),
                  Expanded(
                      child: _dark('O\'tkazma', fmt(store.monthByMethod(now.year, now.month, 'O\'tkazma')), Colors.white)),
                ]),
              ),
              const SizedBox(height: 18),
              const Text('Kunlar bo\'yicha', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              DataGrid(
                headers: const ['Kun', 'Tashrif', 'Obuna', 'Bir martalik', 'Xarajat', 'Foyda'],
                flex: const [2, 1, 2, 2, 2, 2],
                rows: [
                  for (var d = now.day; d >= 1; d--)
                    () {
                      final k = dayKey(DateTime(now.year, now.month, d));
                      final sub = store.subIncomeOn(k);
                      final one = store.oneIncomeOn(k);
                      final ex = store.expenseOn(k);
                      final pr = sub + one - ex;
                      return [
                        t('${d.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}', bold: true),
                        t('${store.okVisitsOn(k)}'),
                        t(fmt(sub)),
                        t(fmt(one)),
                        t(fmt(ex)),
                        t(fmt(pr), bold: true, color: pr < 0 ? AppColors.danger : (pr > 0 ? AppColors.ok : null)),
                      ];
                    }(),
                ],
              ),
              const SizedBox(height: 22),
              const Text('To\'lovlar', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              if (pays.isEmpty)
                const EmptyState('Bu oy hali to\'lov yo\'q.')
              else
                DataGrid(
                  headers: const ['Chek', 'Kim', 'Usul', 'Summa', ''],
                  flex: const [1, 3, 2, 2, 2],
                  rows: [
                    for (final p in pays)
                      [
                        t('№${p.receiptNo}'),
                        t(p.memberId == null ? '${p.guest} (mehmon)' : store.memberName(p.memberId)),
                        t(p.method),
                        t(fmt(p.amount), bold: true),
                        p.cancelled
                            ? const Pill('Bekor qilingan', AppColors.danger)
                            : Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  onPressed: () => _cancel(context, p),
                                  child: const Text('Bekor qilish',
                                      style: TextStyle(color: AppColors.danger)),
                                ),
                              ),
                      ],
                  ],
                ),
              const SizedBox(height: 22),
              const Text('Xarajatlar', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              if (exps.isEmpty)
                const EmptyState('Bu oy hali xarajat yo\'q.')
              else
                DataGrid(
                  headers: const ['Sana', 'Toifa', 'Izoh', 'Summa'],
                  flex: const [2, 2, 3, 2],
                  rows: [
                    for (final e in exps) [t(fmtDate(e.at)), t(e.category, bold: true), t(e.note), t(fmt(e.amount))],
                  ],
                ),
            ]),
          );
        },
      );

  Widget _dark(String a, String b, Color c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(a, style: const TextStyle(color: Colors.white60)),
        const SizedBox(height: 6),
        Text(b, style: TextStyle(color: c, fontSize: 26, fontWeight: FontWeight.w800)),
      ]);

  /// D-19
  Future<void> _expense(BuildContext context) async {
    final cat = TextEditingController();
    final sum = TextEditingController();
    final note = TextEditingController();
    final ok = await showAppDialog(context,
        title: 'Xarajat qo\'shish',
        body: Column(children: [
          field('Toifa (ijara, kommunal, maosh...)', c: cat),
          field('Summa', c: sum),
          field('Izoh', c: note),
        ]));
    if (ok != true || !context.mounted) return;
    if (cat.text.trim().isEmpty || parseInt(sum.text) <= 0) {
      toast(context, 'Toifa va summa kiritilishi shart');
      return;
    }
    store.addExpense(cat.text.trim(), note.text.trim(), parseInt(sum.text));
  }

  /// D-20
  Future<void> _closeDay(BuildContext context) async {
    final ok = await showAppDialog(context,
        title: 'Kunni yopish',
        confirm: 'Kunni yopish',
        body: const Text('Zaldagi ochiq tashriflar yopiladi. Yopilgan kunni faqat egasi qayta ochadi.'));
    if (ok == true) store.closeDay();
  }

  /// D-21
  Future<void> _cancel(BuildContext context, Payment p) async {
    final reason = TextEditingController();
    final ok = await showAppDialog(context,
        title: 'To\'lovni bekor qilish',
        confirm: 'Bekor qilish',
        cancel: 'Yopish',
        danger: true,
        body: Column(children: [
          Text('Chek №${p.receiptNo} · ${fmt(p.amount)} so\'m'),
          const SizedBox(height: 12),
          field('Sabab (majburiy)', c: reason),
        ]));
    if (ok != true || !context.mounted) return;
    if (reason.text.trim().isEmpty) {
      toast(context, 'Sabab majburiy');
      return;
    }
    store.cancelPayment(p.id, reason.text.trim());
  }

  /// D-22
  void _export(BuildContext context) => showAppDialog(context,
      title: 'Eksport',
      confirm: 'Yopish',
      showCancel: false,
      body: const Text('Excel va PDF eksport keyingi bosqichda ulanadi.'));
}
