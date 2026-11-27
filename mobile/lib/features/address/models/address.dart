class DeliveryAddress {
  const DeliveryAddress({
    required this.id,
    required this.label,
    required this.recipientName,
    required this.phone,
    required this.address,
    this.isPrimary = false,
    this.latitude,
    this.longitude,
  });

  final String id;
  final String label;
  final String recipientName;
  final String phone;
  final String address;
  final bool isPrimary;
  final double? latitude;
  final double? longitude;

  String get oneLine {
    final parts = address.split('\n').where((line) => line.trim().isNotEmpty);
    return parts.join(', ');
  }

  DeliveryAddress copyWith({
    String? label,
    String? recipientName,
    String? phone,
    String? address,
    bool? isPrimary,
    double? latitude,
    double? longitude,
  }) {
    return DeliveryAddress(
      id: id,
      label: label ?? this.label,
      recipientName: recipientName ?? this.recipientName,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      isPrimary: isPrimary ?? this.isPrimary,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
    );
  }

  factory DeliveryAddress.fromJson(Map<String, dynamic> json) {
    return DeliveryAddress(
      id: json['id']?.toString() ?? '',
      label: json['label']?.toString() ?? 'Alamat',
      recipientName: json['recipient_name']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      address: json['address']?.toString() ?? '',
      isPrimary: json['is_primary'] == true,
      latitude: _toDouble(json['latitude']),
      longitude: _toDouble(json['longitude']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'recipient_name': recipientName,
    'phone': phone,
    'address': address,
    'is_primary': isPrimary,
    'latitude': latitude,
    'longitude': longitude,
  };

  static double? _toDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }
}
