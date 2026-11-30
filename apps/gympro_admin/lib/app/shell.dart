import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../data/auth.dart';
import '../data/store.dart';
import 'theme.dart';

class _Item {
  final String label, path;
  final IconData icon;
  const _Item(this.label, this.path, this.icon);
}

const _items = [
  _Item('Dashboard', '/dashboard', Icons.grid_view_rounded),
  _Item('A\'zolar', '/members', Icons.people_alt_outlined),
  _Item('Obuna sotish', '/sale', Icons.sell_outlined),
  _Item('Tashriflar', '/visits', Icons.login_rounded),
  _Item('So\'rovlar', '/requests', Icons.notifications_none_rounded),
  _Item('Moliya', '/finance', Icons.account_balance_wallet_outlined),
  _Item('Analitika', '/analytics', Icons.bar_chart_rounded),
  _Item('Sozlamalar', '/settings', Icons.settings_outlined),
];

class AdminShell extends StatelessWidget {
  final Widget child;
  const AdminShell({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final path = GoRouterState.of(context).uri.path;
    return ListenableBuilder(
      listenable: Listenable.merge([auth, store]),
      builder: (context, _) {
        final initial = auth.name.isEmpty ? '?' : auth.name[0].toUpperCase();
        return Scaffold(
          body: Row(
            children: [
              Container(
                width: 232,
                color: AppColors.ink,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 8),
                    Row(children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: AppColors.lime,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.fitness_center, size: 18, color: AppColors.ink),
                      ),
                      const SizedBox(width: 10),
                      const Text('GymPro',
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                    ]),
                    const SizedBox(height: 28),
                    for (final it in _items)
                      if (auth.canOpen(it.path))
                        _NavTile(item: it, selected: path == it.path || path.startsWith('${it.path}/')),
                    const Spacer(),
                    const Divider(color: Colors.white24),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: AppColors.lime,
                        child: Text(initial,
                            style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w700)),
                      ),
                      title: Text(auth.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 14)),
                      subtitle: Text(auth.roleLabel,
                          style: const TextStyle(color: Colors.white54, fontSize: 12)),
                      trailing: IconButton(
                        tooltip: 'Chiqish',
                        icon: const Icon(Icons.logout, color: Colors.white70, size: 20),
                        onPressed: () => auth.signOut(),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: child),
            ],
          ),
        );
      },
    );
  }
}

class _NavTile extends StatelessWidget {
  final _Item item;
  final bool selected;
  const _NavTile({required this.item, required this.selected});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => context.go(item.path),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: selected ? AppColors.lime : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(children: [
            Icon(item.icon, size: 19, color: selected ? AppColors.ink : Colors.white70),
            const SizedBox(width: 12),
            Text(item.path == '/requests' && store.pendingRequests > 0 ? '${item.label} (${store.pendingRequests})' : item.label,
                style: TextStyle(
                  color: selected ? AppColors.ink : Colors.white70,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                )),
          ]),
        ),
      ),
    );
  }
}
