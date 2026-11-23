import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';
import '../../data/store.dart';
import '../../shared/widgets.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) => PageBody(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PageHeader('Sozlamalar', subtitle: 'Tariflar, xodimlar, kirish QR\'i', actions: [
              LimeButton('Tarif qo\'shish', onPressed: () => _addPlan(context)),
            ]),
            const Text('Narxni o\'zgartirish uchun qatorni bosing.',
                style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 8),
            DataGrid(
              headers: const ['Tarif', 'Kunlar', 'Narx'],
              flex: const [3, 2, 3],
              onTap: (i) => _editPrice(context, i),
              rows: [
                for (final p in store.plans) [t(p.name, bold: true), t('${p.days}'), t(fmt(p.price))],
                [t('Bir martalik', bold: true), t('1'), t(fmt(store.oneTimePrice))],
              ],
            ),
            const SizedBox(height: 22),
            Row(children: [
              const Expanded(
                child: Text('Xodimlar', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              LimeButton('Xodim taklif qilish', onPressed: () => _invite(context)),
            ]),
            const SizedBox(height: 12),
            DataGrid(
              headers: const ['Ism', 'Email', 'Rol'],
              flex: const [3, 4, 2],
              rows: [
                for (final s in store.staff)
                  [t(s.name, bold: true), t(s.email.isEmpty ? '—' : s.email), Pill(s.role, AppColors.ink)],
              ],
            ),
            const SizedBox(height: 22),
            AppCard(
              child: Row(children: [
                const Icon(Icons.qr_code_2, size: 34),
                const SizedBox(width: 14),
                const Expanded(child: Text('Kirish QR\'i: har 30 soniyada yangilanadi, masofa 150 m.')),
                GhostButton('Kirish ekranini ochish', onPressed: () => context.go('/entrance')),
              ]),
            ),
          ]),
        ),
      );

  Future<void> _editPrice(BuildContext context, int i) async {
    final isOne = i >= store.plans.length;
    final c = TextEditingController(text: '${isOne ? store.oneTimePrice : store.plans[i].price}');
    final ok = await showAppDialog(context,
        title: isOne ? 'Bir martalik narx' : '${store.plans[i].name} narxi',
        body: field('Narx (so\'m)', c: c));
    if (ok != true) return;
    if (isOne) {
      store.oneTimePrice = parseInt(c.text);
    } else {
      store.plans[i].price = parseInt(c.text);
    }
    store.changed();
  }

  Future<void> _addPlan(BuildContext context) async {
    final name = TextEditingController();
    final days = TextEditingController();
    final price = TextEditingController();
    final ok = await showAppDialog(context,
        title: 'Yangi tarif',
        body: Column(children: [
          field('Nomi (masalan 2 oylik)', c: name),
          field('Kunlar soni', c: days),
          field('Narx (so\'m)', c: price),
        ]));
    if (ok != true || !context.mounted) return;
    if (name.text.trim().isEmpty || parseInt(days.text) <= 0) {
      toast(context, 'Nom va kunlar soni kiritilishi shart');
      return;
    }
    store.plans.add(Plan(name.text.trim(), parseInt(days.text), parseInt(price.text)));
    store.changed();
  }

  /// D-26
  Future<void> _invite(BuildContext context) async {
    final name = TextEditingController();
    final email = TextEditingController();
    String role = 'Qabulxona';
    final ok = await showAppDialog(context,
        title: 'Xodim taklif qilish',
        confirm: 'Qo\'shish',
        body: StatefulBuilder(
          builder: (c, setS) => Column(children: [
            field('Ism', c: name),
            field('Email', c: email),
            DropdownButtonFormField<String>(
              initialValue: role,
              items: const [
                DropdownMenuItem(value: 'Administrator', child: Text('Administrator')),
                DropdownMenuItem(value: 'Qabulxona', child: Text('Qabulxona')),
                DropdownMenuItem(value: 'Trener', child: Text('Trener')),
              ],
              onChanged: (v) => setS(() => role = v ?? role),
            ),
          ]),
        ));
    if (ok != true || !context.mounted) return;
    if (name.text.trim().isEmpty) {
      toast(context, 'Ism kiritilmadi');
      return;
    }
    store.staff.add(Staff(name.text.trim(), email.text.trim(), role));
    store.changed();
  }
}
