import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';
import '../../data/store.dart';
import '../../shared/widgets.dart';

class MemberProfileScreen extends StatelessWidget {
  final String id;
  const MemberProfileScreen({super.key, required this.id});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final m = store.memberById(id);
          if (m == null) return const Center(child: Text('A\'zo topilmadi'));
          final debt = store.debtOf(id);
          final end = store.subEndOf(id);
          final subs = store.subsOf(id).reversed.toList();
          final pays = store.payments.where((p) => p.memberId == id).toList().reversed.toList();
          final visits = store.visits.where((v) => v.memberId == id).toList().reversed.toList();

          return PageBody(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextButton.icon(
                onPressed: () => context.go('/members'),
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text('A\'zolar'),
              ),
              PageHeader(m.name, subtitle: m.phone, actions: [
                GhostButton('Arxivlash', danger: true, onPressed: () => _archive(context, m)),
                if (debt > 0) GhostButton('Qarz to\'lovi', onPressed: () => _payDebt(context, debt)),
                LimeButton('Obuna sotish',
                    icon: Icons.sell_outlined, onPressed: () => context.go('/sale?member=$id')),
              ]),
              Row(children: [
                Expanded(child: Kpi('Oxirgi tarif', subs.isEmpty ? '—' : subs.first.planName)),
                const SizedBox(width: 14),
                Expanded(child: Kpi('Tugash sanasi', end == null ? '—' : fmtDate(end))),
                const SizedBox(width: 14),
                Expanded(
                    child: Kpi('Qarz', debt == 0 ? '—' : fmt(debt),
                        valueColor: debt > 0 ? AppColors.danger : null)),
                const SizedBox(width: 14),
                Expanded(
                  child: AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Holat', style: TextStyle(color: AppColors.muted)),
                      const SizedBox(height: 12),
                      statusPill(store.statusLabel(id)),
                    ]),
                  ),
                ),
              ]),
              const SizedBox(height: 18),
              DefaultTabController(
                length: 3,
                child: AppCard(
                  child: Column(children: [
                    const TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      tabs: [Tab(text: 'Obunalar'), Tab(text: 'To\'lovlar'), Tab(text: 'Tashriflar')],
                    ),
                    SizedBox(
                      height: 280,
                      child: TabBarView(children: [
                        _list([
                          for (final s in subs)
                            (s.planName, '${fmtDate(s.start)} — ${fmtDate(s.end)}', fmt(s.price)),
                        ]),
                        _list([
                          for (final p in pays)
                            (
                              'Chek №${p.receiptNo}${p.cancelled ? ' (bekor)' : ''}',
                              '${fmtDate(p.at)} · ${p.method}',
                              fmt(p.amount)
                            ),
                        ]),
                        _list([
                          for (final v in visits)
                            (
                              fmtDate(v.inAt),
                              v.status == 'denied'
                                  ? 'Rad etildi: ${v.denyReason}'
                                  : '${_hm(v.inAt)} — ${v.outAt == null ? 'zalda' : _hm(v.outAt!)}',
                              v.method == 'phone_qr' ? 'Telefon QR' : 'Qo\'lda'
                            ),
                        ]),
                      ]),
                    ),
                  ]),
                ),
              ),
            ]),
          );
        },
      );

  String _hm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Widget _list(List<(String, String, String)> items) => items.isEmpty
      ? const Center(child: Text('Hali yozuv yo\'q', style: TextStyle(color: AppColors.muted)))
      : ListView(children: [
          for (final i in items)
            ListTile(
              title: Text(i.$1, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(i.$2),
              trailing: Text(i.$3, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
        ]);

  /// D-09
  Future<void> _payDebt(BuildContext context, int debt) async {
    final c = TextEditingController(text: '$debt');
    final ok = await showAppDialog(context,
        title: 'Qarz to\'lovi',
        confirm: 'To\'lovni qabul qilish',
        body: Column(children: [
          Text('Qarz: ${fmt(debt)} so\'m',
              style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.danger)),
          const SizedBox(height: 12),
          field('Summa', c: c),
        ]));
    if (ok == true) store.payDebt(id, parseInt(c.text), 'Naqd');
  }

  /// D-10
  Future<void> _archive(BuildContext context, Member m) async {
    final ok = await showAppDialog(context,
        title: '${m.name} arxivlansinmi?',
        confirm: 'Arxivlash',
        danger: true,
        body: const Text('A\'zo o\'chirilmaydi, faqat ro\'yxatdan yashiriladi. Tarix saqlanadi.'));
    if (ok == true && context.mounted) {
      store.archive(m.id);
      context.go('/members');
    }
  }
}
