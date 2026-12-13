import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/delivery_route.dart';
import '../services/auth_service.dart';
import '../services/rider_api.dart';
import '../theme/app_theme.dart';
import 'route_map_screen.dart';

class MapTabScreen extends StatefulWidget {
  const MapTabScreen({super.key});

  @override
  State<MapTabScreen> createState() => _MapTabScreenState();
}

class _MapTabScreenState extends State<MapTabScreen> {
  bool _loading = true;
  String? _error;
  DeliveryRoutePlan? _route;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await RiderApi(context.read<AuthService>().api).dashboard();
      final routes = [
        ...data.activeRoutes,
        ...data.pendingRoutes,
        ...data.completedRoutes,
      ];
      if (!mounted) {
        return;
      }
      setState(() {
        _route = routes.isEmpty ? null : routes.first;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _route = null;
          _error = 'Could not load the route map.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final route = _route;
    if (route == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Route Map')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.map_outlined, size: 42, color: AppTheme.muted),
                const SizedBox(height: 12),
                Text(
                  _error ?? 'No delivery route is assigned yet.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.gray),
                ),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: _load, child: const Text('Refresh')),
              ],
            ),
          ),
        ),
      );
    }

    return RouteMapScreen(key: ValueKey(route.id), routePlan: route);
  }
}
