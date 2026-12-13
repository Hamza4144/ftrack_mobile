import 'dart:math' as math;

import '../services/road_route.dart';

class RouteStop {
  RouteStop({
    required this.position,
    required this.orderId,
    required this.customerName,
    required this.address,
    required this.lat,
    required this.lng,
    required this.status,
    this.paymentType,
    this.distanceFromPreviousMeters,
    this.durationFromPreviousSeconds,
  });

  final int position;
  final int orderId;
  final String customerName;
  final String address;
  final double? lat;
  final double? lng;
  final String status;
  final String? paymentType;
  final int? distanceFromPreviousMeters;
  final int? durationFromPreviousSeconds;

  String? get fromPreviousDrop => fromPreviousDropLabel(
        distanceFromPreviousMeters,
        durationFromPreviousSeconds,
      );

  bool get delivered => status == 'delivered';

  bool get isNotDelivered => status == 'not_delivered';

  bool get isOpen => !delivered && !isNotDelivered;

  String get statusLabel {
    if (delivered) {
      return 'Delivered';
    }
    if (isNotDelivered) {
      return 'Not delivered';
    }
    return 'Open';
  }

  String get paymentLabel {
    final type = (paymentType ?? '').toLowerCase().trim();
    if (type.isEmpty) {
      return '';
    }
    if (type == 'cash on delivery' || type == 'cash' || type == 'cod') {
      return 'COD';
    }
    return 'Prepaid';
  }

  RouteStop copyWith({String? status}) {
    return RouteStop(
      position: position,
      orderId: orderId,
      customerName: customerName,
      address: address,
      lat: lat,
      lng: lng,
      status: status ?? this.status,
      paymentType: paymentType,
      distanceFromPreviousMeters: distanceFromPreviousMeters,
      durationFromPreviousSeconds: durationFromPreviousSeconds,
    );
  }

  RouteStop withLeg(DropLeg leg) {
    if (leg.meters == null || leg.seconds == null) {
      return this;
    }

    return RouteStop(
      position: position,
      orderId: orderId,
      customerName: customerName,
      address: address,
      lat: lat,
      lng: lng,
      status: status,
      paymentType: paymentType,
      distanceFromPreviousMeters: leg.meters,
      durationFromPreviousSeconds: leg.seconds,
    );
  }

  factory RouteStop.fromJson(Map<String, dynamic> json) {
    final rawStatus = json['status'] as String?;
    final status = rawStatus == 'delivered' ||
            rawStatus == 'not_delivered' ||
            rawStatus == 'open'
        ? rawStatus!
        : (json['delivered'] == true ? 'delivered' : 'open');

    return RouteStop(
      position: json['position'] as int? ?? 0,
      orderId: json['order_id'] as int? ?? 0,
      customerName: json['customer_name'] as String? ?? 'Customer',
      address: json['address'] as String? ?? '',
      lat: _asDouble(json['lat']),
      lng: _asDouble(json['lng']),
      status: status,
      paymentType: json['payment_type'] as String?,
      distanceFromPreviousMeters: _asInt(json['distance_from_previous_meters']),
      durationFromPreviousSeconds:
          _asInt(json['duration_from_previous_seconds']),
    );
  }
}

class DropLeg {
  const DropLeg({required this.orderId, this.meters, this.seconds});

  final int orderId;
  final int? meters;
  final int? seconds;

  factory DropLeg.fromJson(Map<String, dynamic> json) {
    return DropLeg(
      orderId: json['order_id'] as int? ?? 0,
      meters: _asInt(json['distance_meters']),
      seconds: _asInt(json['duration_seconds']),
    );
  }
}

class DeliveryRoutePlan {
  DeliveryRoutePlan({
    required this.id,
    required this.anchor,
    required this.accepted,
    required this.started,
    required this.completed,
    required this.serviceDate,
    required this.stopCount,
    required this.openStopCount,
    required this.originAddress,
    required this.originLat,
    required this.originLng,
    required this.stops,
  });

