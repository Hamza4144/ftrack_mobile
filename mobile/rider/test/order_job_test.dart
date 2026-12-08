import 'package:flutter_test/flutter_test.dart';
import 'package:ftrack_rider/models/order_job.dart';

void main() {
  test('item price includes delivery and the total adds only extra on top', () {
    final job = OrderJob.fromJson({
      'id': 26,
      'payment_type': 'Paid',
      'extra_charge': '10.00',
      'comment': 'Left with neighbour',
      'signature_image': 'sig.png',
      'items': [
        {
          'id': 1,
          'name': 'King Ottoman',
          'item': 'Ottoman Bed Only',
          'quantity': 1,
          'price': '55.00',
          'delivery_charges': '55.00',
        },
      ],
    });

    expect(job.items.single.lineTotal, 110);
    expect(job.itemsTotal, 110);
    expect(job.extraCharge, 10);
    expect(job.grandTotal, 120);
    expect(formatMoney(job.items.single.lineTotal), '£110.00');
    expect(job.comment, 'Left with neighbour');
    expect(job.signatureImage, 'sig.png');
    expect(job.isPrepaid, isTrue);
    expect(job.paymentBadge, 'Prepaid');
    expect(job.productLabel, 'King Ottoman');
  });

  test('the shop phone stays available beside the customer phone', () {
    final job = OrderJob.fromJson({
      'id': 4,
      'cell_no': '07111111111',
      'restaurant': {
        'id': 2,
        'name': 'Alpha Beds',
        'cell_no': '07123 456789',
      },
    });

    expect(job.cellNo, '07111111111');
    expect(job.restaurantName, 'Alpha Beds');
    expect(job.restaurantCell, '07123 456789');
  });

  test('cash and cod orders are collected in cash', () {
    final cash = OrderJob.fromJson({
      'id': 8,
      'payment_type': 'Cash On Delivery',
      'customer_name': 'Usman Khalid',
      'items': [
        {
          'id': 2,
          'name': 'King Plush Bed',
          'price': '100.00',
          'delivery_charges': '0'
        },
      ],
    });
    final cod = OrderJob.fromJson({'id': 9, 'payment_type': 'cod'});

    expect(cash.isCashOnDelivery, isTrue);
    expect(cash.paymentDetail, 'Collect £100.00 in cash');
    expect(cash.productLabel, 'King Plush Bed');
    expect(cod.isCashOnDelivery, isTrue);
    expect(cod.isPrepaid, isFalse);
  });

  test('a not delivered order keeps its comment and proof photos', () {
    final job = OrderJob.fromJson({
      'id': 14,
      'status_order_id': 4,
      'failure_reason': 'Customer Unavailable',
      'comment': 'Gate locked, called twice.',
      'proof_images': ['gate.jpg', 'street.jpg'],
    });

    expect(job.isNotDelivered, isTrue);
    expect(job.isClosed, isTrue);
    expect(job.isDelivered, isFalse);
    expect(job.proofImages, ['gate.jpg', 'street.jpg']);
    expect(
      job.actionSummary,
      'Not delivered. Customer Unavailable · Gate locked, called twice.',
    );
  });
}
