import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';
import '../../data/store.dart';
import '../../shared/widgets.dart';

class SaleScreen extends StatefulWidget {
  final String? memberId;
  const SaleScreen({super.key, this.memberId});
  @override
  State<SaleScreen> createState() => _SaleScreenState();
}

class _SaleScreenState extends State<SaleScreen> {
  String? memberId;
  int plan = 0;
  String method = 'Naqd';
  DateTime? startOverride;
  final paid = TextEditingController();
  bool paidTouched = false;

  @override
  void initState() {
    super.initState();
    memberId = widget.memberId;
  }

  /// Faol obuna bo'lsa, yangisi eski tugashdan keyingi kundan boshlanadi
  DateTime _autoStart() {
    final today = dateOnly(DateTime.now());
    if (memberId == null) return today;
    final st = store.statusOf(memberId!);
    final end = store.subEndOf(memberId!);
    if ((st == SubStatus.active || st == SubStatus.expiring) && end != null) {
      return end.add(const Duration(days: 1));
    }
    return today;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final members = store.activeMembers;
          if (members.isEmpty) {
            return PageBody(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const PageHeader('Obuna sotish'),
                EmptyState('Obuna sotish uchun avval a\'zo qo\'shing.',
                    actionLabel: 'A\'zolarga o\'tish', onAction: () => context.go('/members')),
              ]),
            );
          }
          if (memberId != null && store.memberById(memberId!) == null) memberId = null;
          final p = store.plans[plan.clamp(0, store.plans.length - 1)];
          if (!paidTouched) paid.text = '${p.price}';
          final paidN = parseInt(paid.text);
          final debt = (p.price - paidN).clamp(0, p.price);
          final start = startOverride ?? _autoStart();
          final end = start.add(Duration(days: p.days - 1));

          return PageBody(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const PageHeader('Obuna sotish'),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  flex: 3,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    AppCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('1. A\'zo', style: TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          initialValue: memberId,
                          hint: const Text('A\'zoni tanlang'),
                          items: [
                            for (final m in members)
                              DropdownMenuItem(value: m.id, child: Text('${m.name} · ${m.phone}')),
                          ],
                          onChanged: (v) => setState(() {
                            memberId = v;
                            startOverride = null;
                          }),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 14),
                    AppCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('2. Tarif', style: TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 12),
                        Wrap(spacing: 12, runSpacing: 12, children: [
                          for (var i = 0; i < store.plans.length; i++)
                            InkWell(
                              onTap: () => setState(() {
                                plan = i;
                                paidTouched = false;
                              }),
                              child: Container(
                                width: 150,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: i == plan ? AppColors.lime : Colors.white,
                                  border: Border.all(color: i == plan ? AppColors.ink : AppColors.line),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(store.plans[i].name, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  Text('${fmt(store.plans[i].price)} so\'m'),
                                ]),
                              ),
                            ),
                        ]),
                        const SizedBox(height: 14),
                        Row(children: [
                          const Text('Boshlanish: '),
                          TextButton(
                            onPressed: () async {
                              final d = await showDatePicker(
                                context: context,
                                initialDate: start,
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2100),
                              );
                              if (d != null) setState(() => startOverride = d);
                            },
                            child: Text(fmtDate(start)),
                          ),
                        ]),
                      ]),
                    ),
                    const SizedBox(height: 14),
                    AppCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('3. To\'lov', style: TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 12),
                        ChipsRow(
                          items: const ['Naqd', 'Karta', 'O\'tkazma'],
                          selected: method,
                          onChanged: (v) => setState(() => method = v),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: paid,
                          onChanged: (_) => setState(() => paidTouched = true),
                          decoration: const InputDecoration(labelText: 'To\'lanayotgan summa'),
                        ),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(width: 18),
                Expanded(
                  flex: 2,
                  child: AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Xulosa', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                      const SizedBox(height: 14),
                      _row('A\'zo', memberId == null ? '—' : store.memberName(memberId)),
                      _row('Tarif', p.name),
                      _row('Boshlanish', fmtDate(start)),
                      _row('Tugash', fmtDate(end)),
                      _row('Narx', fmt(p.price)),
                      _row('To\'lanadi', fmt(paidN)),
                      _row('Qarz', fmt(debt), color: debt > 0 ? AppColors.danger : null),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: LimeButton('Sotishni tasdiqlash',
                            icon: Icons.check,
                            onPressed: memberId == null ? null : () => _confirm(context, p, start, end, paidN)),
                      ),
                    ]),
                  ),
                ),
              ]),
            ]),
          );
        },
      );

  Widget _row(String a, String b, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(a, style: const TextStyle(color: AppColors.muted)),
          Flexible(child: Text(b, style: TextStyle(fontWeight: FontWeight.w700, color: color))),
        ]),
      );

  /// D-12 -> D-13
  Future<void> _confirm(BuildContext context, Plan p, DateTime start, DateTime end, int paidN) async {
    final ok = await showAppDialog(context,
        title: 'Sotuvni tasdiqlang',
        confirm: 'Tasdiqlash',
        body: Text('${store.memberName(memberId)}\n${p.name} · ${fmtDate(start)} — ${fmtDate(end)}\n'
            'To\'lov: ${fmt(paidN)} so\'m ($method)'));
    if (ok != true || !context.mounted) return;
    final id = memberId!;
    final receipt = store.sell(memberId: id, plan: p, start: start, paid: paidN, method: method);
    await showAppDialog(context,
        title: 'Chek №$receipt',
        confirm: 'Yopish',
        showCancel: false,
        body: Text('${store.memberName(id)}\n${p.name}\n${fmtDate(start)} — ${fmtDate(end)}\n'
            'To\'langan: ${fmt(paidN)} so\'m'));
    if (context.mounted) context.go('/members/$id');
  }
}