  final int id;
  final String anchor;
  final bool accepted;
  final bool started;
  final bool completed;
  final DateTime? serviceDate;
  final int stopCount;
  final int openStopCount;
  final String? originAddress;
  final double? originLat;
  final double? originLng;
  final List<RouteStop> stops;

  bool get endsAtDepot => anchor == 'end';

  String get code {
    final year = DateTime.now().year;
    return '#RT-$year-${id.toString().padLeft(4, '0')}';
  }

  bool get isToday => isSameCalendarDay(serviceDate, DateTime.now());

  /// Delivery day from the API (`Y-m-d`), not the phone clock in UTC.
  /// iOS parses a date-only string as UTC midnight, so a UK/US iPhone
  /// would treat today's Pakistan route as yesterday and hide it.
  static bool isSameCalendarDay(DateTime? date, DateTime now) {
    if (date == null) {
      return false;
    }
    return date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
  }

  static DateTime? parseServiceDate(String? raw) {
    if (raw == null) {
      return null;
    }
    final value = raw.trim();
    if (value.isEmpty) {
      return null;
    }
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(value);
    if (match != null) {
      return DateTime(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
      );
    }
    return DateTime.tryParse(value)?.toLocal();
  }

  bool get canEnd => started && !completed && openStopCount == 0;

  RouteStop? get activeStop {
    for (final stop in stops) {
      if (stop.isOpen) {
        return stop;
      }
    }

    return null;
  }

  DeliveryRoutePlan replacingStop(int orderId, String status) {
    var changed = false;
    final next = <RouteStop>[];
    for (final stop in stops) {
      if (stop.orderId == orderId && stop.status != status) {
        changed = true;
        next.add(stop.copyWith(status: status));
      } else {
        next.add(stop);
      }
    }
    if (!changed) {
      return this;
    }

    return DeliveryRoutePlan(
      id: id,
      anchor: anchor,
      accepted: accepted,
      started: started,
      completed: completed,
      serviceDate: serviceDate,
      stopCount: stopCount,
      openStopCount: next.where((stop) => stop.isOpen).length,
      originAddress: originAddress,
      originLat: originLat,
      originLng: originLng,
      stops: next,
    );
  }

  DeliveryRoutePlan applyingLegs(List<DropLeg> legs) {
    final byOrder = {for (final leg in legs) leg.orderId: leg};

    return DeliveryRoutePlan(
      id: id,
      anchor: anchor,
      accepted: accepted,
      started: started,
      completed: completed,
      serviceDate: serviceDate,
      stopCount: stopCount,
      openStopCount: openStopCount,
      originAddress: originAddress,
      originLat: originLat,
      originLng: originLng,
      stops: [
        for (final stop in stops)
          byOrder.containsKey(stop.orderId)
              ? stop.withLeg(byOrder[stop.orderId]!)
              : stop,
      ],
    );
  }

