import 'package:flutter_test/flutter_test.dart';
import 'package:ftrack_rider/models/delivery_route.dart';

void main() {
  test('route code and active stop follow the open stop', () {
    final route = DeliveryRoutePlan.fromJson({
      'id': 12,
      'anchor': 'start',
      'accepted': true,
      'stops': [
        {
          'position': 1,
          'order_id': 4,
          'customer_name': 'Done Customer',
          'address': 'Depot road',
          'delivered': true,
        },
        {
          'position': 2,
          'order_id': 5,
          'customer_name': 'Usman Khalid',
          'address': 'Gulberg III',
          'delivered': false,
        },
      ],
    });

    expect(route.code, '#RT-${DateTime.now().year}-0012');
    expect(route.activeStop?.position, 2);
    expect(route.activeStop?.customerName, 'Usman Khalid');
    expect(route.activeStop?.address, 'Gulberg III');
    expect(route.canEnd, isFalse);
  });

  test('a not delivered stop is closed and keeps its short payment label', () {
    final route = DeliveryRoutePlan.fromJson({
      'id': 4,
      'accepted': true,
      'started': true,
      'open_stop_count': 1,
      'stops': [
        {
          'position': 1,
          'order_id': 8,
          'customer_name': 'Locked Gate',
          'address': '4 Gate Road',
          'payment_type': 'Cash On Delivery',
          'status': 'not_delivered',
        },
        {
          'position': 2,
          'order_id': 9,
          'customer_name': 'Next Customer',
          'address': '9 High Street',
          'payment_type': 'Paid',
          'status': 'open',
        },
      ],
    });

    expect(route.stops.first.isNotDelivered, isTrue);
    expect(route.stops.first.paymentLabel, 'COD');
    expect(route.stops.first.statusLabel, 'Not delivered');
    expect(route.stops.last.paymentLabel, 'Prepaid');
    expect(route.activeStop?.customerName, 'Next Customer');

    final updated = route.replacingStop(9, 'delivered');
    expect(updated.activeStop, isNull);
    expect(updated.openStopCount, 0);
  });

  test('driving legs attach to the following drop and keep the stop status',
      () {
    final route = DeliveryRoutePlan.fromJson({
      'id': 7,
      'accepted': true,
      'started': true,
      'stops': [
        {
          'position': 1,
          'order_id': 11,
          'customer_name': 'First Drop',
          'address': '1 High Street',
        },
        {
          'position': 2,
          'order_id': 12,
          'customer_name': 'Second Drop',
          'address': '2 High Street',
          'status': 'open',
        },
      ],
    });

    final withLegs = route.applyingLegs(const [
      DropLeg(orderId: 11),
      DropLeg(orderId: 12, meters: 4200, seconds: 540),
    ]);

    expect(withLegs.stops.first.fromPreviousDrop, isNull);
    expect(withLegs.stops.last.fromPreviousDrop, '2.6 mi · 9 min');

    final closed = withLegs.replacingStop(12, 'delivered');
    expect(closed.stops.last.delivered, isTrue);
    expect(closed.stops.last.fromPreviousDrop, '2.6 mi · 9 min');
    expect(formatDropDistance(850), '0.5 mi');
    expect(formatDropDuration(20), 'Less than 1 min');
    expect(fromPreviousDropLabel(null, 60), isNull);
  });

  test('drops with coordinates show miles before a road route returns', () {
    final route = DeliveryRoutePlan.fromJson({
      'id': 9,
      'stops': [
        {
          'position': 1,
          'order_id': 21,
          'customer_name': 'First',
          'address': '1 Road',
          'lat': 51.5074,
          'lng': -0.1278,
        },
        {
          'position': 2,
          'order_id': 22,
          'customer_name': 'Second',
          'address': '2 Road',
          'lat': 51.515,
          'lng': -0.14,
        },
      ],
    });

    expect(route.stops.first.fromPreviousDrop, isNull);
    expect(route.stops.last.fromPreviousDrop, contains('mi'));
    expect(route.stops.last.fromPreviousDrop, contains('min'));

    final kept = route.applyingLegs(const [DropLeg(orderId: 22)]);
    expect(kept.stops.last.fromPreviousDrop, route.stops.last.fromPreviousDrop);
  });

  test('a route can end only after it is started and every stop is closed', () {
    final today = DateTime.now();
    final serviceDate =
        '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final route = DeliveryRoutePlan.fromJson({
      'id': 3,
      'accepted': true,
      'started': true,
      'completed': false,
      'service_date': serviceDate,
      'open_stop_count': 0,
      'stops': [
        {'position': 1, 'order_id': 9, 'delivered': true},
      ],
    });

    expect(route.isToday, isTrue);
    expect(route.canEnd, isTrue);
  });

  test('a date-only service day stays on that calendar day on every platform',
      () {
    final parsed = DeliveryRoutePlan.parseServiceDate('2026-12-14');
    expect(parsed, DateTime(2026, 12, 14));
    expect(parsed?.isUtc, isFalse);

    expect(
      DeliveryRoutePlan.parseServiceDate('2026-12-14T00:00:00.000000Z'),
      DateTime(2026, 12, 14),
    );
    expect(
      DeliveryRoutePlan.isSameCalendarDay(
        DeliveryRoutePlan.parseServiceDate('2026-12-14T00:00:00.000000Z'),
        DateTime(2026, 12, 14, 23, 30),
      ),
      isTrue,
    );
  });
}
