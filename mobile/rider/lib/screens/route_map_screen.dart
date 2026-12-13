import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../models/delivery_route.dart';
import '../models/order_job.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/location_tracker.dart';
import '../services/maps_platform.dart';
import '../services/rider_api.dart';
import '../services/road_route.dart';
import '../theme/app_theme.dart';
import '../widgets/stop_preview_sheet.dart';
import 'job_detail_screen.dart';

class RouteMapScreen extends StatefulWidget {
  const RouteMapScreen({super.key, required this.routePlan});

  final DeliveryRoutePlan routePlan;

  @override
  State<RouteMapScreen> createState() => _RouteMapScreenState();
}

class _RouteMapScreenState extends State<RouteMapScreen> {
  late DeliveryRoutePlan _route;
  OrderJob? _activeJob;
  GoogleMapController? _map;
  StreamSubscription<Position>? _watch;
  StreamSubscription<Position>? _shared;
  List<LatLng>? _roadPath;
  int _roadRequest = 0;
  double? _lat;
  double? _lng;
  bool _busy = false;
  bool _locating = true;
  bool _locationReady = false;
  bool _showMap = false;
  String? _locationNote;

  static const _fallback = LatLng(53.7279567, -1.6592771);
  static final _mapGestures = <Factory<OneSequenceGestureRecognizer>>{
    Factory<EagerGestureRecognizer>(() => EagerGestureRecognizer()),
  };

