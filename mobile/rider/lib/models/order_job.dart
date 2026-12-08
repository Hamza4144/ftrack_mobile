class OrderJob {
  const OrderJob({
    required this.id,
    this.referenceId,
    this.customerName,
    this.receiverName,
    this.cellNo,
    this.address,
    this.postCode,
    this.instruction,
    this.paymentType,
    this.orderDate,
    this.deliveryTime,
    this.statusOrderId,
    this.statusName,
    this.restaurantName,
    this.restaurantCell,
    this.acceptRejectStatus,
    this.lat,
    this.lng,
    this.extraCharge = 0,
    this.receivedAmount,
    this.comment,
    this.failureReason,
    this.signatureImage,
    this.personalImage,
    this.proofImages = const [],
    this.items = const [],
  });

  final int id;
  final String? referenceId;
  final String? customerName;
  final String? receiverName;
  final String? cellNo;
  final String? address;
  final String? postCode;
  final String? instruction;
  final String? paymentType;
  final String? orderDate;
  final String? deliveryTime;
  final int? statusOrderId;
  final String? statusName;
  final String? restaurantName;
  final String? restaurantCell;
  final String? acceptRejectStatus;
  final String? lat;
  final String? lng;
  final double extraCharge;
  final double? receivedAmount;
  final String? comment;
  final String? failureReason;
  final String? signatureImage;
  final String? personalImage;
  final List<String> proofImages;
  final List<OrderItem> items;

  bool get isDelivered => statusOrderId == 3;

  bool get isNotDelivered =>
      statusOrderId == 4 ||
      ((failureReason ?? '').trim().isNotEmpty && !isDelivered);

  bool get isClosed => isDelivered || isNotDelivered;

  bool get isAccepted => (acceptRejectStatus ?? '').toLowerCase() == 'accepted';

  String get actionSummary {
    if (isNotDelivered) {
      final parts = <String>[
        if ((failureReason ?? '').trim().isNotEmpty) failureReason!.trim(),
        if ((comment ?? '').trim().isNotEmpty) comment!.trim(),
      ];
      return parts.isEmpty
          ? 'Marked not delivered.'
          : 'Not delivered. ${parts.join(' · ')}';
    }
    if (isDelivered) {
      final note = (comment ?? '').trim();
      return note.isEmpty ? 'Marked delivered.' : 'Delivered. $note';
    }
    return 'Order updated.';
  }

  double get itemsTotal =>
      items.fold<double>(0, (sum, item) => sum + item.lineTotal);

  double get grandTotal => itemsTotal + extraCharge;

  bool get isCashOnDelivery {
    final type = (paymentType ?? '').toLowerCase().trim();
    return type == 'cash on delivery' || type == 'cash' || type == 'cod';
  }

  bool get isPrepaid => !isCashOnDelivery;

  String get productLabel {
    for (final item in items) {
      final name = (item.name ?? '').trim();
      if (name.isNotEmpty) {
        return name;
      }
    }

    final reference = (referenceId ?? '').trim();
    if (reference.isNotEmpty) {
      return reference;
    }

    return 'Order #$id';
  }

  String get paymentBadge => isCashOnDelivery ? 'COD' : 'Prepaid';

  String get paymentDetail => isCashOnDelivery
      ? 'Collect ${formatMoney(grandTotal)} in cash'
      : 'Online payment settled';

  factory OrderJob.fromJson(Map<String, dynamic> json) {
    final status = json['status'] as Map<String, dynamic>?;
    final restaurant = json['restaurant'] as Map<String, dynamic>?;
    final riderOrder = json['rider_order'] as Map<String, dynamic>?;

    return OrderJob(
      id: json['id'] as int,
      referenceId: json['reference_id'] as String?,
      customerName: json['customer_name'] as String?,
      receiverName: json['receiver_name'] as String?,
      cellNo: json['cell_no'] as String?,
      address: json['address'] as String?,
      postCode: json['post_code'] as String?,
      instruction: json['instruction'] as String?,
      paymentType: json['payment_type'] as String?,
      orderDate: json['order_date'] as String?,
      deliveryTime: json['delivery_time'] as String?,
      statusOrderId: json['status_order_id'] as int?,
      statusName: status?['name'] as String?,
      restaurantName: restaurant?['name'] as String?,
      restaurantCell: restaurant?['cell_no'] as String?,
      acceptRejectStatus: riderOrder?['accept_reject_status'] as String?,
      lat: json['lat']?.toString(),
      lng: json['lng']?.toString(),
      extraCharge: _asMoney(json['extra_charge']),
      receivedAmount: json['received_amount'] == null
          ? null
          : _asMoney(json['received_amount']),
      comment: json['comment'] as String?,
      failureReason: json['failure_reason'] as String?,
      signatureImage: json['signature_image'] as String?,
      personalImage: json['personal_image'] as String?,
      proofImages: _proofImages(json),
      items: _orderItems(json['items']),
    );
  }
}

class OrderItem {
  const OrderItem({
    required this.id,
    this.name,
    this.detail,
    this.quantity,
    this.price = 0,
    this.deliveryCharges = 0,
  });

  final int id;
  final String? name;
  final String? detail;
  final dynamic quantity;
  final double price;
  final double deliveryCharges;

  /// Stored price has delivery removed. Riders see the full line amount.
  double get lineTotal => price + deliveryCharges;

  factory OrderItem.fromJson(Map<String, dynamic> json) {
    return OrderItem(
      id: json['id'] as int,
      name: json['name'] as String?,
      detail: json['item'] as String?,
      quantity: json['quantity'],
      price: _asMoney(json['price']),
      deliveryCharges: _asMoney(json['delivery_charges']),
    );
  }
}

List<OrderItem> _orderItems(dynamic raw) {
  final list = raw is List
      ? raw
      : (raw is Map && raw['data'] is List ? raw['data'] as List : const []);

  return list
      .whereType<Map<String, dynamic>>()
      .map(OrderItem.fromJson)
      .toList();
}

List<String> _proofImages(Map<String, dynamic> json) {
  final raw = json['proof_images'];
  if (raw is List) {
    final names =
        raw.whereType<String>().where((name) => name.isNotEmpty).toList();
    if (names.isNotEmpty) {
      return names;
    }
  }

  final single = json['personal_image'];
  if (single is String && single.isNotEmpty) {
    return [single];
  }

  return const [];
}

double _asMoney(dynamic value) {
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    return double.tryParse(value) ?? 0;
  }
  return 0;
}

String formatMoney(double value) => '£${value.toStringAsFixed(2)}';
