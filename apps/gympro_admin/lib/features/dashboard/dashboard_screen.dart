import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../data/store.dart';
import '../../shared/widgets.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final now = DateTime.now();
          final members = store.activeMembers;
          final activeCount = members.where((m) {
            final s = store.statusOf(m.id);
            return s == SubStatus.active || s == SubStatus.expiring;
          }).length;
          final inside = store.insideNow();
          var debtSum = 0;
          for (final m in members) {
            debtSum += store.debtOf(m.id);
          }
          final days = [
            for (var i = 13; i >= 0; i--) store.incomeOn(dayKey(now.subtract(Duration(days: i)))),
          ];
          final profit = store.monthIncome(now.year, now.month) - store.monthExpense(now.year, now.month);

          final alerts = <(String, String, Color)>[];
          for (final m in members) {
            final st = store.statusOf(m.id);
            if (st == SubStatus.expiring) {
              alerts.add((m.name, 'Obuna tez orada tugaydi (${fmtDate(store.subEndOf(m.id)!)})', AppColors.warn));
            } else if (st == SubStatus.expired) {
              alerts.add((m.name, 'Obuna tugagan', AppColors.danger));
            }
            final d = store.debtOf(m.id);
            if (d > 0) alerts.add((m.name, 'Qarz: ${fmt(d)} so\'m', AppColors.danger));
          }

          return PageBody(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Xayrli kun!', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('${fmtDate(now)} · Asosiy filial', style: const TextStyle(color: AppColors.muted)),
              const SizedBox(height: 22),
              Row(children: [
                Expanded(child: _Kpi('Faol a\'zolar', '$activeCount', Icons.people_alt_outlined)),
                const SizedBox(width: 14),
                Expanded(child: _Kpi('Hozir zalda', '${inside.length}', Icons.login_rounded)),
                const SizedBox(width: 14),
                Expanded(child: _Kpi('Bugungi tushum', fmt(store.incomeOn(dayKey(now))), Icons.payments_outlined)),
                const SizedBox(width: 14),
                Expanded(child: _Kpi('Qarzdorlik', fmt(debtSum), Icons.warning_amber_rounded)),
              ]),
              const SizedBox(height: 18),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 3, child: _Chart(days)),
                const SizedBox(width: 14),
                Expanded(
                  flex: 2,
                  child: AppCard(
                    color: AppColors.ink,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Shu oy', style: TextStyle(color: Colors.white60)),
                      const SizedBox(height: 8),
                      Text(fmt(profit),
                          style: const TextStyle(
                              color: AppColors.lime, fontSize: 30, fontWeight: FontWeight.w800)),
                      const Text('oy boshidan foyda', style: TextStyle(color: Colors.white60)),
                      const SizedBox(height: 70),
                    ]),
                  ),
                ),
              ]),
              const SizedBox(height: 18),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Hozir zalda', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 10),
                      if (inside.isEmpty)
                        const Text('Hozir zalda hech kim yo\'q', style: TextStyle(color: AppColors.muted)),
                      for (final v in inside)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const CircleAvatar(
                              backgroundColor: AppColors.bg, child: Icon(Icons.person, color: AppColors.ink)),
                          title: Text(v.memberId == null ? v.guest : store.memberName(v.memberId)),
                          trailing: Text(
                              '${v.inAt.hour.toString().padLeft(2, '0')}:${v.inAt.minute.toString().padLeft(2, '0')}',
                              style: const TextStyle(color: AppColors.muted)),
                        ),
                    ]),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Diqqat', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 10),
                      if (alerts.isEmpty) const Text('Hammasi joyida', style: TextStyle(color: AppColors.muted)),
                      for (final a in alerts)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.circle, size: 10, color: a.$3),
                          title: Text(a.$1),
                          subtitle: Text(a.$2),
                        ),
                    ]),
                  ),
                ),
              ]),
            ]),
          );
        },
      );
}

class _Kpi extends StatelessWidget {
  final String label, value;
  final IconData icon;
  const _Kpi(this.label, this.value, this.icon);

  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20, color: AppColors.muted),
          const SizedBox(height: 12),
          Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: AppColors.muted)),
        ]),
      );
}

class _Chart extends StatelessWidget {
  final List<int> values;
  const _Chart(this.values);

  @override
  Widget build(BuildContext context) {
    var maxV = 1;
    for (final v in values) {
      if (v > maxV) maxV = v;
    }
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Oxirgi 14 kun tushumi', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 16),
        SizedBox(
          height: 170,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < values.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Container(
                    height: (170 * values[i] / maxV).clamp(4, 170).toDouble(),
                    decoration: BoxDecoration(
                      color: i == values.length - 1 ? AppColors.lime : AppColors.ink,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}
