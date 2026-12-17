import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../services/location_tracker.dart';
import '../theme/app_theme.dart';
import '../models/delivery_route.dart';
import 'dashboard_screen.dart';
import 'map_tab_screen.dart';
import 'profile_screen.dart';
import 'route_orders_screen.dart';
import 'routes_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;
  int _routesGeneration = 0;
  final Set<int> _readyTabs = {0};
  late final LocationTracker _tracker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tracker = LocationTracker(context.read<AuthService>());
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncTracking());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tracker.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncTracking();
    }
  }

  Future<void> _openRouteOrders(DeliveryRoutePlan route) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => RouteOrdersScreen(
        routeId: route.id,
        onTrackingChanged: _syncTracking,
      ),
    ));
  }

  void _selectTab(int index) {
    setState(() {
      _index = index;
      _readyTabs.add(index);
      if (index == 2) {
        _routesGeneration++;
      }
    });
  }

  Future<void> _syncTracking() async {
    final auth = context.read<AuthService>();
    if (auth.rider?.isOnline == true) {
      await _tracker.start();
    } else {
      await _tracker.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          DashboardScreen(
            onOpenMap: () => _selectTab(1),
            onOpenOrders: _openRouteOrders,
            onOpenProfile: () => _selectTab(3),
            onTrackingChanged: _syncTracking,
          ),
          // Tear the map down when leaving the tab. Keeping a live GoogleMap
          // in IndexedStack (and stacking a second one from dashboard push)
          // has crashed the iOS Maps SDK with an active route.
          _index == 1
              ? const MapTabScreen()
              : const SizedBox.shrink(),
          _readyTabs.contains(2)
              ? RoutesScreen(
                  key: ValueKey(_routesGeneration),
                  onTrackingChanged: _syncTracking,
                )
              : const SizedBox.shrink(),
          _readyTabs.contains(3)
              ? ProfileScreen(onOnlineChanged: _syncTracking)
              : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: _FitNav(
        index: _index,
        onSelected: _selectTab,
      ),
    );
  }
}

class _FitNav extends StatelessWidget {
  const _FitNav({required this.index, required this.onSelected});

  final int index;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.home_rounded, 'Home'),
      (Icons.map_rounded, 'Map'),
      (Icons.route_rounded, 'Routes'),
      (Icons.person_rounded, 'Profile'),
    ];

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppTheme.line)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => onSelected(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(items[i].$1,
                            size: 20,
                            color: index == i ? AppTheme.brand : AppTheme.gray),
                        const SizedBox(height: 4),
                        Text(
                          items[i].$2,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight:
                                index == i ? FontWeight.w700 : FontWeight.w500,
                            color: index == i ? AppTheme.brand : AppTheme.gray,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
