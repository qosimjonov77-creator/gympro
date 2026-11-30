import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';
import '../../data/store.dart';
import '../../services/device.dart';
import '../../services/notifier.dart';
import '../../shared/widgets.dart';

/// M-18
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) => ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          screenTitle('Profil'),
          _pad(AppCard(
            child: Row(children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: AppColors.lime,
                child: Text(store.name.isEmpty ? '?' : store.name[0].toUpperCase(),
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.ink)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(store.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  Text(store.phone, style: const TextStyle(color: AppColors.muted)),
                ]),
              ),
            ]),
          )),
          _title('Qabulxona'),
          _pad(AppCard(
            child: Row(children: [
              const Icon(Icons.phone_in_talk_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Text(store.receptionPhone.isEmpty ? 'Telefon kiritilmagan' : store.receptionPhone,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              TextButton(onPressed: () => _editPhone(context), child: const Text('O\'zgartirish')),
            ]),
          )),
          _title('Ruxsatlar'),
          _pad(AppCard(
            child: Column(children: [
              FutureBuilder<String>(
                future: locationPermissionLabel(),
                builder: (c, snap) => _permRow(Icons.location_on_outlined, 'Joylashuv', snap.data ?? '...', () async {
                  await requestAppPermissions();
                  setState(() {});
                }),
              ),
              const Divider(),
              _permRow(Icons.notifications_outlined, 'Bildirishnoma', 'Eslatmalar uchun', () async {
                await Notifier.requestPermission();
                if (context.mounted) toast(context, 'So\'rov yuborildi');
              }),
            ]),
          )),
          _title('Eslatma'),
          _pad(AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Obuna tugashidan necha kun oldin eslatilsin? (soat 10:00 da)'),
              const SizedBox(height: 10),
              Wrap(spacing: 8, children: [
                for (final d in const [1, 3, 7])
                  ChoiceChip(
                    label: Text('$d kun'),
                    selected: store.warnDays == d,
                    selectedColor: AppColors.lime,
                    onSelected: (_) => store.setWarnDays(d),
                  ),
              ]),
            ]),
          )),
          _title('Til'),
          _pad(const AppCard(
            child: Row(children: [
              Icon(Icons.language),
              SizedBox(width: 12),
              Expanded(child: Text('O\'zbek (rus tili keyingi versiyada)')),
            ]),
          )),
          if (store.gymId == null) ...[
          _title('Demo rejim'),
          _pad(AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Firebase ulanguncha qabulxona va zal harakatlarini shu yerda sinab ko\'ring.',
                  style: TextStyle(color: AppColors.muted, fontSize: 13)),
              const SizedBox(height: 12),
              GhostButton('Obuna berish (qabulxona o\'rnida)', onPressed: () => _demoSell(context)),
              const SizedBox(height: 8),
              GhostButton('Obunani 2 kunga qisqartirish', onPressed: store.demoExpireSoon),
              const SizedBox(height: 8),
              GhostButton('Obunani tugatish', onPressed: store.demoExpire),
              const SizedBox(height: 8),
              GhostButton('Qarz paydo qilish', onPressed: store.demoDebt),
              const SizedBox(height: 8),
              GhostButton(
                store.gymLat == null ? 'Zalni shu joyga o\'rnatish (150 m tekshiruv)' : 'Zal joylashuvini o\'chirish',
                onPressed: () async {
                  if (store.gymLat != null) {
                    store.clearGym();
                    return;
                  }
                  final ok = await setGymHere();
                  if (context.mounted) {
                    toast(context, ok ? 'Zal shu joyga o\'rnatildi' : 'Joylashuvga ruxsat berilmadi');
                  }
                },
              ),
            ]),
          )),
          ],
          const SizedBox(height: 20),
          _pad(GhostButton('Hisobdan chiqish', danger: true, onPressed: () => _logout(context))),
        ]),
      );

  Widget _pad(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: w);

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
        child: Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      );

  Widget _permRow(IconData icon, String title, String sub, VoidCallback onTap) => Row(children: [
        Icon(icon),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(sub, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
          ]),
        ),
        TextButton(onPressed: onTap, child: const Text('So\'rash')),
      ]);

  Future<void> _editPhone(BuildContext context) async {
    final c = TextEditingController(text: store.receptionPhone);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Qabulxona telefoni'),
        content: TextField(controller: c, keyboardType: TextInputType.phone),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Bekor qilish')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.lime, foregroundColor: AppColors.ink),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Saqlash'),
          ),
        ],
      ),
    );
    if (ok == true) store.setReceptionPhone(c.text);
  }

  Future<void> _demoSell(BuildContext context) async {
    final p = await showDialog<Plan>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Tarifni tanlang'),
        children: [
          for (final p in store.plans)
            SimpleDialogOption(onPressed: () => Navigator.pop(c, p), child: Text('${p.name} · ${fmt(p.price)} so\'m')),
        ],
      ),
    );
    if (p != null) store.demoSell(p);
  }

  /// M-19
  Future<void> _logout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hisobdan chiqasizmi?'),
        content: const Text('Ilovadagi saqlangan ma\'lumotlar tozalanadi.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Bekor qilish')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Chiqish'),
          ),
        ],
      ),
    );
    if (ok == true) {
      store.logout();
      if (context.mounted) context.go('/phone');
    }
  }
}
