import 'dart:convert';

import 'package:http/http.dart' as http;

class DrivingPoint {
  const DrivingPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;
}

class DrivingLeg {
  const DrivingLeg({required this.meters, required this.seconds});

  final int meters;
  final int seconds;
}

String drivingLegsUrl(List<DrivingPoint> points) {
  final path =
      points.map((point) => '${point.longitude},${point.latitude}').join(';');
  return 'https://router.project-osrm.org/route/v1/driving/$path?overview=false&alternatives=true';
}

String drivingRouteUrl(List<DrivingPoint> points) {
  final path = points.map((point) => '${point.longitude},${point.latitude}').join(';');
  return 'https://router.project-osrm.org/route/v1/driving/$path?overview=full&geometries=geojson&alternatives=true';
}

/// The shortest driving path through [body], in visit order.
///
/// Returns null when the router has no road path, so the caller can keep a
/// straight line between the stops.
List<DrivingLeg>? drivingLegMeasurements(Object? body) {
  final route = _shortestRoute(body);
  final legs = route?['legs'];
  if (legs is! List || legs.isEmpty) {
    return null;
  }

  final measurements = <DrivingLeg>[];
  for (final leg in legs) {
    if (leg is! Map) {
      return null;
    }
    final distance = leg['distance'];
    final duration = leg['duration'];
    if (distance is! num || duration is! num) {
      return null;
    }
    measurements.add(DrivingLeg(
      meters: distance.round(),
      seconds: duration.round(),
    ));
  }

  return measurements;
}

Future<List<DrivingLeg>?> fetchDrivingLegs(List<DrivingPoint> points) async {
  if (points.length < 2) {
    return null;
  }

  try {
    final response = await http
        .get(Uri.parse(drivingLegsUrl(points)))
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      return null;
    }

    return drivingLegMeasurements(jsonDecode(response.body));
  } catch (_) {
    return null;
  }
}

Map<dynamic, dynamic>? _shortestRoute(Object? body) {
  if (body is! Map || body['code'] != 'Ok') {
    return null;
  }
  final routes = body['routes'];
  if (routes is! List || routes.isEmpty) {
    return null;
  }

  Map<dynamic, dynamic>? best;
  num? bestDistance;
  for (final route in routes) {
    if (route is! Map) {
      continue;
    }
    final distance = route['distance'];
    if (distance is! num) {
      continue;
    }
    if (bestDistance == null || distance < bestDistance) {
      best = route;
      bestDistance = distance;
    }
  }

  return best;
}

List<DrivingPoint>? shortestDrivingPath(Object? body) {
  if (body is! Map) {
    return null;
  }
  if (body['code'] != 'Ok') {
    return null;
  }

  final routes = body['routes'];
  if (routes is! List || routes.isEmpty) {
    return null;
  }

  final best = _shortestRoute(body);
  final geometry = best?['geometry'];
  if (geometry is! Map) {
    return null;
  }
  final pairs = geometry['coordinates'];
  if (pairs is! List || pairs.length < 2) {
    return null;
  }

  final points = <DrivingPoint>[];
  for (final pair in pairs) {
    if (pair is! List || pair.length < 2) {
      return null;
    }
    final longitude = pair[0];
    final latitude = pair[1];
    if (longitude is! num || latitude is! num) {
      return null;
    }
    points.add(DrivingPoint(latitude.toDouble(), longitude.toDouble()));
  }

  return points;
}
