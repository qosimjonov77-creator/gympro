import 'package:flutter/material.dart';
import '../../data/store.dart';

class RequestsScreen extends StatelessWidget {
  const RequestsScreen({super.key});

  static String _d(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year} '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final list = store.requests;
        if (list.isEmpty) return const Center(child: Text('So\'rovlar yo\'q'));
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final r = list[i];
            final isNew = r.status == 'new';
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(store.memberName(r.memberId),
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(height: 4),
                    Text('${r.planName} · ${r.price} so\'m · ${_d(r.createdAt)}'),
                    const SizedBox(height: 4),
                    Text(isNew ? 'Kutilmoqda' : (r.status == 'done' ? 'Tasdiqlangan' : 'Rad etilgan')),
                    if (isNew) ...[
                      const SizedBox(height: 10),
                      Row(children: [
                        FilledButton(onPressed: () => _approve(context, r), child: const Text('Tasdiqlash')),
                        const SizedBox(width: 8),
                        OutlinedButton(onPressed: () => _reject(context, r), child: const Text('Rad etish')),
                      ]),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _approve(BuildContext context, Req r) async {
    final paid = TextEditingController(text: '${r.price}');
    var method = 'Naqd';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Obunani tasdiqlash'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${store.memberName(r.memberId)} · ${r.planName}'),
            const SizedBox(height: 12),
            TextField(
              controller: paid,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'To\'langan summa (so\'m)'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: method,
              items: [for (final m in ['Naqd', 'Karta', 'O\'tkazma']) DropdownMenuItem(value: m, child: Text(m))],
              onChanged: (v) => setS(() => method = v ?? method),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Bekor')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Tasdiqlash')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final done = store.approveRequest(r.id, paid: int.tryParse(paid.text.trim()) ?? 0, method: method);
    if (!done && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tarif topilmadi. Sozlamalarda tarif nomini tekshiring')));
    }
  }

  Future<void> _reject(BuildContext context, Req r) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('So\'rovni rad etish'),
        content: TextField(controller: reason, decoration: const InputDecoration(labelText: 'Sabab (ixtiyoriy)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Bekor')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Rad etish')),
        ],
      ),
    );
    if (ok == true) store.rejectRequest(r.id, reason.text.trim());
  }
}