  factory DeliveryRoutePlan.fromJson(Map<String, dynamic> json) {
    final origin = json['origin'];
    final originMap = origin is Map<String, dynamic> ? origin : null;
    final stops = (json['stops'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(RouteStop.fromJson)
        .toList();

    return DeliveryRoutePlan(
      id: json['id'] as int? ?? 0,
      anchor: json['anchor'] as String? ?? 'start',
      accepted: json['accepted'] == true,
      started: json['started'] == true,
      completed: json['completed'] == true,
      serviceDate: parseServiceDate(json['service_date'] as String?),
      stopCount: json['stop_count'] as int? ?? stops.length,
      openStopCount: json['open_stop_count'] as int? ?? stops.length,
      originAddress: originMap?['address'] as String?,
      originLat: _asDouble(originMap?['lat']),
      originLng: _asDouble(originMap?['lng']),
      stops: stops,
    ).withStraightLegs();
  }

  /// Fills any missing drop-to-drop leg from the stop coordinates so the
  /// order list still shows a distance when the road service is unavailable.
  DeliveryRoutePlan withStraightLegs() {
    RouteStop? previous;
    final next = <RouteStop>[];
    for (final stop in stops) {
      final earlier = previous;
      if (earlier != null &&
          stop.distanceFromPreviousMeters == null &&
          earlier.lat != null &&
          earlier.lng != null &&
          stop.lat != null &&
          stop.lng != null) {
        final meters = straightMeters(
          earlier.lat!,
          earlier.lng!,
          stop.lat!,
          stop.lng!,
        );
        next.add(stop.withLeg(DropLeg(
          orderId: stop.orderId,
          meters: meters,
          seconds: driveSecondsFor(meters),
        )));
      } else {
        next.add(stop);
      }
      if (stop.lat != null && stop.lng != null) {
        previous = stop;
      } else {
        previous = null;
      }
    }

    return DeliveryRoutePlan(
      id: id,
      anchor: anchor,
      accepted: accepted,
      started: started,
      completed: completed,
      serviceDate: serviceDate,
      stopCount: stopCount,
      openStopCount: openStopCount,
      originAddress: originAddress,
      originLat: originLat,
      originLng: originLng,
      stops: next,
    );
  }

  Future<DeliveryRoutePlan> withRoadDistance() async {
    var updated = this;
    final segment = <RouteStop>[];

    Future<void> flush() async {
      if (segment.length < 2) {
        segment.clear();
        return;
      }
      final measurements = await fetchDrivingLegs([
        for (final stop in segment) DrivingPoint(stop.lat!, stop.lng!),
      ]);
      if (measurements != null && measurements.length == segment.length - 1) {
        updated = updated.applyingLegs([
          for (var index = 0; index < measurements.length; index++)
            DropLeg(
              orderId: segment[index + 1].orderId,
              meters: measurements[index].meters,
              seconds: measurements[index].seconds,
            ),
        ]);
      }
      segment.clear();
    }

    for (final stop in stops) {
      if (stop.lat == null || stop.lng == null) {
        await flush();
        continue;
      }
      segment.add(stop);
    }
    await flush();

    return updated;
  }
}

List<DeliveryRoutePlan> parseRouteList(dynamic raw) {
  final list = raw is Map<String, dynamic> ? raw['data'] : raw;
  if (list is! List) {
    return [];
  }

  return list
      .whereType<Map<String, dynamic>>()
      .map(DeliveryRoutePlan.fromJson)
      .toList();
}

double? _asDouble(dynamic value) {
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    return double.tryParse(value);
  }
  return null;
}

int? _asInt(dynamic value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.round();
  }
  if (value is String) {
    return int.tryParse(value);
  }
  return null;
}

String? fromPreviousDropLabel(int? meters, int? seconds) {
  if (meters == null || seconds == null || meters < 0 || seconds < 0) {
    return null;
  }

  return '${formatDropDistance(meters)} · ${formatDropDuration(seconds)}';
}

String formatDropDistance(int meters) {
  final miles = meters / 1609.344;
  if (miles < 0.1) {
    return '${miles.toStringAsFixed(2)} mi';
  }

  return '${miles.toStringAsFixed(1)} mi';
}

double _radians(double degrees) => degrees * math.pi / 180;

int straightMeters(double lat1, double lng1, double lat2, double lng2) {
  const earthMeters = 6371000.0;
  final latDelta = _radians(lat2 - lat1);
  final lngDelta = _radians(lng2 - lng1);
  final a = math.pow(math.sin(latDelta / 2), 2) +
      math.cos(_radians(lat1)) *
          math.cos(_radians(lat2)) *
          math.pow(math.sin(lngDelta / 2), 2);

  return (2 * earthMeters * math.asin(math.min(1, math.sqrt(a)))).round();
}

/// Rough driving time at 30 mph, used until a road route replaces it.
int driveSecondsFor(int meters) {
  final seconds = (meters / 13.4112).round();

  return seconds < 30 ? 30 : seconds;
}

String formatDropDuration(int seconds) {
  if (seconds < 30) {
    return 'Less than 1 min';
  }

  final minutes = (seconds / 60).round();
  if (minutes < 60) {
    return '$minutes min';
  }

  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (rest == 0) {
    return hours == 1 ? '1 hour' : '$hours hours';
  }

  return '$hours hr $rest min';
}
