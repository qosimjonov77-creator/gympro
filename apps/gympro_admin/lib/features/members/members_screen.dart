import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/store.dart';
import '../../shared/widgets.dart';

class MembersScreen extends StatefulWidget {
  const MembersScreen({super.key});
  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  String q = '';
  String status = 'Hammasi';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final all = store.activeMembers;
          final list = all.where((m) {
            final okStatus = status == 'Hammasi' ||
                (status == 'Qarzdorlar' ? store.debtOf(m.id) > 0 : store.statusLabel(m.id) == status);
            final okQ = q.isEmpty || m.name.toLowerCase().contains(q.toLowerCase()) || m.phone.contains(q);
            return okStatus && okQ;
          }).toList();

          return PageBody(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              PageHeader('A\'zolar',
                  subtitle: '${all.length} ta a\'zo',
                  actions: [LimeButton('Yangi a\'zo', onPressed: () => _newMember(context))]),
              if (all.isEmpty)
                EmptyState('Hali a\'zo yo\'q. Birinchi a\'zoni qo\'shing.',
                    actionLabel: 'Yangi a\'zo', onAction: () => _newMember(context))
              else ...[
                Row(children: [
                  SizedBox(
                    width: 320,
                    child: TextField(
                      onChanged: (v) => setState(() => q = v),
                      decoration: const InputDecoration(
                        hintText: 'Ism yoki telefon bo\'yicha qidirish',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ChipsRow(
                      items: const ['Hammasi', 'Faol', 'Tugayapti', 'Tugagan', 'Obunasiz', 'Qarzdorlar'],
                      selected: status,
                      onChanged: (v) => setState(() => status = v),
                    ),
                  ),
                ]),
                const SizedBox(height: 16),
                if (list.isEmpty)
                  const EmptyState('Hech narsa topilmadi.')
                else
                  DataGrid(
                    headers: const ['A\'zo', 'Telefon', 'Tugash', 'Qarz', 'Holat'],
                    flex: const [3, 3, 2, 2, 2],
                    onTap: (r) => context.go('/members/${list[r].id}'),
                    rows: [
                      for (final m in list)
                        [
                          t(m.name, bold: true),
                          t(m.phone),
                          t(store.subEndOf(m.id) == null ? '—' : fmtDate(store.subEndOf(m.id)!)),
                          t(store.debtOf(m.id) == 0 ? '—' : fmt(store.debtOf(m.id))),
                          statusPill(store.statusLabel(m.id)),
                        ],
                    ],
                  ),
              ],
            ]),
          );
        },
      );

  /// D-07
  Future<void> _newMember(BuildContext context) async {
    final first = TextEditingController();
    final last = TextEditingController();
    final phone = TextEditingController(text: '+998 ');
    final ok = await showAppDialog(context,
        title: 'Yangi a\'zo',
        body: Column(children: [
          field('Ism', c: first),
          field('Familiya', c: last),
          field('Telefon (+998...)', c: phone),
          const Text('Mobil ilovaga kirish shu raqam bilan bo\'ladi.',
              style: TextStyle(fontSize: 12, color: Colors.black54)),
        ]));
    if (ok != true || !context.mounted) return;
    if (first.text.trim().isEmpty || phone.text.trim().length < 8) {
      toast(context, 'Ism va telefon to\'ldirilishi shart');
      return;
    }
    final id = store.addMember(first.text, last.text, phone.text);
    context.go('/members/$id');
  }
}
