import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';
import '../../data/store.dart';
import '../../shared/widgets.dart';

class VisitsScreen extends StatefulWidget {
  const VisitsScreen({super.key});
  @override
  State<VisitsScreen> createState() => _VisitsScreenState();
}

class _VisitsScreenState extends State<VisitsScreen> {
  String? memberId;

  String _hm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final today = dayKey(DateTime.now());
          final log = store.visitsOnDay(today);
          final denied = log.where((v) => v.status == 'denied').length;
          final members = store.activeMembers;

          return PageBody(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              PageHeader('Tashriflar', subtitle: 'Bugungi jonli jurnal', actions: [
                GhostButton('Kirish ekrani (QR)', onPressed: () => context.go('/entrance')),
                LimeButton('Bir martalik', onPressed: () => _oneTime(context)),
              ]),
              Row(children: [
                Expanded(child: Kpi('Bugun tashrif', '${store.okVisitsOn(today)}')),
                const SizedBox(width: 14),
                Expanded(child: Kpi('Hozir zalda', '${store.insideNow().length}')),
                const SizedBox(width: 14),
                Expanded(child: Kpi('Rad etilgan', '$denied', valueColor: denied > 0 ? AppColors.danger : null)),
              ]),
              const SizedBox(height: 16),
              AppCard(
                child: members.isEmpty
                    ? const Text('Check-in uchun avval a\'zo qo\'shing.',
                        style: TextStyle(color: AppColors.muted))
                    : Row(children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: memberId,
                            hint: const Text('Qo\'lda check-in: a\'zoni tanlang'),
                            items: [
                              for (final m in members)
                                DropdownMenuItem(value: m.id, child: Text('${m.name} · ${m.phone}')),
                            ],
                            onChanged: (v) => setState(() => memberId = v),
                          ),
                        ),
                        const SizedBox(width: 12),
                        LimeButton('Check-in',
                            icon: Icons.login_rounded,
                            onPressed: memberId == null ? null : () => _checkIn(context, memberId!)),
                      ]),
              ),
              const SizedBox(height: 16),
              if (log.isEmpty)
                const EmptyState('Bugun hali tashrif yo\'q.')
              else
                DataGrid(
                  headers: const ['Vaqt', 'A\'zo', 'Usul', 'Holat', ''],
                  flex: const [1, 3, 2, 3, 2],
                  rows: [
                    for (final v in log)
                      [
                        t(_hm(v.inAt)),
                        t(v.memberId == null ? '${v.guest} (mehmon)' : store.memberName(v.memberId), bold: true),
                        t(v.method == 'phone_qr' ? 'Telefon QR' : 'Qo\'lda'),
                        v.status == 'denied'
                            ? Pill('Rad etildi: ${v.denyReason}', AppColors.danger)
                            : t(v.outAt == null ? 'Zalda' : '${_hm(v.inAt)} — ${_hm(v.outAt!)}'),
                        v.status == 'ok' && v.outAt == null
                            ? Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                    onPressed: () => store.checkOut(v.id), child: const Text('Chiqish')),
                              )
                            : const SizedBox(),
                      ],
                  ],
                ),
            ]),
          );
        },
      );

  Future<void> _checkIn(BuildContext context, String id) async {
    final r = store.checkIn(id);
    final name = store.memberName(id);
    switch (r) {
      case CheckInResult.ok:
        toast(context, '$name kirdi');
      case CheckInResult.already:
        toast(context, '$name allaqachon zalda');
      case CheckInResult.denied:
        // D-16
        final extend = await showAppDialog(context,
            title: 'Obuna muddati tugagan',
            confirm: 'Uzaytirish',
            cancel: 'Bir martalik tashrif',
            body: Text('$name: faol obuna yo\'q.\nUzaytirasizmi yoki bir martalik tashrifmi?'));
        if (!context.mounted) return;
        if (extend == true) {
          context.go('/sale?member=$id');
        } else if (extend == false) {
          _oneTime(context, guest: name);
        }
    }
  }

  /// D-17
  Future<void> _oneTime(BuildContext context, {String guest = ''}) async {
    final name = TextEditingController(text: guest);
    final sum = TextEditingController(text: '${store.oneTimePrice}');
    final ok = await showAppDialog(context,
        title: 'Bir martalik mehmon',
        confirm: 'To\'lovni qabul qilish',
        body: Column(children: [field('Ism', c: name), field('Summa', c: sum)]));
    if (ok == true && context.mounted) {
      if (name.text.trim().isEmpty) {
        toast(context, 'Ism kiritilmadi');
        return;
      }
      store.oneTimeVisit(name.text.trim(), parseInt(sum.text), 'Naqd');
    }
  }
}
