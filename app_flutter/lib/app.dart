import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/pera_theme.dart';
import 'data/models/models.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/graph/graph_explorer_screen.dart';
import 'features/management/management_screen.dart';
import 'features/planner/planner_screen.dart';
import 'state/pera_controller.dart';

class PeraApp extends StatelessWidget {
  const PeraApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'VíaClara · Peajes y rutas de Colombia',
    debugShowCheckedModeBanner: false,
    theme: buildPeraTheme(),
    home: const HomeShell(),
  );
}

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  static const _pages = [
    PlannerScreen(),
    GraphExplorerScreen(),
    DashboardScreen(),
    ManagementScreen(),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ws = ref.watch(peraControllerProvider);
    final tabIndex = ref.watch(tabIndexProvider);
    final h = ws.health;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 56,
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: PeraColors.ink.withValues(alpha: 0.16),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.asset(
                  'assets/viaclara_logo.png',
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'VíaClara',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      letterSpacing: -0.3,
                      fontSize: 17.5,
                      fontWeight: FontWeight.w900,
                      color: PeraColors.ink,
                      height: 1.05,
                    ),
                  ),
                  Text(
                    ws.technicalMode
                        ? 'Modo Técnico · PERA C++20'
                        : 'Peajes y rutas de Colombia',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: ws.technicalMode
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: ws.technicalMode
                          ? PeraColors.teal
                          : PeraColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (h != null)
              InkWell(
                onTap: () => ref.read(tabIndexProvider.notifier).setTab(3),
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
                        _statusBadgeText(h, ws.technicalMode),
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
      body: IndexedStack(index: tabIndex, children: _pages),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: PeraColors.border)),
        ),
        child: NavigationBar(
          height: 66,
          selectedIndex: tabIndex,
          backgroundColor: PeraColors.surface,
          indicatorColor: PeraColors.tealSoft,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: (i) =>
              ref.read(tabIndexProvider.notifier).setTab(i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.explore_outlined),
              selectedIcon: Icon(Icons.explore_rounded, color: PeraColors.teal),
              label: 'Viaje',
            ),
            NavigationDestination(
              icon: Icon(Icons.alt_route_outlined),
              selectedIcon: Icon(
                Icons.alt_route_rounded,
                color: PeraColors.teal,
              ),
              label: 'Desvíos',
            ),
            NavigationDestination(
              icon: Icon(Icons.toll_outlined),
              selectedIcon: Icon(Icons.toll_rounded, color: PeraColors.teal),
              label: 'Peajes',
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune_rounded, color: PeraColors.teal),
              label: 'Ajustes',
            ),
          ],
        ),
      ),
    );
  }

  static String _statusBadgeText(HealthInfo h, bool technicalMode) {
    if (h.activeNodes == 0) {
      return technicalMode ? 'Vacía · r${h.revisionNumber}' : 'Sin red';
    }
    if (technicalMode) {
      return h.activeMunicipalities > 0
          ? '${h.activeNodes} loc. · r${h.revisionNumber}'
          : '${h.roadConnectedCapitals}/${h.activeCapitals} cap. · r${h.revisionNumber}';
    }
    return h.activeMunicipalities > 0
        ? '${h.activeNodes} destinos'
        : '${h.roadConnectedCapitals} capitales';
  }
}
