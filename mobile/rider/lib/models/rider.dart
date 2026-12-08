class Rider {
  const Rider({
    required this.id,
    required this.name,
    required this.email,
    this.cellNo,
    this.address,
    required this.isOnline,
    this.onlineOfflineStatus,
    this.photoUrl,
  });

  final int id;
  final String name;
  final String email;
  final String? cellNo;
  final String? address;
  final bool isOnline;
  final String? onlineOfflineStatus;
  final String? photoUrl;

  factory Rider.fromJson(Map<String, dynamic> json) {
    return Rider(
      id: json['id'] as int,
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      cellNo: json['cell_no'] as String?,
      address: json['address'] as String?,
      isOnline: json['is_online'] as bool? ?? false,
      onlineOfflineStatus: json['online_offline_status'] as String?,
      photoUrl: json['photo_url'] as String?,
    );
  }

  Rider copyWith({
    bool? isOnline,
    String? onlineOfflineStatus,
    String? photoUrl,
    String? name,
    String? email,
    String? cellNo,
    String? address,
  }) {
    return Rider(
      id: id,
      name: name ?? this.name,
      email: email ?? this.email,
      cellNo: cellNo ?? this.cellNo,
      address: address ?? this.address,
      isOnline: isOnline ?? this.isOnline,
      onlineOfflineStatus: onlineOfflineStatus ?? this.onlineOfflineStatus,
      photoUrl: photoUrl ?? this.photoUrl,
    );
  }
}
