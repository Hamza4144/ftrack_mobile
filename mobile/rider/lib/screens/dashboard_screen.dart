import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/delivery_route.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/rider_api.dart';
import '../theme/app_theme.dart';
import '../widgets/action_notice.dart';
import '../widgets/rider_avatar.dart';
import '../widgets/route_stops_brief.dart';
import 'route_map_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.onOpenMap,
    required this.onOpenOrders,
    required this.onOpenProfile,
    required this.onTrackingChanged,
  });

  final VoidCallback onOpenMap;
  final Future<void> Function(DeliveryRoutePlan route) onOpenOrders;
  final VoidCallback onOpenProfile;
  final Future<void> Function() onTrackingChanged;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _loading = true;
  bool _loaded = false;
  String? _error;
  String? _notice;
  int _active = 0;
  int _delivered = 0;
  List<DeliveryRoutePlan> _pendingRoutes = [];
  List<DeliveryRoutePlan> _activeRoutes = [];
  List<DeliveryRoutePlan> _completedRoutes = [];
  int? _acceptingRouteId;
  int? _progressRouteId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  DeliveryRoutePlan? get _featured {
    if (_activeRoutes.isNotEmpty) {
      return _activeRoutes.first;
    }
    if (_pendingRoutes.isNotEmpty) {
      return _pendingRoutes.first;
    }
    if (_completedRoutes.isNotEmpty) {
      return _completedRoutes.first;
    }
    return null;
  }

  void _replaceRoute(DeliveryRoutePlan route) {
    List<DeliveryRoutePlan> without(List<DeliveryRoutePlan> items) {
      return items.where((item) => item.id != route.id).toList();
    }

    setState(() {
      _pendingRoutes = without(_pendingRoutes);
      _activeRoutes = without(_activeRoutes);
      _completedRoutes = without(_completedRoutes);
      if (!route.isToday) {
        return;
      }
      if (route.completed) {
        _completedRoutes = [route, ..._completedRoutes];
      } else if (route.accepted) {
        _activeRoutes = [route, ..._activeRoutes];
      } else {
        _pendingRoutes = [route, ..._pendingRoutes];
      }
    });
  }

  Future<void> _load() async {
    if (!_loaded) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final auth = context.read<AuthService>();
      final data = await RiderApi(auth.api).dashboard();
      auth.updateRider(data.rider);
      setState(() {
        _active = data.activeJobs;
        _delivered = data.deliveredJobs;
        _pendingRoutes =
            data.pendingRoutes.where((route) => route.isToday).toList();
        _activeRoutes =
            data.activeRoutes.where((route) => route.isToday).toList();
        _completedRoutes =
            data.completedRoutes.where((route) => route.isToday).toList();
        _error = null;
        _loaded = true;
      });
      unawaited(_refreshRoadDistances());
    } on ApiException catch (error) {
      setState(() => _error = error.message);
    } catch (_) {
      setState(() => _error = 'Failed to load dashboard.');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _refreshRoadDistances() async {
    final routes = [
      ..._pendingRoutes,
      ..._activeRoutes,
      ..._completedRoutes,
    ];
    for (final route in routes) {
      try {
        final next = await route.withRoadDistance();
        if (!mounted) {
          return;
        }
        setState(() {
          _pendingRoutes = _swapRoute(_pendingRoutes, next);
          _activeRoutes = _swapRoute(_activeRoutes, next);
          _completedRoutes = _swapRoute(_completedRoutes, next);
        });
      } catch (_) {
        // Keep the miles already shown from the stop coordinates.
      }
    }
  }

  List<DeliveryRoutePlan> _swapRoute(
      List<DeliveryRoutePlan> routes, DeliveryRoutePlan next) {
    return [
      for (final route in routes)
        if (route.id == next.id) next else route,
    ];
  }

  Future<void> _acceptRoute(DeliveryRoutePlan route) async {
    setState(() => _acceptingRouteId = route.id);
    try {
      final result =
          await RiderApi(context.read<AuthService>().api).acceptRoute(route.id);
      if (!mounted) {
        return;
      }
      _replaceRoute(result.route);
      setState(() => _notice = result.message);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.message)));
      await _load();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) {
        setState(() => _acceptingRouteId = null);
      }
    }
  }

  Future<void> _progress(DeliveryRoutePlan route, {required bool start}) async {
    setState(() => _progressRouteId = route.id);
    try {
      final auth = context.read<AuthService>();
      final api = RiderApi(auth.api);
      final result = start
          ? await api.startRoute(route.id)
          : await api.completeRoute(route.id);
      auth.updateRider(result.rider);
      await widget.onTrackingChanged();
      if (!mounted) {
        return;
      }
      _replaceRoute(result.route);
      setState(() => _notice = result.message);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.message)));
      await _load();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) {
        setState(() => _progressRouteId = null);
      }
    }
  }

  Future<void> _openOrders(DeliveryRoutePlan route) async {
    await widget.onOpenOrders(route);
    if (mounted) {
      await _load();
    }
  }

  Future<void> _openRoute(DeliveryRoutePlan route) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => RouteMapScreen(routePlan: route)),
    );
    if (mounted) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final rider = auth.rider;
    final online = rider?.isOnline == true;
    final featured = _featured;
    final otherRoutes = [
      ..._pendingRoutes.where((route) => route.id != featured?.id),
      ..._activeRoutes.where((route) => route.id != featured?.id),
      ..._completedRoutes.where((route) => route.id != featured?.id),
    ];
    final riderName = rider == null || rider.name.trim().isEmpty
        ? 'Rider'
        : rider.name.trim();
    final today = DateTime.now();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Row(
          children: [
            const RiderAvatar(radius: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(riderName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink)),
                  Text(
                    online ? 'Online (GPS Active)' : 'Offline (GPS Paused)',
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: online ? AppTheme.success : AppTheme.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: widget.onOpenProfile,
            icon: const Icon(Icons.manage_accounts_outlined),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? ListView(children: const [
                SizedBox(height: 160),
                Center(child: CircularProgressIndicator())
              ])
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(_error!,
                          style: const TextStyle(color: Colors.red)),
                    ),
                  if (_notice != null) ActionNotice(message: _notice!),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF252525), Color(0xFF1A1A1A)],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text("TODAY'S SCHEDULE",
                            style: TextStyle(
                                color: Color(0xFFA0A0A0),
                                fontSize: 12,
                                fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        const Text('Assigned Heavy Route',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800)),
                        const SizedBox(height: 12),
                        Text(
                          '${months[today.month - 1]} ${today.day}, ${today.year}   ·   $_active active   ·   $_delivered delivered',
                          style: const TextStyle(
                              color: Color(0xFFE5E7EB), fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (featured != null)
                    _FeaturedRoute(
                      route: featured,
                      accepting: _acceptingRouteId == featured.id,
                      onAccept: featured.accepted
                          ? null
                          : () => _acceptRoute(featured),
                      onStart: featured.accepted &&
                              !featured.started &&
                              !featured.completed
                          ? () => _progress(featured, start: true)
                          : null,
                      onEnd: featured.canEnd
                          ? () => _progress(featured, start: false)
                          : null,
                      busy: _progressRouteId == featured.id,
                      onMap: widget.onOpenMap,
                      onOrders: () => _openOrders(featured),
                    )
                  else
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('No route is assigned for today.'),
                      ),
                    ),
                  for (final route in otherRoutes) ...[
                    const SizedBox(height: 12),
                    _FeaturedRoute(
                      route: route,
                      accepting: _acceptingRouteId == route.id,
                      onAccept:
                          route.accepted ? null : () => _acceptRoute(route),
                      onStart:
                          route.accepted && !route.started && !route.completed
                              ? () => _progress(route, start: true)
                              : null,
                      onEnd: route.canEnd
                          ? () => _progress(route, start: false)
                          : null,
                      busy: _progressRouteId == route.id,
                      onMap: () => _openRoute(route),
                      onOrders: () => _openOrders(route),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class _FeaturedRoute extends StatelessWidget {
  const _FeaturedRoute({
    required this.route,
    required this.accepting,
    required this.onMap,
    required this.onOrders,
    this.onAccept,
    this.onStart,
    this.onEnd,
    this.busy = false,
  });

  final DeliveryRoutePlan route;
  final bool accepting;
  final VoidCallback onMap;
  final VoidCallback onOrders;
  final VoidCallback? onAccept;
  final VoidCallback? onStart;
  final VoidCallback? onEnd;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final pending = onAccept != null;
    final statusLabel = route.completed
        ? 'Completed'
        : route.started
            ? 'In progress'
            : pending
                ? 'New route'
                : 'Route accepted';
    final statusColor = route.completed
        ? AppTheme.gray
        : route.started
            ? AppTheme.brand
            : pending
                ? AppTheme.brand
                : AppTheme.success;
    final statusBackground = route.completed
        ? const Color(0xFFF3F4F6)
        : route.started
            ? AppTheme.brandSoft
            : pending
                ? AppTheme.brandSoft
                : AppTheme.successSoft;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: const Border(
            left: BorderSide(color: AppTheme.brand, width: 4),
            top: BorderSide(color: AppTheme.line),
            right: BorderSide(color: AppTheme.line),
            bottom: BorderSide(color: AppTheme.line)),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Badge(
                      label: statusLabel,
                      color: statusColor,
                      background: statusBackground,
                    ),
                    const SizedBox(height: 6),
                    Text(route.code,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800)),
                    Text(
                      route.originAddress ?? '${route.stopCount} stops',
                      style:
                          const TextStyle(fontSize: 12, color: AppTheme.gray),
                    ),
                  ],
                ),
              ),
              Text('${route.stopCount} orders',
                  style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.brand)),
            ],
          ),
          RouteStopsBrief(stops: route.stops),
          const SizedBox(height: 16),
          if (pending)
            FilledButton(
              onPressed: accepting ? null : onAccept,
              child: Text(accepting ? 'Accepting…' : 'Accept route'),
            ),
          if (onStart != null) ...[
            if (pending) const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: busy ? null : onStart,
              icon: const Icon(Icons.play_arrow, size: 18),
              label: Text(busy ? 'Starting…' : 'Start route'),
            ),
          ],
          if (route.started && !route.completed) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.ink),
              onPressed: busy || onEnd == null ? null : onEnd,
              icon: const Icon(Icons.stop, size: 18),
              label: Text(busy ? 'Ending…' : 'End route'),
            ),
            if (onEnd == null)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Deliver or report every stop, then end the route.',
                  style: TextStyle(fontSize: 11, color: AppTheme.gray),
                ),
              ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onMap,
                  icon: const Icon(Icons.map_outlined, size: 16),
                  label:
                      const Text('Route Map', style: TextStyle(fontSize: 12)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: onOrders,
                  child:
                      const Text('View Orders', style: TextStyle(fontSize: 12)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(
      {required this.label, required this.color, required this.background});

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
          color: background, borderRadius: BorderRadius.circular(999)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(label.toUpperCase(),
            style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4)),
      ),
    );
  }
}
