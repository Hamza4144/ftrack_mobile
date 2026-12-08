import 'package:geolocator/geolocator.dart';

import '../models/order_job.dart';
import 'api_client.dart';
import 'rider_api.dart';

class DeliveryActions {
  static Future<OrderJob> submit({
    required ApiClient api,
    required int orderId,
    required String status,
    String? comment,
    double? receivedAmount,
    bool sendReceivedAmount = false,
    String? signatureBase64,
    List<String> photosBase64 = const [],
    String? failureReason,
  }) async {
    final apiClient = RiderApi(api);
    var replacePhotos = true;
    for (final photo in photosBase64.take(3)) {
      await apiClient.uploadProof(
        orderId,
        photosBase64: [photo],
        replacePhotos: replacePhotos,
      );
      replacePhotos = false;
    }
    if (signatureBase64 != null) {
      await apiClient.uploadProof(orderId, signatureBase64: signatureBase64);
    }

    String? lat;
    String? lng;
    try {
      final position = await Geolocator.getCurrentPosition();
      lat = position.latitude.toString();
      lng = position.longitude.toString();
    } catch (_) {}

    return RiderApi(api).updateStatus(
      orderId,
      status,
      lat: lat,
      lng: lng,
      comment: comment,
      receivedAmount: receivedAmount,
      sendReceivedAmount: sendReceivedAmount,
      failureReason: failureReason,
    );
  }
}
