import '../models/delivery_route.dart';
import '../models/order_job.dart';
import '../models/rider.dart';
import 'api_client.dart';

class DashboardData {
  DashboardData({
    required this.rider,
    required this.activeJobs,
    required this.deliveredJobs,
    required this.recentJobs,
    required this.pendingRoutes,
    required this.activeRoutes,
    required this.completedRoutes,
  });

  final Rider rider;
  final int activeJobs;
  final int deliveredJobs;
  final List<OrderJob> recentJobs;
  final List<DeliveryRoutePlan> pendingRoutes;
  final List<DeliveryRoutePlan> activeRoutes;
  final List<DeliveryRoutePlan> completedRoutes;
}

class RiderApi {
  RiderApi(this._api);

  final ApiClient _api;

  Future<DashboardData> dashboard() async {
    final json = await _api.get('/dashboard');
    final recent = (json['recent_jobs'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(OrderJob.fromJson)
        .toList();

    return DashboardData(
      rider: Rider.fromJson(json['rider'] as Map<String, dynamic>),
      activeJobs: json['active_jobs'] as int? ?? 0,
      deliveredJobs: json['delivered_jobs'] as int? ?? 0,
      recentJobs: recent,
      pendingRoutes: parseRouteList(json['pending_routes']),
      activeRoutes: parseRouteList(json['active_routes']),
      completedRoutes: parseRouteList(json['completed_routes']),
    );
  }

  Future<List<DeliveryRoutePlan>> routes() async {
    final json = await _api.get('/routes');
    return parseRouteList(json);
  }

  Future<List<DropLeg>> routeLegs(int id) async {
    final json = await _api.get('/routes/$id/legs');
    final data = json['data'];
    if (data is! List) {
      return const [];
    }

    return data.whereType<Map<String, dynamic>>().map(DropLeg.fromJson).toList();
  }

  Future<List<OrderJob>> routeOrders(int id) async {
    final json = await _api.get('/routes/$id/orders');
    final data = json['data'] as List<dynamic>? ?? [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(OrderJob.fromJson)
        .toList();
  }

  Future<({DeliveryRoutePlan route, Rider rider, String message})> startRoute(
      int id) async {
    final json = await _api.post('/routes/$id/start');
    return _progress(json, 'Route started. Live location is on.');
  }

  Future<({DeliveryRoutePlan route, Rider rider, String message})>
      completeRoute(int id) async {
    final json = await _api.post('/routes/$id/complete');
    return _progress(json, 'Route completed. Live location is off.');
  }

  ({DeliveryRoutePlan route, Rider rider, String message}) _progress(
      Map<String, dynamic> json, String fallback) {
    final routeMap = _resourceMap(json['route']);
    final riderJson = json['rider'];
    final riderMap = riderJson is Map<String, dynamic>
        ? (riderJson['data'] as Map<String, dynamic>? ?? riderJson)
        : <String, dynamic>{};

    return (
      route: DeliveryRoutePlan.fromJson(routeMap),
      rider: Rider.fromJson(riderMap),
      message: json['message'] as String? ?? fallback,
    );
  }

  Future<({DeliveryRoutePlan route, String message})> acceptRoute(
      int id) async {
    final json = await _api.post('/routes/$id/accept');
    return (
      route: DeliveryRoutePlan.fromJson(_resourceMap(json['route'])),
      message: json['message'] as String? ?? 'Route accepted.',
    );
  }

  Future<DeliveryRoutePlan> route(int id) async {
    final json = await _api.get('/routes/$id');
    final data = json['data'] as Map<String, dynamic>? ?? json;
    return DeliveryRoutePlan.fromJson(data);
  }

  Future<List<OrderJob>> jobs() async {
    final json = await _api.get('/jobs');
    final data = json['data'] as List<dynamic>? ?? [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(OrderJob.fromJson)
        .toList();
  }

  Future<OrderJob> job(int id) async {
    final json = await _api.get('/jobs/$id');
    final data = json['data'] as Map<String, dynamic>? ?? json;
    return OrderJob.fromJson(data);
  }

  Future<({OrderJob order, String message})> accept(int id) async {
    final json = await _api.post('/jobs/$id/accept');
    return (
      order: OrderJob.fromJson(_resourceMap(json['order'])),
      message: json['message'] as String? ?? 'Job accepted.',
    );
  }

  Future<OrderJob> updateStatus(
    int id,
    String status, {
    String? lat,
    String? lng,
    String? comment,
    double? receivedAmount,
    bool sendReceivedAmount = false,
    String? failureReason,
  }) async {
    final json = await _api.post('/jobs/$id/status', body: {
      'status': status,
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
      if (comment != null) 'comment': comment,
      if (failureReason != null) 'failure_reason': failureReason,
      if (sendReceivedAmount) 'received_amount': receivedAmount,
    });
    return OrderJob.fromJson(_resourceMap(json['order']));
  }

  Future<void> uploadProof(
    int id, {
    String? signatureBase64,
    String? personalBase64,
    List<String> photosBase64 = const [],
    bool replacePhotos = false,
  }) async {
    final photos = [
      if (personalBase64 != null) personalBase64,
      ...photosBase64,
    ];

    await _api.post('/jobs/$id/proof', body: {
      if (signatureBase64 != null) 'signature_image': signatureBase64,
      if (photos.isNotEmpty) 'personal_images': photos.take(3).toList(),
      if (replacePhotos) 'replace': true,
    });
  }

  Future<Rider> toggleOnline(String status) async {
    final json = await _api.post('/online-status', body: {'status': status});
    return Rider.fromJson(json['rider'] as Map<String, dynamic>);
  }

  Future<Rider> updateProfile({
    required String name,
    required String email,
    String? cellNo,
    String? password,
    String? passwordConfirmation,
    String? currentPassword,
    String? photoBase64,
  }) async {
    final json = await _api.put('/profile', body: {
      'name': name,
      'email': email,
      'cell_no': cellNo,
      if (password != null && password.isNotEmpty) ...{
        'password': password,
        'password_confirmation': passwordConfirmation,
        'current_password': currentPassword,
      },
      if (photoBase64 != null) 'photo_base64': photoBase64,
    });
    return Rider.fromJson(json['rider'] as Map<String, dynamic>);
  }

  Map<String, dynamic> _resourceMap(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      final data = raw['data'];
      if (data is Map<String, dynamic> && raw['id'] == null) {
        return data;
      }
      return raw;
    }
    return {};
  }

  Future<void> sendLocation(double lat, double lng) async {
    await _api.post('/location', body: {
      'latitude': lat,
      'longitude': lng,
    });
  }
}
