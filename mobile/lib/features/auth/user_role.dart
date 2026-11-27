import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

enum UserRole {
  seller('PENJUAL', authSellerBlue),
  customer('PELANGGAN', authCustomerGreen);

  const UserRole(this.label, this.color);

  final String label;
  final Color color;
}
