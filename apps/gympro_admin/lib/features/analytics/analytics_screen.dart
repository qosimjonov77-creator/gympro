import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../data/store.dart';
import '../../shared/widgets.dart';

class AnalyticsScreen extends StatelessWidget {
  const AnalyticsScreen({super.key});

  static const _names = ['Yan', 'Fev', 'Mar', 'Apr', 'May', 'Iyn', 'Iyl', 'Avg', 'Sen', 'Okt', 'Noy', 'Dek'];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final y = DateTime.now().year;
          final inc = [for (var m = 1; m <= 12; m++) store.monthIncome(y, m)];
          final exp = [for (var m = 1; m <= 12; m++) store.monthExpense(y, m)];
          final totalInc = inc.fold<int>(0, (a, b) => a + b);
          final totalExp = exp.fold<int>(0, (a, b) => a + b);
          var maxV = 1;
          for (var i = 0; i < 12; i++) {
            if (inc[i] > maxV) maxV = inc[i];
            if (exp[i] > maxV) maxV = exp[i];
          }
          final subsSold = store.subs.where((s) => s.start.year == y).length;

          return PageBody(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              PageHeader('Analitika', subtitle: '$y'),
              Row(children: [
                Expanded(child: Kpi('Yillik tushum', fmt(totalInc))),
                const SizedBox(width: 14),
                Expanded(child: Kpi('Yillik xarajat', fmt(totalExp))),
                const SizedBox(width: 14),
                Expanded(
                    child: Kpi('Sof foyda', fmt(totalInc - totalExp),
                        valueColor: totalInc - totalExp >= 0 ? AppColors.ok : AppColors.danger)),
                const SizedBox(width: 14),
                Expanded(child: Kpi('Sotilgan obunalar', '$subsSold')),
              ]),
              const SizedBox(height: 16),
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Oylar bo\'yicha tushum va xarajat',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 220,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      for (var i = 0; i < 12; i++)
                        Expanded(
                          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _bar(180 * inc[i] / maxV, AppColors.ink),
                                const SizedBox(width: 3),
                                _bar(180 * exp[i] / maxV, AppColors.lime),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(_names[i], style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                          ]),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  const Row(children: [
                    Icon(Icons.circle, size: 10, color: AppColors.ink),
                    SizedBox(width: 6),
                    Text('Tushum'),
                    SizedBox(width: 16),
                    Icon(Icons.circle, size: 10, color: AppColors.lime),
                    SizedBox(width: 6),
                    Text('Xarajat'),
                  ]),
                ]),
              ),
            ]),
          );
        },
      );

  Widget _bar(double h, Color c) => Container(
        width: 16,
        height: h < 3 ? 3 : h,
        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4)),
      );
}
