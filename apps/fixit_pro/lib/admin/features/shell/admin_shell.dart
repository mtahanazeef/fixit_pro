import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_providers.dart';

class _Destination {
  const _Destination(this.path, this.label, this.icon);

  final String path;
  final String label;
  final IconData icon;
}

const _destinations = [
  _Destination('/', 'Overview', Icons.dashboard_outlined),
  _Destination('/providers', 'Provider reviews', Icons.verified_user_outlined),
  _Destination('/users', 'Users', Icons.people_outline),
  _Destination('/bookings', 'Bookings', Icons.event_note_outlined),
  _Destination('/categories', 'Categories', Icons.category_outlined),
  _Destination('/complaints', 'Complaints', Icons.flag_outlined),
];

/// Which menu entry a location belongs to (/providers/abc is "Provider reviews").
int selectedIndexFor(String location) {
  for (var i = _destinations.length - 1; i > 0; i--) {
    final path = _destinations[i].path;
    if (location == path || location.startsWith('$path/')) return i;
  }
  return 0;
}

/// The frame around every admin page: a side menu and a sign-out button.
/// On a narrow window the menu becomes a drawer.
class AdminShell extends ConsumerWidget {
  const AdminShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = selectedIndexFor(location);
    final wide = MediaQuery.sizeOf(context).width >= 800;

    Future<void> signOut() => ref.read(authRepositoryProvider).signOut();

    final signOutButton = TextButton.icon(
      onPressed: signOut,
      icon: const Icon(Icons.logout),
      label: const Text('Sign out'),
    );

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              extended: true,
              selectedIndex: index,
              onDestinationSelected: (i) => context.go(_destinations[i].path),
              leading: const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'FixIt Pro Admin',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              trailing: Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: signOutButton,
                  ),
                ),
              ),
              destinations: [
                for (final d in _destinations)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    label: Text(d.label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: child),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(_destinations[index].label)),
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            children: [
              const ListTile(title: Text('FixIt Pro Admin')),
              for (var i = 0; i < _destinations.length; i++)
                ListTile(
                  leading: Icon(_destinations[i].icon),
                  title: Text(_destinations[i].label),
                  selected: i == index,
                  onTap: () {
                    Navigator.of(context).pop();
                    context.go(_destinations[i].path);
                  },
                ),
              const Spacer(),
              Padding(padding: const EdgeInsets.all(16), child: signOutButton),
            ],
          ),
        ),
      ),
      body: child,
    );
  }
}
