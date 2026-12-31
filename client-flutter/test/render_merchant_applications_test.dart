import 'dart:async';
import 'dart:convert';

import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/models/catalog_failure.dart';
import 'package:dichoho/screens/login_page.dart';
import 'package:dichoho/screens/merchant_application_detail_page.dart';
import 'package:dichoho/screens/merchant_application_form_page.dart';
import 'package:dichoho/screens/merchant_session_page.dart';
import 'package:dichoho/services/api_config.dart';
import 'package:dichoho/services/catalog_http_client.dart';
import 'package:dichoho/services/merchant_stall_application_service.dart';
import 'package:dichoho/services/token_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'catalog_test_support.dart';
import 'session_catalog_test_support.dart';

const _merchantId = 'd0000000-0000-4000-8000-000000000001';
const _otherMerchantId = 'd0000000-0000-4000-8000-000000000099';
const _appPending = '70000000-0000-4000-8000-000000000001';
const _appRejected = '70000000-0000-4000-8000-000000000002';
const _appApproved = '70000000-0000-4000-8000-000000000003';

Map<String, dynamic> _applicationJson({
  required String id,
  required String status,
  String applicantId = _merchantId,
  String requestedStallName = 'Sạp Rau Sạch Minh Tâm',
  String? businessDescription = 'Chuyên rau củ Đà Lạt tươi',
  String? contactPhone = '0901234567',
  String? stallId,
  String? stallCode,
  String? stallStatus,
  String? adminNote,
  String? reviewedAt,
}) => {
  'id': id,
  'market_id': marketOne,
  'area_id': areaOne,
  'stall_id': stallId,
  'applicant_id': applicantId,
  'requested_stall_name': requestedStallName,
  'business_description': businessDescription,
  'contact_phone': contactPhone,
  'status': status,
  'admin_note': adminNote,
  'reviewed_at': reviewedAt,
  'created_at': '2026-12-30T03:00:00.000Z',
  'market_name': 'Chợ Bến Thành',
  'area_name': 'Rau củ',
  'applicant_name': 'Nguyễn Thị Hoa',
  'applicant_role': 'merchant',
  'stall_code': stallCode,
  'stall_status': stallStatus,
};

