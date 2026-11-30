import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_route.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../services/profile_store.dart';
import '../../../services/api_client.dart';
import '../../checkout/screens/address_list_screen.dart';
import 'restaurant_application_screen.dart';
import 'notifications_screen.dart';
import '../../courier/screens/courier_applications_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.user,
    required this.onLogout,
    required this.onUserUpdated,
    required this.onOrders,
    required this.onFavorites,
  });

  final Map<String, dynamic> user;
  final VoidCallback onLogout;
  final ValueChanged<Map<String, dynamic>> onUserUpdated;
  final VoidCallback onOrders;
  final VoidCallback onFavorites;

  String get _name => user['name']?.toString() ?? 'Pengguna';
  String get _email => user['email']?.toString() ?? '-';
  String get _phone => user['phone']?.toString() ?? '';

  Future<void> _edit(BuildContext context) async {
    final result = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => _EditProfileSheet(name: _name, phone: _phone),
    );
    if (result == null) return;

    final next = {...user, ...result};
    await ProfileStore.instance.save(
      email: _email,
      name: result['name']!,
      phone: result['phone']!,
    );
    onUserUpdated(next);
    if (context.mounted) {
      showAppNotice(context, 'Profil lokal diperbarui.');
    }
  }

  Future<void> _settings(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Pengaturan akun',
              style: TextStyle(
                color: ink,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 14),
            _SettingsRow(
              icon: Icons.person_outline_rounded,
              label: 'Nama akun',
              value: _name,
            ),
            _SettingsRow(
              icon: Icons.mail_outline_rounded,
              label: 'Email',
              value: _email,
            ),
            _SettingsRow(
              icon: Icons.call_outlined,
              label: 'Telepon',
              value: _phone.isEmpty ? 'Belum diisi' : _phone,
            ),
            const Divider(height: 24, color: Color(0xFFF0E1DC)),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  onLogout();
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: coral,
                  side: const BorderSide(color: coral),
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text(
                  'Keluar akun',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Keluar akun?',
          style: TextStyle(fontWeight: FontWeight.w800, color: ink),
        ),
        content: const Text(
          'Kamu perlu login lagi untuk melihat pesanan dan keranjang.',
          style: TextStyle(color: muted, fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: coral),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed == true) onLogout();
  }

  @override
  Widget build(BuildContext context) {
    final initial = _name.trim().isEmpty ? '?' : _name.trim()[0].toUpperCase();

    return Scaffold(
      backgroundColor: cream,
      body: Column(
        children: [
          const RootHeader(
            title: 'Profil',
            subtitle: 'Akun, alamat, dan pengaturan',
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: const Color(0xFFF2E6E2)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 62,
                        height: 62,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: dustyPink,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          initial,
                          style: const TextStyle(
                            color: burgundy,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: ink,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: muted,
                                fontSize: 11.5,
                              ),
                            ),
                            if (_phone.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                _phone,
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Ubah profil',
                        onPressed: () => _edit(context),
                        icon: const Icon(
                          Icons.edit_outlined,
                          color: burgundy,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                FutureBuilder<Map<String, dynamic>>(
                  future: ApiClient.instance.notifications(),
                  builder: (context, snapshot) {
                    final unread =
                        (snapshot.data?['unread_count'] as num?)?.toInt() ?? 0;
                    return _MenuTile(
                      icon: Icons.notifications_none_rounded,
                      title: 'Notifikasi',
                      subtitle: unread == 0
                          ? 'Pembaruan pengajuan dan informasi akun'
                          : '$unread notifikasi belum dibaca',
                      trailing: unread == 0
                          ? null
                          : CircleAvatar(
                              radius: 12,
                              backgroundColor: burgundy,
                              child: Text(
                                '$unread',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                      onTap: () =>
                          Navigator.of(context)
                              .push(customerRoute(const NotificationsScreen())),
                    );
                  },
                ),
                const SizedBox(height: 10),
                _MenuTile(
                  icon: Icons.location_on_outlined,
                  title: 'Alamat Saya',
                  subtitle: 'Kelola alamat pengantaran',
                  onTap: () =>
                      Navigator.of(context)
                          .push(customerRoute(const AddressListScreen())),
                ),
                const SizedBox(height: 10),
                _MenuTile(
                  icon: Icons.delivery_dining_outlined,
                  title: 'Pengajuan Kurir',
                  subtitle: 'Lihat status pendaftaran kurir dari toko',
                  onTap: () => Navigator.of(context).push(
                    customerRoute(
                      CourierApplicationsScreen(onActivated: onUserUpdated),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                _MenuTile(
                  icon: Icons.receipt_long_outlined,
                  title: 'Pesanan Saya',
                  subtitle: 'Status dan riwayat pesanan',
                  onTap: onOrders,
                ),
                const SizedBox(height: 10),
                _MenuTile(
                  icon: Icons.favorite_border_rounded,
                  title: 'Favorit',
                  subtitle: 'Warung dan menu tersimpan',
                  onTap: onFavorites,
                ),
                const SizedBox(height: 10),
                _MenuTile(
                  icon: Icons.storefront_outlined,
                  title: 'Ajukan sebagai penjual',
                  subtitle: 'Daftarkan restoran untuk ditinjau admin',
                  onTap: () => Navigator.of(context)
                      .push(customerRoute(const RestaurantApplicationScreen())),
                ),
                const SizedBox(height: 10),
                _MenuTile(
                  icon: Icons.settings_outlined,
                  title: 'Pengaturan Akun',
                  subtitle: 'Data akun dan keluar',
                  onTap: () => _settings(context),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _logout(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: coral,
                      side: const BorderSide(color: coral),
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: const Text(
                      'Keluar akun',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFF2E6E2)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: dustyPink,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: burgundy, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(color: muted, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
              trailing ??
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: muted,
                    size: 20,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, size: 18, color: burgundy),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: muted, fontSize: 10.5),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet({required this.name, required this.phone});

  final String name;
  final String phone;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.name,
  );
  late final TextEditingController _phone = TextEditingController(
    text: widget.phone,
  );
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _save() {
    if (!(_form.currentState?.validate() ?? false)) return;
    Navigator.of(context)
        .pop({'name': _name.text.trim(), 'phone': _phone.text.trim()});
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        18,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Ubah profil',
              style: TextStyle(
                color: ink,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Perubahan disimpan di perangkat ini. API belum punya endpoint ubah profil.',
              style: TextStyle(color: muted, fontSize: 10.5, height: 1.4),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nama',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Nama wajib diisi.'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Nomor telepon',
                prefixIcon: Icon(Icons.call_outlined),
              ),
            ),
            const SizedBox(height: 16),
            AppButton(
              label: 'Simpan perubahan',
              onPressed: _save,
              icon: Icons.check_rounded,
            ),
          ],
        ),
      ),
    );
  }
}
