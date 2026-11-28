import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'screens/dashboard_screen.dart';
import 'screens/graph_explorer_screen.dart';
import 'screens/management_screen.dart';
import 'screens/planner_screen.dart';
import 'state/pera_state.dart';
import 'theme.dart';

void main() => runApp(const ProviderScope(child: PeraApp()));

class PeraApp extends StatelessWidget {
  const PeraApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'PERA · Rutas de Colombia',
    debugShowCheckedModeBanner: false,
    theme: buildPeraTheme(),
    home: const HomeShell(),
  );
}

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int index = 0;

  static const _pages = [
    PlannerScreen(),
    GraphExplorerScreen(),
    DashboardScreen(),
    ManagementScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final ws = ref.watch(peraControllerProvider);
    final h = ws.health;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: PeraColors.paper,
        surfaceTintColor: Colors.transparent,
        title: Row(
          children: [
            const Icon(Icons.route_rounded, color: PeraColors.teal),
            const SizedBox(width: 8),
            const Text(
              'PERA',
              style: TextStyle(
                letterSpacing: 3,
                fontWeight: FontWeight.w800,
                color: PeraColors.ink,
              ),
            ),
            const Spacer(),
            if (h != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: h.activeNodes == 0
                      ? PeraColors.goldSoft
                      : PeraColors.tealSoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  h.activeNodes == 0
                      ? 'Sesión vacía · r${h.revisionNumber}'
                      : '${h.roadConnectedCapitals}/${h.activeCapitals} cap. · r${h.revisionNumber}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: h.activeNodes == 0
                        ? PeraColors.gold
                        : PeraColors.teal,
                  ),
                ),
              ),
          ],
        ),
      ),
      body: IndexedStack(index: index, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        backgroundColor: PeraColors.surface,
        indicatorColor: PeraColors.tealSoft,
        onDestinationSelected: (i) => setState(() => index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map, color: PeraColors.teal),
            label: 'Rutas',
          ),
          NavigationDestination(
            icon: Icon(Icons.hub_outlined),
            selectedIcon: Icon(Icons.hub, color: PeraColors.teal),
            label: 'Grafo',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart, color: PeraColors.teal),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune, color: PeraColors.teal),
            label: 'Gestión',
          ),
        ],
      ),
    );
  }
}
