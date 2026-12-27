import 'dart:async';

import 'package:dichoho/main.dart';
import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/models/market.dart';
import 'package:dichoho/screens/api_session_page.dart';
import 'package:dichoho/screens/market_selection_page.dart';
import 'package:dichoho/services/market_location_service.dart';
import 'package:dichoho/utils/market_distance.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'catalog_test_support.dart';
import 'session_catalog_test_support.dart';

const _benThanhId = '11111111-1111-1111-1111-111111111111';
const _tanDinhId = '22222222-2222-2222-2222-222222222222';
const _binhTayId = '33333333-3333-3333-3333-333333333333';
const _badCoordId = '44444444-4444-4444-4444-444444444444';

class _FakeLocationService implements MarketLocationService {
  _FakeLocationService(this._handler);

  final Future<MarketLocationResult> Function() _handler;
  int calls = 0;

  @override
  Future<MarketLocationResult> getApproximateLocation() {
    calls++;
    return _handler();
  }
}

class _StubGeolocatorPlatform extends GeolocatorPlatform {
  _StubGeolocatorPlatform({
    this.serviceEnabled = true,
    this.permission = LocationPermission.whileInUse,
    this.onServiceEnabled,
    this.onCheckPermission,
    this.onRequestPermission,
    this.onGetLocationAccuracy,
    this.onGetCurrentPosition,
    this.onGetLastKnownPosition,
  });

  final bool serviceEnabled;
  final LocationPermission permission;
  final Future<bool> Function()? onServiceEnabled;
  final Future<LocationPermission> Function()? onCheckPermission;
  final Future<LocationPermission> Function()? onRequestPermission;
  final Future<LocationAccuracyStatus> Function()? onGetLocationAccuracy;
  final Future<Position> Function(LocationSettings? settings)?
  onGetCurrentPosition;
  final Future<Position?> Function(bool forceLocationManager)?
  onGetLastKnownPosition;

  final List<LocationSettings?> currentCalls = [];
  final List<bool> lastKnownCalls = [];
  int requestPermissionCalls = 0;

  @override
  Future<bool> isLocationServiceEnabled() async =>
      onServiceEnabled != null ? onServiceEnabled!() : serviceEnabled;

  @override
  Future<LocationPermission> checkPermission() async =>
      onCheckPermission != null ? onCheckPermission!() : permission;

  @override
  Future<LocationPermission> requestPermission() async {
    requestPermissionCalls++;
    return onRequestPermission != null ? onRequestPermission!() : permission;
  }

  @override
  Future<LocationAccuracyStatus> getLocationAccuracy() async {
    if (onGetLocationAccuracy != null) {
      return onGetLocationAccuracy!();
    }
    throw UnimplementedError();
  }

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    currentCalls.add(locationSettings);
    if (onGetCurrentPosition != null) {
      return onGetCurrentPosition!(locationSettings);
    }
    throw TimeoutException('stub timeout');
  }

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async {
    lastKnownCalls.add(forceLocationManager);
    if (onGetLastKnownPosition != null) {
      return onGetLastKnownPosition!(forceLocationManager);
    }
    return null;
  }
}

