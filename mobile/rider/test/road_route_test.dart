import 'package:flutter_test/flutter_test.dart';
import 'package:ftrack_rider/services/road_route.dart';

void main() {
  test('shortest driving path keeps the stop order and the shorter road', () {
    final points = shortestDrivingPath({
      'code': 'Ok',
      'routes': [
        {
          'distance': 4200,
          'geometry': {
            'coordinates': [
              [74.14, 32.18],
              [74.16, 32.17],
              [74.18, 32.173],
            ],
          },
        },
        {
          'distance': 3100,
          'geometry': {
            'coordinates': [
              [74.14, 32.18],
              [74.15, 32.175],
              [74.18, 32.173],
            ],
          },
        },
      ],
    });

    expect(points, isNotNull);
    expect(points, hasLength(3));
    expect(points!.first.latitude, 32.18);
    expect(points.first.longitude, 74.14);
    expect(points[1].latitude, 32.175);
    expect(points.last.longitude, 74.18);
  });

  test('driving legs keep the distance and time for each drop', () {
    final legs = drivingLegMeasurements({
      'code': 'Ok',
      'routes': [
        {
          'distance': 4200,
          'legs': [
            {'distance': 4200, 'duration': 540},
          ],
        },
      ],
    });

    expect(legs, isNotNull);
    expect(legs!.single.meters, 4200);
    expect(legs.single.seconds, 540);
  });

  test('a failed road lookup leaves the straight line in place', () {
    expect(shortestDrivingPath({'code': 'NoRoute', 'routes': []}), isNull);
    expect(shortestDrivingPath(null), isNull);
  });
}
