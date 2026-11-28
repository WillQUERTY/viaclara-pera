import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/pera_theme.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/graph/graph_explorer_screen.dart';
import 'features/management/management_screen.dart';
import 'features/planner/planner_screen.dart';
import 'state/pera_controller.dart';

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
  int _index = 0;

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
        toolbarHeight: 54,
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: PeraColors.teal,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.route_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'PERA',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      letterSpacing: 2.2,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: PeraColors.ink,
                      height: 1.0,
                    ),
                  ),
                  Text(
                    'Rutas de Colombia · C++20',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: PeraColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (h != null)
              InkWell(
                onTap: () => setState(() => _index = 3),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: h.activeNodes == 0
                        ? PeraColors.goldSoft
                        : PeraColors.tealSoft,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: h.activeNodes == 0
                          ? PeraColors.gold.withValues(alpha: 0.3)
                          : PeraColors.teal.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: h.activeNodes == 0
                              ? PeraColors.gold
                              : PeraColors.teal,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        h.activeNodes == 0
                            ? 'Vacía · r${h.revisionNumber}'
                            : (h.activeMunicipalities > 0
                                  ? '${h.activeNodes} loc. · r${h.revisionNumber}'
                                  : '${h.roadConnectedCapitals}/${h.activeCapitals} cap. · r${h.revisionNumber}'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: h.activeNodes == 0
                              ? PeraColors.gold
                              : PeraColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: PeraColors.border)),
        ),
        child: NavigationBar(
          height: 66,
          selectedIndex: _index,
          backgroundColor: PeraColors.surface,
          indicatorColor: PeraColors.tealSoft,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.map_outlined),
              selectedIcon: Icon(Icons.map_rounded, color: PeraColors.teal),
              label: 'Rutas',
            ),
            NavigationDestination(
              icon: Icon(Icons.hub_outlined),
              selectedIcon: Icon(Icons.hub_rounded, color: PeraColors.teal),
              label: 'Grafo',
            ),
            NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(
                Icons.bar_chart_rounded,
                color: PeraColors.teal,
              ),
              label: 'Dashboard',
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune_rounded, color: PeraColors.teal),
              label: 'Gestión',
            ),
          ],
        ),
      ),
    );
  }
}