Future<void> _pumpMerchantApp(
  WidgetTester tester,
  FutureOr<http.Response> Function(http.Request) handler,
) async {
  SharedPreferences.setMockInitialValues({
    SharedPreferencesTokenStore.key: fixtureToken,
  });
  await tester.pumpWidget(
    buildRenderUi(clientFactory: () => MockClient((r) async => handler(r))),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'Tiểu thương gửi hồ sơ chưa gán sạp (không gửi stallId) và xem danh sách/chi tiết chờ duyệt, từ chối, đã duyệt',
    (tester) async {
      final apps = <Map<String, dynamic>>[
        _applicationJson(
          id: _appRejected,
          status: 'rejected',
          requestedStallName: 'Sạp Hải Sản Cũ',
          adminNote: 'Khu vực này hiện chưa còn ô sạp trống.',
          reviewedAt: '2026-12-29T06:00:00.000Z',
        ),
        _applicationJson(
          id: _appApproved,
          status: 'approved',
          requestedStallName: 'Sạp Trái Cây Mùa',
          stallId: stallOne,
          stallCode: 'A01',
          stallStatus: 'approved',
          reviewedAt: '2026-12-28T04:00:00.000Z',
        ),
      ];
      Map<String, dynamic>? submittedPayload;

      await _pumpMerchantApp(tester, (request) {
        final path = request.url.path;
        if (path == '/health') {
          return jsonResponse({
            'thanhCong': true,
            'duLieu': {'trangThai': 'OK'},
          });
        }
        if (path == '/api/auth/me') {
          return jsonResponse({
            'user': {
              ...userJson(id: _merchantId, role: 'merchant'),
              'full_name': 'Nguyễn Thị Hoa',
              'phone': '0901234567',
            },
          });
        }
        if (path == '/api/stall-applications/mine' && request.method == 'GET') {
          final status = request.url.queryParameters['status'];
          final filtered = status == null
              ? apps
              : apps.where((a) => a['status'] == status).toList();
          return jsonResponse({
            'data': filtered,
            'pagination': {
              'page': 1,
              'limit': 20,
              'total': filtered.length,
              'totalPages': filtered.isEmpty ? 0 : 1,
            },
          });
        }
        if (path.startsWith('/api/stall-applications/mine/') &&
            request.method == 'GET') {
          final id = path.split('/').last;
          final found = apps.firstWhere((a) => a['id'] == id);
          return jsonResponse({'data': found});
        }
        if (path == '/api/stall-applications' && request.method == 'POST') {
          submittedPayload = jsonDecode(request.body) as Map<String, dynamic>;
          final created = _applicationJson(
            id: _appPending,
            status: 'pending',
            requestedStallName:
                submittedPayload!['requestedStallName'] as String,
            businessDescription:
                submittedPayload!['businessDescription'] as String?,
            contactPhone: submittedPayload!['contactPhone'] as String?,
          );
          apps.insert(0, created);
          return jsonResponse({'data': created}, 201);
        }
        return defaultCatalog(request);
      });

      expect(find.byType(MerchantSessionPage), findsOneWidget);
      expect(find.text('Sạp Hải Sản Cũ'), findsOneWidget);
      expect(
        find.text('Lý do từ chối: Khu vực này hiện chưa còn ô sạp trống.'),
        findsOneWidget,
      );
      expect(find.text('Vị trí sạp đã gán: A01'), findsOneWidget);

      // Mở chi tiết hồ sơ bị từ chối -> thấy rõ lý do từ chối.
      await tapKey(tester, 'merchant_app_$_appRejected');
      expect(find.byType(MerchantApplicationDetailPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('merchant_app_rejection_reason')),
        findsOneWidget,
      );
      expect(
        find.text('Khu vực này hiện chưa còn ô sạp trống.'),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Mở form gửi hồ sơ mới chưa gán sạp.
      final appListScrollable = find
          .descendant(
            of: find.byKey(const ValueKey('merchant_app_list')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('merchant_open_new_application')),
        -300,
        scrollable: appListScrollable,
      );
      await tapKey(tester, 'merchant_open_new_application');
      expect(find.byType(MerchantApplicationFormPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('merchant_unassigned_position_notice')),
        findsOneWidget,
      );

      // Bấm gửi khi chưa chọn chợ/tên sạp -> chặn validate, không gọi POST.
      await tapKey(tester, 'merchant_form_submit');
      expect(submittedPayload, isNull);
      expect(find.text('Vui lòng chọn chợ'), findsOneWidget);

      // Chọn chợ -> tải khu vực -> chọn khu vực -> nhập thông tin -> gửi.
      await tapKey(tester, 'merchant_form_market');
      await tester.tap(find.text('Chợ $marketOne').last);
      await tester.pumpAndSettle();

      await tapKey(tester, 'merchant_form_area_$marketOne');
      await tester.tap(find.text('Khu rau củ').last);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('merchant_form_stall_name')),
        '  Sạp Rau Sạch Minh Tâm  ',
      );
      await tester.enterText(
        find.byKey(const ValueKey('merchant_form_description')),
        'Chuyên rau củ Đà Lạt tươi',
      );
      await tester.pumpAndSettle();

      await tapKey(tester, 'merchant_form_submit');
      expect(submittedPayload, isNotNull);
      expect(submittedPayload, {
        'marketId': marketOne,
        'areaId': areaOne,
        'requestedStallName': 'Sạp Rau Sạch Minh Tâm',
        'businessDescription': 'Chuyên rau củ Đà Lạt tươi',
        'contactPhone': '0901234567',
      });
      // Đảm bảo tuyệt đối không gửi stallId / applicantId / merchantId.
      expect(submittedPayload!.containsKey('stallId'), isFalse);
      expect(submittedPayload!.containsKey('stall_id'), isFalse);
      expect(submittedPayload!.containsKey('applicantId'), isFalse);
      expect(submittedPayload!.containsKey('merchantId'), isFalse);

      // Quay về danh sách, hiển thị hồ sơ mới chờ duyệt và chưa gán sạp.
      expect(find.byType(MerchantApplicationFormPage), findsNothing);
      expect(
        find.byKey(const ValueKey('merchant_app_$_appPending')),
        findsOneWidget,
      );
      expect(find.text('Sạp Rau Sạch Minh Tâm'), findsOneWidget);

      // Lọc theo Chờ duyệt và mở chi tiết hồ sơ mới.
      await tapKey(tester, 'merchant_filter_pending');
      expect(
        find.byKey(const ValueKey('merchant_app_$_appPending')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('merchant_app_$_appRejected')),
        findsNothing,
      );
      await tapKey(tester, 'merchant_app_$_appPending');
      expect(
        find.text('Chưa gán vị trí sạp (Ban quản lý sẽ gán khi duyệt)'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Gửi hồ sơ gặp 409 APPLICATION_EXISTS / STALL_LIMIT_REACHED giữ nguyên dữ liệu nhập và 401 hết phiên',
    (tester) async {
      var conflictCode = 'APPLICATION_EXISTS';
      var trigger401 = false;

      await _pumpMerchantApp(tester, (request) {
        final path = request.url.path;
        if (path == '/health') {
          return jsonResponse({
            'thanhCong': true,
            'duLieu': {'trangThai': 'OK'},
          });
        }
        if (path == '/api/auth/me') {
          return jsonResponse({
            'user': userJson(id: _merchantId, role: 'merchant'),
          });
        }
        if (path == '/api/stall-applications/mine') {
          return jsonResponse({
            'data': const <Object>[],
            'pagination': {'page': 1, 'limit': 20, 'total': 0, 'totalPages': 0},
          });
        }
        if (path == '/api/stall-applications' && request.method == 'POST') {
          if (trigger401) {
            return jsonResponse({'error': 'Invalid token'}, 401);
          }
          return jsonResponse({'error': 'Conflict', 'code': conflictCode}, 409);
        }
        return defaultCatalog(request);
      });

      await tapKey(tester, 'merchant_open_new_application');
      await tapKey(tester, 'merchant_form_market');
      await tester.tap(find.text('Chợ $marketOne').last);
      await tester.pumpAndSettle();
      await tapKey(tester, 'merchant_form_area_$marketOne');
      await tester.tap(find.text('Khu rau củ').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('merchant_form_stall_name')),
        'Sạp Thịt Tươi',
      );
      await tester.pumpAndSettle();

      await tapKey(tester, 'merchant_form_submit');
      expect(find.byKey(const ValueKey('merchant_form_error')), findsOneWidget);
      expect(find.textContaining('đang chờ duyệt tại chợ này'), findsOneWidget);
      // Dữ liệu người dùng nhập vẫn được giữ nguyên.
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const ValueKey('merchant_form_stall_name')),
            )
            .controller!
            .text,
        'Sạp Thịt Tươi',
      );

      conflictCode = 'STALL_LIMIT_REACHED';
      await tapKey(tester, 'merchant_form_submit');
      expect(find.textContaining('tối đa 2 sạp tại chợ này'), findsOneWidget);

      trigger401 = true;
      await tapKey(tester, 'merchant_form_submit');
      expect(find.byType(LoginPage), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(SharedPreferencesTokenStore.key), isNull);
    },
  );

  test(
    'MerchantStallApplicationService từ chối hồ sơ thuộc applicant khác (scope mismatch)',
    () async {
      final tokens = MemoryTokenStore()..token = fixtureToken;
      final session = fixtureSession(
        tokens,
        (_) =>
            jsonResponse({'user': userJson(id: _merchantId, role: 'merchant')}),
        allowedRoles: const {'merchant'},
      );
      addTearDown(session.dispose);
      await session.restoreSession();

      final httpClient = CatalogHttpClient(
        client: MockClient((request) async {
          if (request.url.path == '/api/stall-applications/mine') {
            return jsonResponse({
              'data': [
                _applicationJson(
                  id: _appPending,
                  status: 'pending',
                  applicantId: _otherMerchantId,
                ),
              ],
              'pagination': {
                'page': 1,
                'limit': 20,
                'total': 1,
                'totalPages': 1,
              },
            });
          }
          return jsonResponse({}, 404);
        }),
        config: ApiConfig(
          baseUri: Uri.parse('https://fixture.example.invalid/'),
        ),
        session: session,
        allowedRoles: const {'merchant'},
      );
      addTearDown(httpClient.close);

      final service = MerchantStallApplicationService(httpClient);
      await expectLater(
        service.getMyApplications(),
        throwsA(
          isA<CatalogFailure>().having(
            (e) => e.kind,
            'kind',
            CatalogFailureKind.scopeMismatch,
          ),
        ),
      );
    },
  );

  testWidgets('Màn Tiểu thương ổn định trên màn hẹp 320x568 chữ 145%', (
    tester,
  ) async {
    setSmallScreen(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.45;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await _pumpMerchantApp(tester, (request) {
      final path = request.url.path;
      if (path == '/health') {
        return jsonResponse({
          'thanhCong': true,
          'duLieu': {'trangThai': 'OK'},
        });
      }
      if (path == '/api/auth/me') {
        return jsonResponse({
          'user': userJson(id: _merchantId, role: 'merchant'),
        });
      }
      if (path == '/api/stall-applications/mine') {
        return jsonResponse({
          'data': [
            _applicationJson(
              id: _appRejected,
              status: 'rejected',
              adminNote: 'Thiếu mô tả sản phẩm kinh doanh.',
            ),
          ],
          'pagination': {'page': 1, 'limit': 20, 'total': 1, 'totalPages': 1},
        });
      }
      if (path == '/api/stall-applications/mine/$_appRejected') {
        return jsonResponse({
          'data': _applicationJson(
            id: _appRejected,
            status: 'rejected',
            adminNote: 'Thiếu mô tả sản phẩm kinh doanh.',
          ),
        });
      }
      return defaultCatalog(request);
    });

    expect(tester.takeException(), isNull);
    await tapKey(tester, 'merchant_open_new_application');
    expect(find.byType(MerchantApplicationFormPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Đợt 2 đầu-cuối phía Tiểu thương: gửi chưa gán sạp -> BQL duyệt gán ô A04 -> làm mới thấy đúng vị trí A04 (và ca từ chối kèm lý do)',
    (tester) async {
      final apps = <Map<String, dynamic>>[];
      Map<String, dynamic>? lastSubmitBody;

      await _pumpMerchantApp(tester, (request) {
        final path = request.url.path;
        if (path == '/health') {
          return jsonResponse({
            'thanhCong': true,
            'duLieu': {'trangThai': 'OK'},
          });
        }
        if (path == '/api/auth/me') {
          return jsonResponse({
            'user': {
              ...userJson(id: _merchantId, role: 'merchant'),
              'full_name': 'Nguyễn Thị Hoa',
              'phone': '0901234567',
            },
          });
        }
        if (path == '/api/stall-applications/mine' && request.method == 'GET') {
          return jsonResponse({
            'data': apps,
            'pagination': {
              'page': 1,
              'limit': 20,
              'total': apps.length,
              'totalPages': apps.isEmpty ? 0 : 1,
            },
          });
        }
        if (path.startsWith('/api/stall-applications/mine/') &&
            request.method == 'GET') {
          final id = path.split('/').last;
          final found = apps.firstWhere((a) => a['id'] == id);
          return jsonResponse({'data': found});
        }
        if (path == '/api/stall-applications' && request.method == 'POST') {
          lastSubmitBody = jsonDecode(request.body) as Map<String, dynamic>;
          final created = _applicationJson(
            id: _appPending,
            status: 'pending',
            requestedStallName: lastSubmitBody!['requestedStallName'] as String,
            businessDescription:
                lastSubmitBody!['businessDescription'] as String?,
            contactPhone: lastSubmitBody!['contactPhone'] as String?,
            stallId: null,
            stallCode: null,
            stallStatus: null,
          );
          apps.insert(0, created);
          return jsonResponse({'data': created}, 201);
        }
        return defaultCatalog(request);
      });

      // 1. Tiểu thương gửi hồ sơ chưa gán vị trí sạp.
      await tapKey(tester, 'merchant_open_new_application');
      await tapKey(tester, 'merchant_form_market');
      await tester.tap(find.text('Chợ $marketOne').last);
      await tester.pumpAndSettle();
      await tapKey(tester, 'merchant_form_area_$marketOne');
      await tester.tap(find.text('Khu rau củ').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('merchant_form_stall_name')),
        'Sạp Rau Đợt 2',
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'merchant_form_submit');

      expect(lastSubmitBody!.containsKey('stallId'), isFalse);
      expect(lastSubmitBody!.containsKey('stall_id'), isFalse);
      expect(find.text('Chưa gán vị trí sạp'), findsOneWidget);

      // 2. Mở chi tiết khi đang chờ duyệt (chưa có mã sạp).
      await tapKey(tester, 'merchant_app_$_appPending');
      expect(
        find.text('Chưa gán vị trí sạp (Ban quản lý sẽ gán khi duyệt)'),
        findsOneWidget,
      );

      // 3. Mô phỏng BQL duyệt trên Admin và gán ô trống A04 đúng chợ/khu.
      apps[0] = _applicationJson(
        id: _appPending,
        status: 'approved',
        requestedStallName: 'Sạp Rau Đợt 2',
        stallId: stallOne,
        stallCode: 'A04',
        stallStatus: 'approved',
        reviewedAt: '2026-12-30T05:00:00.000Z',
      );

      // 4. Tiểu thương bấm làm mới chi tiết -> thấy đã duyệt đúng vị trí A04.
      await tapKey(tester, 'merchant_app_detail_refresh');
      expect(find.text('Đã duyệt'), findsOneWidget);
      expect(find.text('Mã sạp A04'), findsOneWidget);
      expect(find.text('Hồ sơ đã được duyệt với mã sạp A04.'), findsOneWidget);

      // Quay về danh sách và kéo làm mới -> thấy mã sạp A04 trên thẻ.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pumpAndSettle();
      expect(find.text('Vị trí sạp đã gán: A04'), findsOneWidget);
    },
  );
}