  @override
  void initState() {
    super.initState();
    _route = widget.routePlan;
    configureGoogleMapsPlatform();
    // Delay the native map one frame so the scaffold paints first. On iOS the
    // Maps SDK also needs GMSServices.provideAPIKey in AppDelegate first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      setState(() => _showMap = true);
      _loadRoadPath();
      _loadRoute();
      _watchLocation();
    });
  }

  Future<void> _loadRoute() async {
    try {
      final route = await RiderApi(context.read<AuthService>().api)
          .route(widget.routePlan.id);
      if (!mounted) {
        return;
      }
      setState(() => _route = route);
      await _loadActiveJob();
      await _loadRoadPath();
      await _fitRoute();
    } on ApiException {
      // Keep the route already opened from the home screen.
    }
  }

  List<LatLng> _routePoints() {
    final points = <LatLng>[];
    final depot = _route.originLat != null && _route.originLng != null
        ? LatLng(_route.originLat!, _route.originLng!)
        : null;

    if (depot != null && !_route.endsAtDepot) {
      points.add(depot);
    }
    for (final stop in _route.stops) {
      if (stop.lat == null || stop.lng == null) {
        continue;
      }
      points.add(LatLng(stop.lat!, stop.lng!));
    }
    if (depot != null && _route.endsAtDepot) {
      points.add(depot);
    }

    return points;
  }

  Future<void> _loadRoadPath() async {
    final stops = _routePoints();
    if (stops.length < 2) {
      if (mounted) {
        setState(() => _roadPath = null);
      }
      return;
    }

    final request = ++_roadRequest;
    try {
      final url = drivingRouteUrl(
        stops
            .map((point) => DrivingPoint(point.latitude, point.longitude))
            .toList(),
      );
      final response =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 8));
      if (!mounted || request != _roadRequest) {
        return;
      }
      final path = shortestDrivingPath(jsonDecode(response.body));
      if (path == null) {
        return;
      }
      final road =
          path.map((point) => LatLng(point.latitude, point.longitude)).toList();
      setState(() => _roadPath = road);
      await _moveTo(road);
    } catch (_) {
      // Keep the straight line between stops when the road lookup fails.
    }
  }

  Set<Marker> _markers() {
    final markers = <Marker>{};
    final depotLat = _route.originLat;
    final depotLng = _route.originLng;
    if (depotLat != null && depotLng != null) {
      markers.add(Marker(
        markerId: const MarkerId('depot'),
        position: LatLng(depotLat, depotLng),
        infoWindow: InfoWindow(
          title: _route.endsAtDepot ? 'End' : 'Start',
          snippet: _route.originAddress,
        ),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      ));
    }

    for (final stop in _route.stops) {
      if (stop.lat == null || stop.lng == null) {
        continue;
      }
      markers.add(Marker(
        markerId: MarkerId('stop-${stop.orderId}'),
        position: LatLng(stop.lat!, stop.lng!),
        infoWindow: InfoWindow(
          title: '${stop.position}. #${stop.orderId} ${stop.customerName}',
          snippet: stop.isOpen
              ? stop.address
              : '${stop.address} · ${stop.statusLabel}',
        ),
        icon: BitmapDescriptor.defaultMarkerWithHue(
          stop.delivered
              ? BitmapDescriptor.hueViolet
              : stop.isNotDelivered
                  ? BitmapDescriptor.hueOrange
                  : BitmapDescriptor.hueRed,
        ),
        onTap: () => _previewStop(stop),
      ));
    }

    return markers;
  }

  Set<Polyline> _polylines() {
    final road = _roadPath != null && _roadPath!.length > 1;
    final points = road ? _roadPath! : _routePoints();
    if (points.length < 2) {
      return const {};
    }

    return {
      Polyline(
        polylineId: const PolylineId('route'),
        points: points,
        color: const Color(0xFFE41B23),
        width: 5,
        patterns: [PatternItem.dash(18), PatternItem.gap(10)],
        geodesic: !road,
      ),
    };
  }

  List<LatLng> _visiblePoints({required bool includeRider}) {
    final points = List<LatLng>.of(_routePoints());
    final lat = _lat;
    final lng = _lng;
    if (includeRider && lat != null && lng != null) {
      points.add(LatLng(lat, lng));
    }
    return points;
  }

  Future<void> _moveTo(List<LatLng> points, {double singleZoom = 15}) async {
    final controller = _map;
    if (controller == null || points.isEmpty) {
      return;
    }
    if (points.length == 1) {
      await controller
          .animateCamera(CameraUpdate.newLatLngZoom(points.first, singleZoom));
      return;
    }

    var south = points.first.latitude;
    var north = south;
    var west = points.first.longitude;
    var east = west;
    for (final point in points.skip(1)) {
      south = math.min(south, point.latitude);
      north = math.max(north, point.latitude);
      west = math.min(west, point.longitude);
      east = math.max(east, point.longitude);
    }

    if ((north - south).abs() < 0.0002 && (east - west).abs() < 0.0002) {
      await controller.animateCamera(
          CameraUpdate.newLatLngZoom(LatLng(south, west), singleZoom));
      return;
    }

    final bounds = LatLngBounds(
      southwest: LatLng(south, west),
      northeast: LatLng(north, east),
    );
    try {
      await controller.animateCamera(CameraUpdate.newLatLngBounds(bounds, 64));
    } catch (_) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!mounted) {
        return;
      }
      try {
        await _map?.animateCamera(CameraUpdate.newLatLngBounds(bounds, 64));
      } catch (_) {}
    }
  }

  Future<void> _fitRoute() {
    final road = _roadPath;
    if (road != null && road.length > 1) {
      return _moveTo(road);
    }
    return _moveTo(_routePoints());
  }

  Future<void> _focusRider() async {
    final lat = _lat;
    final lng = _lng;
    final controller = _map;
    if (lat == null || lng == null || controller == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Your location is not available yet.')),
        );
      }
      return;
    }
    await controller
        .animateCamera(CameraUpdate.newLatLngZoom(LatLng(lat, lng), 16));
  }

  Future<void> _showWholeRoute() => _moveTo(_visiblePoints(includeRider: true));

  void _rememberPosition(Position position) {
    if (!mounted) {
      return;
    }
    _lat = position.latitude;
    _lng = position.longitude;
    unawaited(LocationTracker.publish(
        context.read<AuthService>(), position.latitude, position.longitude));
    if (!_locating && _locationNote == null) {
      return;
    }
    setState(() {
      _locating = false;
      _locationNote = null;
    });
  }

  @override
  void dispose() {
    _shared?.cancel();
    if (!LocationTracker.sharing) {
      _watch?.cancel();
    }
    super.dispose();
  }

  Future<void> _watchLocation() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        if (mounted) {
          setState(() {
            _locating = false;
            _locationNote = 'Turn on location to follow this route live.';
          });
        }
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _locating = false;
            _locationNote = 'Allow location so the map can follow you.';
          });
        }
        return;
      }

      if (!mounted) {
        return;
      }
      setState(() => _locationReady = true);
      final settings =
          LocationTracker.platformSettings(foregroundService: false);
      final latest = LocationTracker.latest;
      if (latest != null) {
        _rememberPosition(latest);
      } else {
        final current =
            await Geolocator.getCurrentPosition(locationSettings: settings)
                .timeout(const Duration(seconds: 12));
        if (!mounted) {
          return;
        }
        _rememberPosition(current);
      }

      _shared = LocationTracker.positions.listen(_rememberPosition);
      if (LocationTracker.sharing) {
        return;
      }

      _watch = Geolocator.getPositionStream(locationSettings: settings).listen(
        _rememberPosition,
        onError: (_) {
          if (!mounted || LocationTracker.sharing) {
            return;
          }
          setState(() {
            _locating = false;
            _locationNote ??=
                'Live location paused. The route stays on the map.';
          });
        },
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _locating = false;
          _locationNote =
              'Live location is unavailable. The route is still shown.';
        });
      }
    }
  }

  Future<void> _loadActiveJob() async {
    final stop = _route.activeStop;
    if (stop == null || stop.orderId <= 0) {
      if (mounted) {
        setState(() => _activeJob = null);
      }
      return;
    }
    try {
      final job =
          await RiderApi(context.read<AuthService>().api).job(stop.orderId);
      if (mounted) {
        setState(() => _activeJob = job);
      }
    } catch (_) {}
  }

  Future<void> _previewStop(RouteStop stop) async {
    if (!mounted) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StopPreviewSheet(
          stop: stop,
          onOpenOrder: () {
            Navigator.of(sheetContext).pop();
            _openStop(stop);
          },
        );
      },
    );
  }

  Future<void> _openStop(RouteStop stop) async {
    if (!mounted) {
      return;
    }
    if (stop.orderId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This stop is not linked to an order.')),
      );
      return;
    }
    final updated = await Navigator.of(context).push<OrderJob>(
      MaterialPageRoute(builder: (_) => JobDetailScreen(orderId: stop.orderId)),
    );
    if (!mounted) {
      return;
    }
    if (updated != null) {
      setState(() {
        _route = _route.replacingStop(
          updated.id,
          updated.isDelivered
              ? 'delivered'
              : updated.isNotDelivered
                  ? 'not_delivered'
                  : 'open',
        );
      });
    }
    await _loadRoute();
  }

  Future<void> _accept() async {
    setState(() => _busy = true);
    try {
      final result = await RiderApi(context.read<AuthService>().api)
          .acceptRoute(_route.id);
      if (!mounted) {
        return;
      }
      setState(() => _route = result.route);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.message)));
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
    final points = _routePoints();
    final target = points.isNotEmpty ? points.first : _fallback;
    final active = _route.activeStop;
    final job = _activeJob;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Route Map'),
        actions: [
          IconButton(
            tooltip: 'Whole route',
            onPressed: _showWholeRoute,
            icon: const Icon(Icons.zoom_out_map),
          ),
          IconButton(
            tooltip: 'My location',
            onPressed: _focusRider,
            icon: const Icon(Icons.my_location, color: AppTheme.brand),
          ),
        ],
      ),
      body: Stack(
        children: [
          if (_showMap)
            GoogleMap(
              initialCameraPosition: CameraPosition(target: target, zoom: 12),
              markers: _markers(),
              polylines: _polylines(),
              gestureRecognizers: _mapGestures,
              myLocationEnabled: _locationReady,
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
              zoomGesturesEnabled: true,
              scrollGesturesEnabled: true,
              rotateGesturesEnabled: true,
              tiltGesturesEnabled: false,
              mapToolbarEnabled: false,
              compassEnabled: true,
              padding: EdgeInsets.only(bottom: active == null ? 24 : 132),
              onMapCreated: (controller) {
                _map = controller;
                _fitRoute();
              },
            )
          else
            const ColoredBox(
              color: Color(0xFFF3F4F6),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (points.isEmpty && _lat == null)
            const Positioned.fill(
              child: ColoredBox(
                color: Color(0xCCFFFFFF),
                child: Center(
                    child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('This route has no map pins yet.',
                            textAlign: TextAlign.center))),
              ),
            ),
          if (_locating)
            const Positioned(
              top: 12,
              left: 12,
              child: DecoratedBox(
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.all(Radius.circular(20))),
                child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Text('Finding you…')),
              ),
            ),
          if (_locationNote != null)
            Positioned(
              left: 16,
              right: 16,
              top: 12,
              child: DecoratedBox(
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8)),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(_locationNote!,
                      style: const TextStyle(fontSize: 12)),
                ),
              ),
            ),
          if (!_route.accepted)
            Positioned(
              top: 12,
              right: 12,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _busy ? null : _accept,
                child: Text(_busy ? 'Accepting…' : 'Accept route'),
              ),
            ),
          if (active != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: Material(
                color: Colors.white,
                elevation: 8,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('ACTIVE STOP #${active.position}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.gray)),
                            const SizedBox(height: 2),
                            Text(active.customerName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            Text(
                              job == null
                                  ? active.address
                                  : '${job.productLabel} · ${job.paymentDetail}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 12,
                                  height: 1.3,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.brand),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(72, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => _openStop(active),
                        child: const Text('View'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