Position _stubPosition({
  required double latitude,
  required double longitude,
  required DateTime timestamp,
}) => Position(
  longitude: longitude,
  latitude: latitude,
  timestamp: timestamp,
  accuracy: 1200,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

List<Map<String, dynamic>> _seedStyleMarkets() => [
  {
    'id': _benThanhId,
    'name': 'Chợ Bến Thành',
    'address': 'Đường Lê Lợi, Quận 1, TP. Hồ Chí Minh',
    'status': 'active',
    'latitude': '10.7725000',
    'longitude': '106.6980000',
  },
  {
    'id': _tanDinhId,
    'name': 'Chợ Tân Định',
    'address': 'Đường Hai Bà Trưng, Quận 1, TP. Hồ Chí Minh',
    'status': 'active',
    'latitude': 10.7900,
    'longitude': 106.6900,
  },
  {
    'id': _binhTayId,
    'name': 'Chợ Bình Tây',
    'address': '57A Tháp Mười, Quận 6, TP. Hồ Chí Minh',
    'status': 'active',
    'latitude': null,
    'longitude': null,
  },
  {
    'id': _badCoordId,
    'name': 'Chợ Tọa Độ Lỗi',
    'address': 'Địa chỉ thử nghiệm',
    'status': 'active',
    'latitude': '99.5',
    'longitude': '106.69',
  },
];

http.Response _renderHandler(
  http.Request request, {
  List<String>? calls,
  List<Map<String, dynamic>>? markets,
}) {
  calls?.add('${request.method} ${request.url.path}');
  switch (request.url.path) {
    case '/health':
      return jsonResponse({
        'thanhCong': true,
        'duLieu': {'trangThai': 'OK'},
      });
    case '/api/auth/login':
      return jsonResponse({'token': fixtureToken, 'user': userJson()});
    case '/api/auth/me':
      return jsonResponse({'user': userJson()});
    case '/api/markets':
      return catalogResponse(markets ?? _seedStyleMarkets());
    default:
      return defaultCatalog(request);
  }
}

Future<void> _openRenderMarketSelection(
  WidgetTester tester, {
  required MarketLocationService locationService,
  List<String>? calls,
  List<Map<String, dynamic>>? markets,
}) async {
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(
    buildRenderUi(
      clientFactory: () => MockClient(
        (r) async => _renderHandler(r, calls: calls, markets: markets),
      ),
      locationService: locationService,
    ),
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const ValueKey('login_email')));
  await tester.enterText(
    find.byKey(const ValueKey('login_email')),
    userJson()['email'] as String,
  );
  await tester.ensureVisible(find.byKey(const ValueKey('login_password')));
  await tester.enterText(
    find.byKey(const ValueKey('login_password')),
    'test-only-value',
  );
  await tester.pumpAndSettle();
  await tapKey(tester, 'login_submit');
  expect(find.byType(ApiSessionPage), findsOneWidget);
  await tapKey(tester, 'api_choose_market');
  expect(find.byType(MarketSelectionPage), findsOneWidget);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'Market.fromJson đọc tọa độ số/chuỗi và giữ chợ khi thiếu/sai tọa độ',
    () {
      final fromStrings = Market.fromJson({
        ...marketJson(id: _benThanhId),
        'latitude': ' 10.7725000 ',
        'longitude': '106.6980000',
      });
      expect(fromStrings.hasCoordinates, isTrue);
      expect(fromStrings.latitude, closeTo(10.7725, 1e-6));
      expect(fromStrings.longitude, closeTo(106.698, 1e-6));

      final fromNums = Market.fromJson({
        ...marketJson(id: _tanDinhId),
        'latitude': 10.79,
        'longitude': 106.69,
      });
      expect(fromNums.hasCoordinates, isTrue);

      final missingBoth = Market.fromJson({
        ...marketJson(id: _binhTayId),
        'latitude': null,
        'longitude': null,
      });
      expect(missingBoth.hasCoordinates, isFalse);
      expect(missingBoth.latitude, isNull);
      expect(missingBoth.longitude, isNull);

      final invalidPatches = <Map<String, Object?>>[
        {'latitude': 10.77, 'longitude': null},
        {'latitude': null, 'longitude': 106.69},
        {'latitude': 90.1, 'longitude': 106.69},
        {'latitude': -90.1, 'longitude': 106.69},
        {'latitude': 10.77, 'longitude': 180.1},
        {'latitude': 10.77, 'longitude': -180.1},
        {'latitude': 'abc', 'longitude': '106.69'},
        {'latitude': '1e1', 'longitude': '106.69'},
        {'latitude': double.nan, 'longitude': 106.69},
        {'latitude': double.infinity, 'longitude': 106.69},
        {'latitude': true, 'longitude': 106.69},
      ];
      for (final patch in invalidPatches) {
        final m = Market.fromJson({...marketJson(id: _badCoordId), ...patch});
        expect(m.hasCoordinates, isFalse, reason: '$patch');
        expect(m.latitude, isNull, reason: '$patch');
        expect(m.longitude, isNull, reason: '$patch');
      }
    },
  );

  test('Haversine, sắp xếp chợ gần nhất và định dạng khoảng cách', () {
    final markets = [
      for (final row in _seedStyleMarkets()) Market.fromJson(row),
    ];

    final nearBenThanh = rankMarketsByDistance(
      markets,
      const GeoPoint(latitude: 10.7720, longitude: 106.6985),
    );
    expect(nearBenThanh.map((e) => e.market.id).toList(), [
      _benThanhId,
      _tanDinhId,
      _binhTayId,
      _badCoordId,
    ]);
    expect(nearBenThanh[0].isNearest, isTrue);
    expect(nearBenThanh[0].distanceMeters!, lessThan(150));
    expect(nearBenThanh[1].isNearest, isFalse);
    expect(nearBenThanh[1].distanceMeters!, greaterThan(1500));
    expect(nearBenThanh[2].distanceMeters, isNull);
    expect(nearBenThanh[3].distanceMeters, isNull);

    final nearTanDinh = rankMarketsByDistance(
      markets,
      const GeoPoint(latitude: 10.7905, longitude: 106.6905),
    );
    expect(nearTanDinh.first.market.id, _tanDinhId);
    expect(nearTanDinh.first.isNearest, isTrue);

    // Hòa khoảng cách giữ thứ tự gốc.
    final tied = rankMarketsByDistance(const [
      Market(
        id: 'm1',
        name: 'Chợ A',
        address: 'A',
        latitude: 10.77,
        longitude: 106.70,
      ),
      Market(
        id: 'm2',
        name: 'Chợ B',
        address: 'B',
        latitude: 10.77,
        longitude: 106.70,
      ),
    ], const GeoPoint(latitude: 10.78, longitude: 106.70));
    expect(tied.map((e) => e.market.id).toList(), ['m1', 'm2']);
    expect(tied.first.isNearest, isTrue);
    expect(tied.last.isNearest, isFalse);

    // Không có chợ nào có tọa độ.
    final noCoords = rankMarketsByDistance(const [
      Market(id: 'm1', name: 'Chợ A', address: 'A'),
      Market(id: 'm2', name: 'Chợ B', address: 'B'),
    ], const GeoPoint(latitude: 10.77, longitude: 106.70));
    expect(
      noCoords.every((e) => !e.isNearest && e.distanceMeters == null),
      isTrue,
    );

    expect(formatApproxDistance(320), '~320 m');
    expect(formatApproxDistance(995), '~1,0 km');
    expect(formatApproxDistance(2140), '~2,1 km');
  });

  testWidgets(
    'Render UI: không tự xin vị trí khi mở, bấm Tìm chợ gần tôi sắp xếp cục bộ, không gửi thêm HTTP, chọn được chợ thiếu tọa độ',
    (tester) async {
      final calls = <String>[];
      final location = _FakeLocationService(
        () async => const MarketLocationResult.ok(
          GeoPoint(latitude: 10.7905, longitude: 106.6905),
        ),
      );

      await _openRenderMarketSelection(
        tester,
        locationService: location,
        calls: calls,
      );

      expect(location.calls, 0);
      expect(find.byKey(const ValueKey('find_nearest_market')), findsOneWidget);
      expect(find.text('Tìm chợ gần tôi'), findsOneWidget);
      expect(find.byKey(const ValueKey('nearest_market_badge')), findsNothing);
      expect(calls, [
        'GET /health',
        'POST /api/auth/login',
        'GET /api/auth/me',
        'GET /api/markets',
      ]);

      await tapKey(tester, 'find_nearest_market');

      expect(location.calls, 1);
      // Không gửi tọa độ hay bất kỳ request nào ra mạng khi định vị.
      expect(calls, [
        'GET /health',
        'POST /api/auth/login',
        'GET /api/auth/me',
        'GET /api/markets',
      ]);
      // Không tự chọn chợ; vẫn ở MarketSelectionPage.
      expect(find.byType(MarketSelectionPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('nearest_market_badge')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('nearest_market_status')),
        findsOneWidget,
      );

      // Chợ Tân Định nằm trên Chợ Bến Thành; Chợ Bình Tây ở dưới cùng và vẫn chọn được.
      final tanDinhY = tester
          .getTopLeft(find.byKey(const ValueKey('market_$_tanDinhId')))
          .dy;
      final benThanhY = tester
          .getTopLeft(find.byKey(const ValueKey('market_$_benThanhId')))
          .dy;
      expect(tanDinhY, lessThan(benThanhY));

      final list = find.byKey(const ValueKey('market_list'));
      final scrollable = find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('market_$_binhTayId')),
        200,
        scrollable: scrollable,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('market_$_binhTayId')),
          matching: find.text('Chưa có tọa độ · vẫn chọn được'),
        ),
        findsOneWidget,
      );

      await tapKey(tester, 'market_$_binhTayId');
      expect(find.byType(MarketSelectionPage), findsNothing);
      expect(find.text('Chợ Bình Tây'), findsOneWidget);

      // Mở lại chọn chợ không còn giữ tọa độ phiên cũ trong bộ nhớ.
      await tapKey(tester, 'api_choose_market');
      expect(find.byKey(const ValueKey('nearest_market_badge')), findsNothing);
      expect(find.byKey(const ValueKey('nearest_market_status')), findsNothing);
      expect(location.calls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  for (final scenario in {
    'từ chối quyền': MarketLocationStatus.permissionDenied,
    'chặn quyền vĩnh viễn': MarketLocationStatus.permissionDeniedForever,
    'tắt dịch vụ vị trí': MarketLocationStatus.serviceDisabled,
    'quá thời gian chờ': MarketLocationStatus.timeout,
    'lỗi không khả dụng': MarketLocationStatus.unavailable,
  }.entries) {
    testWidgets('Render UI fallback chọn thủ công khi ${scenario.key}', (
      tester,
    ) async {
      final calls = <String>[];
      final location = _FakeLocationService(
        () async => MarketLocationResult.failure(scenario.value),
      );

      await _openRenderMarketSelection(
        tester,
        locationService: location,
        calls: calls,
      );
      await tapKey(tester, 'find_nearest_market');

      expect(location.calls, 1);
      expect(
        find.byKey(const ValueKey('nearest_market_status')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('nearest_market_badge')), findsNothing);

      // Vẫn chọn thủ công bình thường.
      await tapKey(tester, 'market_$_benThanhId');
      expect(find.text('Chợ Bến Thành'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Render UI xử lý khi toàn bộ chợ thiếu tọa độ hoặc service định vị ném lỗi',
    (tester) async {
      final noCoordLocation = _FakeLocationService(
        () async => const MarketLocationResult.ok(
          GeoPoint(latitude: 10.7725, longitude: 106.6980),
        ),
      );
      await _openRenderMarketSelection(
        tester,
        locationService: noCoordLocation,
        markets: [
          {
            'id': _binhTayId,
            'name': 'Chợ Bình Tây',
            'address': 'Quận 6',
            'status': 'active',
            'latitude': null,
            'longitude': null,
          },
        ],
      );
      await tapKey(tester, 'find_nearest_market');
      expect(
        find.textContaining('Các chợ hiện chưa có tọa độ'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('nearest_market_badge')), findsNothing);
      await tapKey(tester, 'market_$_binhTayId');
      expect(find.text('Chợ Bình Tây'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      final throwingLocation = _FakeLocationService(
        () async => throw StateError('gps error'),
      );
      await _openRenderMarketSelection(
        tester,
        locationService: throwingLocation,
      );
      await tapKey(tester, 'find_nearest_market');
      expect(
        find.byKey(const ValueKey('nearest_market_status')),
        findsOneWidget,
      );
      await tapKey(tester, 'market_$_tanDinhId');
      expect(find.text('Chợ Tân Định'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Render UI khóa bấm lặp khi đang định vị, cho Back/chọn thủ công và an toàn màn nhỏ',
    (tester) async {
      setSmallScreen(tester);
      final pending = Completer<MarketLocationResult>();
      final location = _FakeLocationService(() => pending.future);

      await _openRenderMarketSelection(tester, locationService: location);

      await tester.tap(find.byKey(const ValueKey('find_nearest_market')));
      await tester.pump();
      expect(location.calls, 1);
      expect(
        tester
            .widget<ButtonStyleButton>(
              find.byKey(const ValueKey('find_nearest_market')),
            )
            .onPressed,
        isNull,
      );

      // Xoay ngang màn nhỏ 568x320 khi đang chờ định vị không overflow.
      tester.view.physicalSize = const Size(568, 320);
      await tester.pump();
      expect(tester.takeException(), isNull);

      // Người dùng vẫn chọn thủ công ngay cả khi vị trí đang chờ.
      final list = find.byKey(const ValueKey('market_list'));
      final scrollable = find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('market_$_benThanhId')),
        180,
        scrollable: scrollable,
      );
      await tester.tap(find.byKey(const ValueKey('market_$_benThanhId')));
      await tester.pumpAndSettle();
      expect(find.text('Chợ Bến Thành'), findsOneWidget);

      // Kết quả định vị về muộn sau khi rời trang không gây lỗi.
      pending.complete(
        const MarketLocationResult.ok(
          GeoPoint(latitude: 10.7725, longitude: 106.6980),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Demo giữ nguyên chọn thủ công, không hiển thị nút Tìm chợ gần tôi',
    (tester) async {
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();
      await tapKey(tester, 'open_market_demo');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('find_nearest_market')), findsNothing);
      expect(find.byKey(const ValueKey('nearest_market_panel')), findsNothing);
      expect(find.text('Chợ Bình Minh'), findsOneWidget);
    },
  );

  group('GeolocatorMarketLocationService trên Android với quyền coarse', () {
    late GeolocatorPlatform originalPlatform;

    setUp(() {
      originalPlatform = GeolocatorPlatform.instance;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      GeolocatorMarketLocationService.resetPreciseUpgradePromptForTest();
    });

    tearDown(() {
      GeolocatorPlatform.instance = originalPlatform;
      debugDefaultTargetPlatformOverride = null;
    });

    test(
      'Thử Fused 5s rồi LocationManager 7s, nhận vị trí đệm ở biên 60s khi cả hai quá hạn',
      () async {
        final now = DateTime.utc(2026, 12, 25, 14, 0);
        final stub = _StubGeolocatorPlatform(
          onGetCurrentPosition: (_) => throw TimeoutException('wait timeout'),
          onGetLastKnownPosition: (forceManager) async {
            if (!forceManager) return null;
            return _stubPosition(
              latitude: 10.7720,
              longitude: 106.6985,
              timestamp: now.subtract(const Duration(seconds: 60)),
            );
          },
        );
        GeolocatorPlatform.instance = stub;

        final service = GeolocatorMarketLocationService(clock: () => now);
        final result = await service.getApproximateLocation();

        expect(result.isSuccess, isTrue);
        expect(result.point!.latitude, closeTo(10.7720, 1e-6));
        expect(result.point!.longitude, closeTo(106.6985, 1e-6));
        expect(stub.currentCalls, hasLength(2));
        final primary = stub.currentCalls[0]! as AndroidSettings;
        final fallback = stub.currentCalls[1]! as AndroidSettings;
        expect(primary.accuracy, LocationAccuracy.medium);
        expect(primary.forceLocationManager, isFalse);
        expect(primary.intervalDuration, const Duration(seconds: 1));
        expect(primary.maxUpdateAge, const Duration(seconds: 60));
        expect(primary.timeLimit, const Duration(seconds: 5));
        expect(fallback.accuracy, LocationAccuracy.high);
        expect(fallback.forceLocationManager, isTrue);
        expect(fallback.intervalDuration, const Duration(seconds: 1));
        expect(fallback.maxUpdateAge, const Duration(seconds: 60));
        expect(fallback.timeLimit, const Duration(seconds: 7));
        expect(stub.lastKnownCalls, [false, true]);
      },
    );

    test(
      'Thành công ngay ở lượt balanced (medium) hoặc lượt dự phòng high mà không cần đọc bộ nhớ đệm',
      () async {
        final now = DateTime.utc(2026, 12, 25, 14, 0);
        final primaryOk = _StubGeolocatorPlatform(
          onGetCurrentPosition: (_) async => _stubPosition(
            latitude: 10.7720,
            longitude: 106.6985,
            timestamp: now,
          ),
        );
        GeolocatorPlatform.instance = primaryOk;
        final r1 = await GeolocatorMarketLocationService(
          clock: () => now,
        ).getApproximateLocation();
        expect(r1.isSuccess, isTrue);
        expect(primaryOk.currentCalls, hasLength(1));
        expect(
          (primaryOk.currentCalls.single! as AndroidSettings).accuracy,
          LocationAccuracy.medium,
        );
        expect(primaryOk.lastKnownCalls, isEmpty);

        final fallbackOk = _StubGeolocatorPlatform(
          onGetCurrentPosition: (settings) async {
            final android = settings! as AndroidSettings;
            if (android.accuracy == LocationAccuracy.medium) {
              throw TimeoutException('balanced timeout');
            }
            return _stubPosition(
              latitude: 10.7905,
              longitude: 106.6905,
              timestamp: now,
            );
          },
        );
        GeolocatorPlatform.instance = fallbackOk;
        final r2 = await GeolocatorMarketLocationService(
          clock: () => now,
        ).getApproximateLocation();
        expect(r2.isSuccess, isTrue);
        expect(r2.point!.latitude, closeTo(10.7905, 1e-6));
        expect(fallbackOk.currentCalls, hasLength(2));
        expect(fallbackOk.lastKnownCalls, isEmpty);
      },
    );

    test(
      'LocationManager bị từ chối nguồn GPS vẫn chuyển sang bộ nhớ đệm còn mới',
      () async {
        final now = DateTime.utc(2026, 12, 25, 14, 0);
        final stub = _StubGeolocatorPlatform(
          onGetCurrentPosition: (settings) async {
            final android = settings! as AndroidSettings;
            if (android.accuracy == LocationAccuracy.medium) {
              throw TimeoutException('balanced timeout');
            }
            throw PlatformException(code: 'error', message: 'fine required');
          },
          onGetLastKnownPosition: (forceManager) async => _stubPosition(
            latitude: 10.7720,
            longitude: 106.6985,
            timestamp: now.subtract(const Duration(seconds: 20)),
          ),
        );
        GeolocatorPlatform.instance = stub;

        final result = await GeolocatorMarketLocationService(
          clock: () => now,
        ).getApproximateLocation();
        expect(result.isSuccess, isTrue);
        expect(stub.currentCalls, hasLength(2));
        expect(stub.lastKnownCalls, [false]);
      },
    );

    test(
      'Ưu tiên bộ nhớ đệm Fused còn mới (<= 60s) trước khi hỏi LocationManager',
      () async {
        final now = DateTime.utc(2026, 12, 25, 14, 0);
        final stub = _StubGeolocatorPlatform(
          onGetCurrentPosition: (_) => throw TimeoutException('low power wait'),
          onGetLastKnownPosition: (forceManager) async => _stubPosition(
            latitude: 10.7905,
            longitude: 106.6905,
            timestamp: now.subtract(const Duration(seconds: 30)),
          ),
        );
        GeolocatorPlatform.instance = stub;

        final service = GeolocatorMarketLocationService(clock: () => now);
        final result = await service.getApproximateLocation();

        expect(result.isSuccess, isTrue);
        expect(result.point!.latitude, closeTo(10.7905, 1e-6));
        expect(stub.lastKnownCalls, [false]);
      },
    );

    test(
      'Từ chối vị trí đệm quá 60s hoặc có timestamp tương lai và trả về timeout',
      () async {
        final now = DateTime.utc(2026, 12, 25, 14, 0);
        for (final badTimestamp in [
          now.subtract(const Duration(seconds: 61)),
          now.add(const Duration(seconds: 1)),
        ]) {
          final stub = _StubGeolocatorPlatform(
            onGetCurrentPosition: (_) =>
                throw TimeoutException('low power wait'),
            onGetLastKnownPosition: (forceManager) async => _stubPosition(
              latitude: 10.7720,
              longitude: 106.6985,
              timestamp: badTimestamp,
            ),
          );
          GeolocatorPlatform.instance = stub;

          final service = GeolocatorMarketLocationService(clock: () => now);
          final result = await service.getApproximateLocation();

          expect(
            result.status,
            MarketLocationStatus.timeout,
            reason: '$badTimestamp',
          );
          expect(result.point, isNull);
          expect(stub.lastKnownCalls, [false, true]);
        }
      },
    );

    test(
      'Tắt dịch vụ, từ chối quyền hoặc timeout trước khi xác minh quyền đều dừng ngay, không fallback bộ nhớ đệm',
      () async {
        final disabled = _StubGeolocatorPlatform(serviceEnabled: false);
        GeolocatorPlatform.instance = disabled;
        const service = GeolocatorMarketLocationService();
        expect(
          (await service.getApproximateLocation()).status,
          MarketLocationStatus.serviceDisabled,
        );
        expect(disabled.currentCalls, isEmpty);
        expect(disabled.lastKnownCalls, isEmpty);

        final denied = _StubGeolocatorPlatform(
          permission: LocationPermission.denied,
        );
        GeolocatorPlatform.instance = denied;
        expect(
          (await service.getApproximateLocation()).status,
          MarketLocationStatus.permissionDenied,
        );
        expect(denied.currentCalls, isEmpty);
        expect(denied.lastKnownCalls, isEmpty);

        final permTimeout = _StubGeolocatorPlatform(
          onCheckPermission: () => throw TimeoutException('permission timeout'),
          onGetLastKnownPosition: (_) async => _stubPosition(
            latitude: 10.7720,
            longitude: 106.6985,
            timestamp: DateTime.now().toUtc(),
          ),
        );
        GeolocatorPlatform.instance = permTimeout;
        expect(
          (await service.getApproximateLocation()).status,
          MarketLocationStatus.timeout,
        );
        expect(permTimeout.currentCalls, isEmpty);
        expect(permTimeout.lastKnownCalls, isEmpty);
      },
    );

    test(
      'Dịch vụ hoặc quyền vị trí không phản hồi: trả timeout đúng hạn thay vì treo, không gọi lấy vị trí/bộ nhớ đệm',
      () async {
        const service = GeolocatorMarketLocationService(
          preflightTimeout: Duration(milliseconds: 40),
        );

        final serviceHang = _StubGeolocatorPlatform(
          onServiceEnabled: () => Completer<bool>().future,
        );
        GeolocatorPlatform.instance = serviceHang;
        final sw1 = Stopwatch()..start();
        final r1 = await service.getApproximateLocation();
        expect(r1.status, MarketLocationStatus.timeout);
        expect(sw1.elapsedMilliseconds, lessThan(2000));
        expect(serviceHang.currentCalls, isEmpty);
        expect(serviceHang.lastKnownCalls, isEmpty);

        final permHang = _StubGeolocatorPlatform(
          onCheckPermission: () => Completer<LocationPermission>().future,
        );
        GeolocatorPlatform.instance = permHang;
        final sw2 = Stopwatch()..start();
        final r2 = await service.getApproximateLocation();
        expect(r2.status, MarketLocationStatus.timeout);
        expect(sw2.elapsedMilliseconds, lessThan(2000));
        expect(permHang.currentCalls, isEmpty);
        expect(permHang.lastKnownCalls, isEmpty);
      },
    );

    test(
      'Lỗi nền tảng ở Fused vẫn chuyển sang LocationManager, rồi bộ nhớ đệm còn mới, hoặc trả unavailable khi cả hai lỗi không phải timeout',
      () async {
        final now = DateTime.utc(2026, 12, 25, 14, 0);

        // 1. Fused PlatformException -> LocationManager thành công.
        final lmFallbackOk = _StubGeolocatorPlatform(
          onGetCurrentPosition: (settings) async {
            final android = settings! as AndroidSettings;
            if (!android.forceLocationManager) {
              throw PlatformException(code: 'GMS_ERROR', message: 'gms fail');
            }
            return _stubPosition(
              latitude: 10.7720,
              longitude: 106.6985,
              timestamp: now,
            );
          },
        );
        GeolocatorPlatform.instance = lmFallbackOk;
        final ok = await GeolocatorMarketLocationService(
          clock: () => now,
        ).getApproximateLocation();
        expect(ok.isSuccess, isTrue);
        expect(lmFallbackOk.currentCalls, hasLength(2));
        expect(lmFallbackOk.lastKnownCalls, isEmpty);

        // 2. Cả Fused và LocationManager đều PlatformException, không có đệm -> unavailable (không báo nhầm timeout).
        final bothError = _StubGeolocatorPlatform(
          onGetCurrentPosition: (_) =>
              throw PlatformException(code: 'NO_PROVIDER', message: 'fail'),
        );
        GeolocatorPlatform.instance = bothError;
        final fail = await GeolocatorMarketLocationService(
          clock: () => now,
        ).getApproximateLocation();
        expect(fail.status, MarketLocationStatus.unavailable);
        expect(bothError.currentCalls, hasLength(2));
        expect(bothError.lastKnownCalls, [false, true]);
      },
    );

    test(
      'Khi đã có quyền chính xác (precise), ưu tiên Fused LocationAccuracy.high ngay lượt đầu; nếu đang reduced chỉ xin nâng cấp tối đa 1 lần',
      () async {
        final now = DateTime.utc(2026, 12, 25, 14, 0);

        // 1. Đã có precise -> Fused dùng LocationAccuracy.high ngay lượt đầu, không gọi requestPermission.
        final preciseStub = _StubGeolocatorPlatform(
          onGetLocationAccuracy: () async => LocationAccuracyStatus.precise,
          onGetCurrentPosition: (_) async => _stubPosition(
            latitude: 10.7720,
            longitude: 106.6985,
            timestamp: now,
          ),
        );
        GeolocatorPlatform.instance = preciseStub;
        final rPrecise = await GeolocatorMarketLocationService(
          clock: () => now,
        ).getApproximateLocation();
        expect(rPrecise.isSuccess, isTrue);
        expect(preciseStub.requestPermissionCalls, 0);
        expect(preciseStub.currentCalls, hasLength(1));
        expect(
          (preciseStub.currentCalls.single! as AndroidSettings).accuracy,
          LocationAccuracy.high,
        );

        // 2. Đang reduced -> hỏi nâng cấp đúng 1 lần; người dùng giữ reduced thì lượt 2 không hỏi lặp.
        GeolocatorMarketLocationService.resetPreciseUpgradePromptForTest();
        final reducedStub = _StubGeolocatorPlatform(
          onGetLocationAccuracy: () async => LocationAccuracyStatus.reduced,
          onGetCurrentPosition: (_) async => _stubPosition(
            latitude: 10.7720,
            longitude: 106.6985,
            timestamp: now,
          ),
        );
        GeolocatorPlatform.instance = reducedStub;
        await GeolocatorMarketLocationService(
          clock: () => now,
        ).getApproximateLocation();
        await GeolocatorMarketLocationService(
          clock: () => now,
        ).getApproximateLocation();
        expect(reducedStub.requestPermissionCalls, 1);
        expect(
          (reducedStub.currentCalls.first! as AndroidSettings).accuracy,
          LocationAccuracy.medium,
        );

        // 3. Đang reduced -> người dùng đồng ý nâng cấp lên precise -> lượt đầu dùng ngay high.
        GeolocatorMarketLocationService.resetPreciseUpgradePromptForTest();
        var accuracy = LocationAccuracyStatus.reduced;
        final upgradeStub = _StubGeolocatorPlatform(
          onGetLocationAccuracy: () async => accuracy,
          onRequestPermission: () async {
            accuracy = LocationAccuracyStatus.precise;
            return LocationPermission.whileInUse;
          },
          onGetCurrentPosition: (_) async => _stubPosition(
            latitude: 10.7905,
            longitude: 106.6905,
            timestamp: now,
          ),
        );
        GeolocatorPlatform.instance = upgradeStub;
        final rUpgraded = await GeolocatorMarketLocationService(
          clock: () => now,
        ).getApproximateLocation();
        expect(rUpgraded.isSuccess, isTrue);
        expect(upgradeStub.requestPermissionCalls, 1);
        expect(
          (upgradeStub.currentCalls.single! as AndroidSettings).accuracy,
          LocationAccuracy.high,
        );
      },
    );
  });

  testWidgets(
    'Render UI: timeout -> bấm thử lại ẩn lỗi cũ khi đang chờ -> thành công -> thử lại tắt GPS xóa gợi ý cũ, giữ xác nhận đổi chợ có giỏ',
    (tester) async {
      final retryGate = Completer<MarketLocationResult>();
      var step = 0;
      final location = _FakeLocationService(() {
        step++;
        if (step == 1) {
          return Future.value(
            const MarketLocationResult.failure(MarketLocationStatus.timeout),
          );
        }
        if (step == 2) return retryGate.future;
        return Future.value(
          const MarketLocationResult.failure(
            MarketLocationStatus.serviceDisabled,
          ),
        );
      });

      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/health') {
          return jsonResponse({
            'thanhCong': true,
            'duLieu': {'trangThai': 'OK'},
          });
        }
        if (path == '/api/auth/login') {
          return jsonResponse({'token': fixtureToken, 'user': userJson()});
        }
        if (path == '/api/auth/me') {
          return jsonResponse({'user': userJson()});
        }
        if (path == '/api/markets') {
          return catalogResponse(_seedStyleMarkets());
        }
        if (path == '/api/products') {
          return productPageResponse([
            productJson(
              id: productOne,
              marketId: _benThanhId,
              stallId: stallOne,
              name: 'Cà rốt Đà Lạt',
              price: '28000.00',
              stock: 5,
            ),
          ]);
        }
        return defaultCatalog(request);
      });

      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        buildRenderUi(clientFactory: () => client, locationService: location),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('login_email')),
        'khach@dichoho.vn',
      );
      await tester.enterText(
        find.byKey(const ValueKey('login_password')),
        'matkhau123',
      );
      await tapKey(tester, 'login_submit');
      await tapKey(tester, 'api_choose_market');

      // Lượt 1: timeout.
      await tapKey(tester, 'find_nearest_market');
      expect(find.textContaining('quá thời gian chờ'), findsOneWidget);
      expect(find.byKey(const ValueKey('nearest_market_badge')), findsNothing);

      // Lượt 2 (thử lại): đang chờ thì xóa banner lỗi cũ, khóa nút chống bấm trùng.
      await tester.tap(find.byKey(const ValueKey('find_nearest_market')));
      await tester.pump();
      expect(find.text('Đang lấy vị trí…'), findsOneWidget);
      expect(find.byKey(const ValueKey('nearest_market_status')), findsNothing);

      retryGate.complete(
        const MarketLocationResult.ok(
          GeoPoint(latitude: 10.7905, longitude: 106.6905),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('nearest_market_badge')),
        findsOneWidget,
      );

      // Lượt 3: tắt dịch vụ vị trí -> xóa huy hiệu Gần nhất cũ và hiện đúng thông báo tắt vị trí.
      await tapKey(tester, 'find_nearest_market');
      expect(find.byKey(const ValueKey('nearest_market_badge')), findsNothing);
      expect(find.textContaining('Dịch vụ vị trí đang tắt'), findsOneWidget);

      // Chọn Chợ Bến Thành, thêm nhanh 1 món vào giỏ, bấm Đổi chợ -> chọn Chợ Tân Định vẫn hỏi xác nhận giỏ.
      await tapKey(tester, 'market_$_benThanhId');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('quick_add_product_$productOne')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'quick_add_product_$productOne');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('api_choose_market')),
        -220,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$_tanDinhId');
      expect(
        find.byKey(const ValueKey('confirm_market_change')),
        findsOneWidget,
      );
      await tapKey(tester, 'confirm_market_change');
      expect(find.text('Chợ Tân Định'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('open_cart')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
