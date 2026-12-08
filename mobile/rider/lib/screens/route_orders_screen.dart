import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/delivery_route.dart';
import '../models/order_job.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/rider_api.dart';
import '../theme/app_theme.dart';
import '../widgets/action_notice.dart';
import '../widgets/order_job_card.dart';
import 'job_detail_screen.dart';

class RouteOrdersScreen extends StatefulWidget {
  const RouteOrdersScreen(
      {super.key, required this.routeId, required this.onTrackingChanged});

  final int routeId;
  final Future<void> Function() onTrackingChanged;

  @override
  State<RouteOrdersScreen> createState() => _RouteOrdersScreenState();
}

class _RouteOrdersScreenState extends State<RouteOrdersScreen> {
  bool _loading = true;
  bool _loaded = false;
  bool _busy = false;
  String? _error;
  String? _notice;
  bool _noticeWarning = false;
  DeliveryRoutePlan? _route;
  List<OrderJob> _jobs = [];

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
      final api = RiderApi(context.read<AuthService>().api);
      final route = await api.route(widget.routeId);
      final jobs = await api.routeOrders(widget.routeId);
      if (mounted) {
        setState(() {
          _route = route;
          _jobs = jobs;
          _error = null;
          _loaded = true;
        });
        unawaited(_loadLegs(route.id));
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load this route.');
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadLegs(int routeId) async {
    final route = _route;
    if (route == null || route.id != routeId) {
      return;
    }
    try {
      final next = await route.withRoadDistance();
      if (!mounted || _route?.id != routeId) {
        return;
      }
      setState(() => _route = next);
    } catch (_) {
      // The order list keeps the straight-line miles already shown.
    }
  }

  String? _legLabel(int orderId) {
    final stops = _route?.stops ?? const <RouteStop>[];
    for (final stop in stops) {
      final label = stop.fromPreviousDrop;
      if (stop.orderId == orderId && label != null) {
        return '$label from previous drop';
      }
    }
    return null;
  }

  int? get _nextJobId {
    for (final job in _jobs) {
      if (!job.isClosed) {
        return job.id;
      }
    }
    return null;
  }

  Future<void> _openJob(int orderId) async {
    final updated = await openJobDetail(context, orderId);
    if (!mounted) {
      return;
    }
    if (updated != null) {
      setState(() {
        _notice = updated.actionSummary;
        _noticeWarning = updated.isNotDelivered;
        _jobs = [
          for (final job in _jobs)
            if (job.id == updated.id) updated else job,
        ];
        final route = _route;
        if (route != null) {
          _route = route.replacingStop(
            updated.id,
            updated.isDelivered
                ? 'delivered'
                : updated.isNotDelivered
                    ? 'not_delivered'
                    : 'open',
          );
        }
      });
    }
    if (mounted) {
      await _load();
    }
  }

  Future<void> _progress({required bool start}) async {
    final route = _route;
    if (route == null) {
      return;
    }
    setState(() => _busy = true);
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
      setState(() {
        _route = result.route;
        _notice = result.message;
        _noticeWarning = false;
      });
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
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final route = _route;

    return Scaffold(
      appBar: AppBar(title: Text(route?.code ?? 'Route orders')),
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
                  if (_notice != null)
                    ActionNotice(message: _notice!, warning: _noticeWarning),
                  if (route != null)
                    _ProgressActions(
                        route: route, busy: _busy, onProgress: _progress),
                  if (_error == null && _jobs.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('This route has no orders.'),
                      ),
                    ),
                  for (var i = 0; i < _jobs.length; i++)
                    OrderJobCard(
                      job: _jobs[i],
                      highlighted: _jobs[i].id == _nextJobId,
                      stopLabel:
                          'Stop ${i + 1} · ${_jobs[i].isCashOnDelivery ? 'COD' : 'Prepaid'}',
                      legLabel: _legLabel(_jobs[i].id),
                      onTap: () => _openJob(_jobs[i].id),
                    ),
                ],
              ),
      ),
    );
  }
}

class _ProgressActions extends StatelessWidget {
  const _ProgressActions(
      {required this.route, required this.busy, required this.onProgress});

  final DeliveryRoutePlan route;
  final bool busy;
  final Future<void> Function({required bool start}) onProgress;

  @override
  Widget build(BuildContext context) {
    if (route.completed) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Text('This route is complete.',
            style:
                TextStyle(fontWeight: FontWeight.w700, color: AppTheme.gray)),
      );
    }
    if (!route.accepted) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Text('Accept this route from Home before starting it.',
            style: TextStyle(color: AppTheme.gray)),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!route.started)
            FilledButton.icon(
              onPressed: busy ? null : () => onProgress(start: true),
              icon: const Icon(Icons.play_arrow),
              label: Text(busy ? 'Starting…' : 'Start route'),
            ),
          if (route.started) ...[
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.ink),
              onPressed:
                  busy || !route.canEnd ? null : () => onProgress(start: false),
              icon: const Icon(Icons.stop),
              label: Text(busy ? 'Ending…' : 'End route'),
            ),
            if (!route.canEnd)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Deliver or report every stop, then end the route.',
                  style: TextStyle(fontSize: 12, color: AppTheme.gray),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
