import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/delivery_route.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/rider_api.dart';
import '../theme/app_theme.dart';
import '../widgets/route_stops_brief.dart';
import 'route_map_screen.dart';
import 'route_orders_screen.dart';

class RoutesScreen extends StatefulWidget {
  const RoutesScreen({super.key, required this.onTrackingChanged});

  final Future<void> Function() onTrackingChanged;

  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends State<RoutesScreen> {
  bool _loading = true;
  bool _loaded = false;
  String? _error;
  List<DeliveryRoutePlan> _routes = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!_loaded) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final routes = await RiderApi(context.read<AuthService>().api).routes();
      if (mounted) {
        setState(() {
          _routes = routes;
          _error = null;
          _loaded = true;
        });
        unawaited(_loadLegs(routes));
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load routes.');
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadLegs(List<DeliveryRoutePlan> routes) async {
    if (!mounted || routes.isEmpty) {
      return;
    }
    await Future.wait(routes.map((route) async {
      try {
        final next = await route.withRoadDistance();
        if (!mounted) {
          return;
        }
        setState(() {
          _routes = [
            for (final current in _routes)
              if (current.id == route.id) next else current,
          ];
        });
      } catch (_) {
        // Keep the straight-line miles already shown on the order list.
      }
    }));
  }

  Future<void> _openOrders(DeliveryRoutePlan route) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => RouteOrdersScreen(
        routeId: route.id,
        onTrackingChanged: widget.onTrackingChanged,
      ),
    ));
    if (mounted) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Routes')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? ListView(children: const [
                SizedBox(height: 160),
                Center(child: CircularProgressIndicator()),
              ])
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(_error!,
                          style: const TextStyle(color: AppTheme.danger)),
                    ),
                  if (_error == null && _routes.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('No routes have been assigned yet.'),
                      ),
                    ),
                  for (final route in _routes) ...[
                    _RouteHistoryCard(
                      route: route,
                      onOrders: () => _openOrders(route),
                      onMap: () async {
                        await Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => RouteMapScreen(routePlan: route),
                        ));
                        if (mounted) {
                          await _load();
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
      ),
    );
  }
}

class _RouteHistoryCard extends StatelessWidget {
  const _RouteHistoryCard(
      {required this.route, required this.onOrders, required this.onMap});

  final DeliveryRoutePlan route;
  final VoidCallback onOrders;
  final VoidCallback onMap;

  @override
  Widget build(BuildContext context) {
    final label = route.completed
        ? 'Completed'
        : route.started
            ? 'In progress'
            : route.accepted
                ? 'Accepted'
                : 'New route';
    final color = route.completed
        ? AppTheme.gray
        : route.started
            ? AppTheme.brand
            : route.accepted
                ? AppTheme.success
                : AppTheme.brand;
    final date = route.serviceDate;
    final dateLabel =
        date == null ? 'No date' : '${date.day}/${date.month}/${date.year}';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(route.code,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800)),
                ),
                Text(label,
                    style: TextStyle(
                        color: color,
                        fontSize: 12,
                        fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 4),
            Text('$dateLabel · ${route.stopCount} orders',
                style: const TextStyle(fontSize: 12, color: AppTheme.gray)),
            RouteStopsBrief(stops: route.stops),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                      onPressed: onMap, child: const Text('Map')),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                      onPressed: onOrders, child: const Text('View Orders')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
