import '../../../core/utils/format.dart';

class PaymentRecord {
  const PaymentRecord({
    required this.id,
    required this.number,
    required this.method,
    required this.status,
    required this.amount,
    this.orderIds = const [],
    this.createdAt,
  });

  final int id;
  final String number;
  final String method;
  final String status;
  final int amount;
  final List<int> orderIds;
  final DateTime? createdAt;

  String get methodLabel => switch (method) {
    'cod' => 'Bayar di tempat (COD)',
    'midtrans' => 'Midtrans',
    _ => method,
  };

  String get statusLabel => switch (status) {
    'unpaid' => method == 'cod' ? 'Dibayar saat diterima' : 'Belum dibayar',
    'pending' => 'Menunggu pembayaran',
    'paid' => 'Sudah dibayar',
    'failed' => 'Pembayaran gagal',
    'expired' => 'Pembayaran kedaluwarsa',
    'cancelled' => 'Pembayaran dibatalkan',
    'refunded' => 'Dana dikembalikan',
    _ => status,
  };

  factory PaymentRecord.fromJson(Map<String, dynamic> json) {
    final rows = json['orders'];
    return PaymentRecord(
      id: toInt(json['id']),
      number: json['payment_number']?.toString() ?? '-',
      method: json['payment_method']?.toString() ?? '-',
      status: json['status']?.toString() ?? 'unpaid',
      amount: toInt(json['amount']),
      orderIds: rows is List
          ? rows
              .whereType<Map>()
              .map((row) => toInt(row['id']))
              .toList()
          : const [],
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
    );
  }
}
