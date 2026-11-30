import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:laparbet/features/auth/auth_gate.dart';
import 'package:laparbet/features/auth/screens/login_screen.dart';
import 'package:laparbet/features/courier/screens/courier_applications_screen.dart';
import 'package:laparbet/features/courier/screens/courier_onboarding_screen.dart';
import 'package:laparbet/services/api_client.dart';
import 'package:laparbet/services/profile_store.dart';
import 'package:laparbet/services/push_notification_service.dart';

const _token =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _recovery =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

http.Response _json(Map<String, dynamic> body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

Map<String, dynamic> _application({
  String status = 'pending',
  String? confirmedAt,
  String? activatedAt,
}) => {
  'id': 12,
  'status': status,
  'candidate_confirmed_at': confirmedAt,
  'activated_at': activatedAt,
  'candidate_name': 'Budi Kurir',
  'vehicle_type': 'motorcycle',
  'created_at': '2026-11-30T10:00:00Z',
  'restaurant': {'name': 'Warung Budi'},
};

void main() {
  final client = ApiClient.instance;

  setUp(() {
    client.setMemoryOnlyStorageForTest(true);
    ProfileStore.memoryOnlyForTest = true;
    PushNotificationService.instance.setEnabledForTest(false);
  });

  tearDown(() {
    client.onUnauthorized = null;
    client.setMemoryOnlyStorageForTest(false);
    ProfileStore.memoryOnlyForTest = false;
    PushNotificationService.instance.setEnabledForTest(true);
  });

  testWidgets('courier onboarding explains invitation before the claim form', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: CourierOnboardingScreen(onAuthenticated: (_) {})),
    );
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Onboarding Kurir'), findsOneWidget);
    expect(find.text('Saya Memiliki Kode Undangan'), findsOneWidget);

    await tester.tap(find.text('Saya Memiliki Kode Undangan'));
    await tester.pump();

    expect(find.text('Kode undangan'), findsOneWidget);
    expect(find.text('Nomor telepon'), findsOneWidget);
    expect(find.text('Nama lengkap'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
  });

  testWidgets('claim invitation stores the session and shows pending status', (
    tester,
  ) async {
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/courier/applications/claim')) {
        return _json({
          'data': {
            'application': _application(),
            'user': {
              'id': 7,
              'name': 'Budi Kurir',
              'email': 'budi@example.com',
              'roles_list': <String>[],
            },
            'token': 'claim-session-token',
            'recovery_token': _recovery,
          },
        }, 201);
      }
      return _json({'data': <String, dynamic>{}});
    });
    final oldClient = client.replaceClientForTest(mock);
    final oldToken = client.setSessionTokenForTest(null);
    final oldRecovery = client.setRecoveryTokenForTest(null);

    await tester.pumpWidget(
      MaterialApp(home: CourierOnboardingScreen(onAuthenticated: (_) {})),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Saya Memiliki Kode Undangan'));
    await tester.pump();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), _token);
    await tester.enterText(fields.at(1), '081234567890');
    await tester.enterText(fields.at(2), 'Budi Kurir');
    await tester.enterText(fields.at(3), 'budi@example.com');
    await tester.ensureVisible(find.text('Klaim undangan'));
    await tester.pump();
    await tester.tap(find.text('Klaim undangan'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Menunggu verifikasi admin'), findsOneWidget);
    expect(find.text('Lanjut ke aplikasi'), findsOneWidget);
    expect(await client.readToken(), 'claim-session-token');
    expect(await client.readCourierRecoveryToken(), _recovery);

    client.replaceClientForTest(oldClient);
    client.setSessionTokenForTest(oldToken);
    client.setRecoveryTokenForTest(oldRecovery);
    mock.close();
  });

  testWidgets('claim failure keeps the form and shows the server message', (
    tester,
  ) async {
    final mock = MockClient(
      (_) async => _json({
        'message': 'Kode onboarding tidak valid atau sudah tidak berlaku.',
      }, 404),
    );
    final oldClient = client.replaceClientForTest(mock);

    await tester.pumpWidget(
      MaterialApp(home: CourierOnboardingScreen(onAuthenticated: (_) {})),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Saya Memiliki Kode Undangan'));
    await tester.pump();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), _token);
    await tester.enterText(fields.at(1), '081234567890');
    await tester.enterText(fields.at(2), 'Budi Kurir');
    await tester.enterText(fields.at(3), 'budi@example.com');
    await tester.ensureVisible(find.text('Klaim undangan'));
    await tester.pump();
    await tester.tap(find.text('Klaim undangan'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.text('Kode onboarding tidak valid atau sudah tidak berlaku.'),
      findsOneWidget,
    );

    client.replaceClientForTest(oldClient);
    mock.close();
  });

  testWidgets('session recovery resumes the saved courier application', (
    tester,
  ) async {
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/courier/applications/resume')) {
        return _json({
          'data': {
            'application': _application(
              status: 'approved',
              confirmedAt: '2026-11-30T10:00:00Z',
            ),
            'user': {
              'id': 7,
              'name': 'Budi Kurir',
              'email': 'budi@example.com',
              'roles_list': <String>[],
            },
            'token': 'resumed-session-token',
          },
        });
      }
      return _json({'data': <String, dynamic>{}});
    });
    final oldClient = client.replaceClientForTest(mock);
    final oldToken = client.setSessionTokenForTest(null);
    final oldRecovery = client.setRecoveryTokenForTest(_recovery);

    await tester.pumpWidget(
      MaterialApp(home: CourierOnboardingScreen(onAuthenticated: (_) {})),
    );
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Lanjutkan pengajuan yang tersimpan'), findsOneWidget);
    await tester.ensureVisible(find.text('Lanjutkan pengajuan yang tersimpan'));
    await tester.pump();
    await tester.tap(find.text('Lanjutkan pengajuan yang tersimpan'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Disetujui, selesaikan aktivasi'), findsOneWidget);
    expect(await client.readToken(), 'resumed-session-token');

    client.replaceClientForTest(oldClient);
    client.setSessionTokenForTest(oldToken);
    client.setRecoveryTokenForTest(oldRecovery);
    mock.close();
  });

  testWidgets('application status renders pending, approved and rejected', (
    tester,
  ) async {
    final mock = MockClient(
      (_) async => _json({
        'data': [
          _application(),
          _application(status: 'approved', confirmedAt: '2026-11-30T10:00:00Z'),
          {
            ..._application(status: 'rejected'),
            'rejection_reason': 'Data kendaraan kurang jelas',
          },
        ],
      }),
    );
    final oldClient = client.replaceClientForTest(mock);
    final oldToken = client.setSessionTokenForTest('status-token');

    await tester.pumpWidget(
      const MaterialApp(home: CourierApplicationsScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Menunggu persetujuan'), findsWidgets);
    expect(find.textContaining('Diterima'), findsWidgets);
    expect(find.textContaining('Ditolak'), findsWidgets);
    expect(
      find.textContaining('Alasan: Data kendaraan kurang jelas'),
      findsOneWidget,
    );
    expect(find.text('Konfirmasi'), findsOneWidget);
    expect(find.text('Aktifkan akun'), findsOneWidget);

    client.replaceClientForTest(oldClient);
    client.setSessionTokenForTest(oldToken);
    mock.close();
  });

  testWidgets('activation form omits password for an existing customer', (
    tester,
  ) async {
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/auth/me')) {
        return _json({
          'data': {
            'user': {
              'id': 7,
              'name': 'Existing',
              'email': 'existing@example.com',
              'roles_list': ['customer'],
            },
          },
        });
      }
      return _json({
        'data': [
          _application(status: 'approved', confirmedAt: '2026-11-30T10:00:00Z'),
        ],
      });
    });
    final oldClient = client.replaceClientForTest(mock);
    final oldToken = client.setSessionTokenForTest('activation-token');

    await tester.pumpWidget(
      const MaterialApp(home: CourierApplicationsScreen()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aktifkan akun'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Password dan identitas akun tidak diubah'),
      findsOneWidget,
    );
    expect(find.byType(TextFormField), findsOneWidget);

    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();

    client.replaceClientForTest(oldClient);
    client.setSessionTokenForTest(oldToken);
    mock.close();
  });

  testWidgets('activation success returns the refreshed courier user', (
    tester,
  ) async {
    Map<String, dynamic>? activatedUser;
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/auth/me')) {
        return _json({
          'data': {
            'user': {
              'id': 7,
              'name': 'Budi',
              'email': 'budi@example.com',
              'roles_list': <String>[],
            },
          },
        });
      }
      if (request.url.path.endsWith('/activate')) {
        return _json({
          'data': {
            'user': {
              'id': 7,
              'name': 'Budi',
              'email': 'budi@example.com',
              'roles_list': ['courier'],
            },
            'token': 'activated-token',
          },
        }, 201);
      }
      return _json({
        'data': [
          _application(status: 'approved', confirmedAt: '2026-11-30T10:00:00Z'),
        ],
      });
    });
    final oldClient = client.replaceClientForTest(mock);
    final oldToken = client.setSessionTokenForTest('activation-token');
    final oldRecovery = client.setRecoveryTokenForTest(_recovery);

    await tester.pumpWidget(
      MaterialApp(
        home: CourierApplicationsScreen(
          onActivated: (user) => activatedUser = user,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aktifkan akun'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), _token);
    await tester.enterText(fields.at(1), 'New-password-123');
    await tester.enterText(fields.at(2), 'New-password-123');
    await tester.ensureVisible(find.text('Aktifkan'));
    await tester.pump();
    await tester.tap(find.text('Aktifkan'));
    await tester.pumpAndSettle();

    expect(activatedUser?['roles_list'], ['courier']);
    expect(await client.readToken(), 'activated-token');
    expect(await client.readCourierRecoveryToken(), isNull);

    client.replaceClientForTest(oldClient);
    client.setSessionTokenForTest(oldToken);
    client.setRecoveryTokenForTest(oldRecovery);
    mock.close();
  });

  testWidgets('activation failure shows the API error', (tester) async {
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/auth/me')) {
        return _json({
          'data': {
            'user': {
              'id': 7,
              'name': 'Budi',
              'email': 'budi@example.com',
              'roles_list': <String>[],
            },
          },
        });
      }
      if (request.url.path.endsWith('/activate')) {
        return _json({
          'message': 'Token aktivasi tidak valid atau sudah kedaluwarsa.',
        }, 404);
      }
      return _json({
        'data': [
          _application(status: 'approved', confirmedAt: '2026-11-30T10:00:00Z'),
        ],
      });
    });
    final oldClient = client.replaceClientForTest(mock);
    final oldToken = client.setSessionTokenForTest('activation-token');

    await tester.pumpWidget(
      const MaterialApp(home: CourierApplicationsScreen()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aktifkan akun'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), _token);
    await tester.enterText(fields.at(1), 'New-password-123');
    await tester.enterText(fields.at(2), 'New-password-123');
    await tester.ensureVisible(find.text('Aktifkan'));
    await tester.pump();
    await tester.tap(find.text('Aktifkan'));
    await tester.pumpAndSettle();

    expect(
      find.text('Token aktivasi tidak valid atau sudah kedaluwarsa.'),
      findsOneWidget,
    );

    client.replaceClientForTest(oldClient);
    client.setSessionTokenForTest(oldToken);
    mock.close();
  });

  testWidgets('existing customer login resumes the claim before entering', (
    tester,
  ) async {
    Map<String, dynamic>? loginUser;
    Map<String, dynamic>? authenticatedUser;
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/auth/login')) {
        return _json({
          'data': {
            'user': {
              'id': 9,
              'name': 'Existing',
              'email': 'existing@example.com',
              'roles_list': ['customer'],
            },
            'token': 'login-token',
          },
        });
      }
      return _json({'data': <String, dynamic>{}});
    });
    final oldClient = client.replaceClientForTest(mock);
    final oldToken = client.setSessionTokenForTest(null);

    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          onAuthenticated: (user) => authenticatedUser = user,
          afterLogin: (user) async {
            loginUser = user;
            return null;
          },
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'existing@example.com');
    await tester.enterText(fields.at(1), 'Existing-password-123');
    await tester.ensureVisible(find.text('Masuk').last);
    await tester.pump();
    await tester.tap(find.text('Masuk').last);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(loginUser?['email'], 'existing@example.com');
    expect(authenticatedUser?['email'], 'existing@example.com');

    client.replaceClientForTest(oldClient);
    client.setSessionTokenForTest(oldToken);
    mock.close();
  });

  testWidgets('customer and courier dashboards can switch without logout', (
    tester,
  ) async {
    final mock = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/auth/me')) {
        return _json({
          'data': {
            'user': {
              'id': 5,
              'name': 'Dual Role',
              'email': 'dual@example.com',
              'roles_list': ['customer', 'courier'],
            },
          },
        });
      }
      if (path.endsWith('/courier/assignments/summary')) {
        return _json({
          'data': {
            'user': {'name': 'Dual Role'},
            'courier_profile': {
              'availability_status': 'offline',
              'is_verified': true,
            },
            'active_count': 0,
            'offered_count': 0,
            'completed_today': 0,
            'recent_activity': [],
          },
        });
      }
      if (path.endsWith('/cart')) {
        return _json({
          'data': {'carts': []},
        });
      }
      return _json({
        'data': {'data': []},
      });
    });
    final oldClient = client.replaceClientForTest(mock);
    final oldToken = client.setSessionTokenForTest('dual-role-token');

    await tester.pumpWidget(const MaterialApp(home: AuthGate()));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 800));

    expect(find.text('Mode kurir'), findsOneWidget);
    await tester.tap(find.text('Mode kurir'));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 800));

    expect(find.text('LAPARBET Kurir'), findsOneWidget);
    expect(find.text('Mode pelanggan'), findsOneWidget);

    client.replaceClientForTest(oldClient);
    client.setSessionTokenForTest(oldToken);
    mock.close();
  });
}
