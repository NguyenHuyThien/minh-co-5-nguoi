import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../utils/market_distance.dart';

enum MarketLocationStatus {
  ok,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  timeout,
  unavailable,
}

class MarketLocationResult {
  const MarketLocationResult.ok(GeoPoint this.point)
    : status = MarketLocationStatus.ok;

  const MarketLocationResult.failure(this.status) : point = null;

  final MarketLocationStatus status;
  final GeoPoint? point;

  bool get isSuccess => status == MarketLocationStatus.ok && point != null;
}

abstract class MarketLocationService {
  // Lấy vị trí gần đúng một lần khi người dùng bấm; không theo dõi nền,
  // không lưu xuống đĩa và không gửi ra mạng.
  Future<MarketLocationResult> getApproximateLocation();
}

class GeolocatorMarketLocationService implements MarketLocationService {
  const GeolocatorMarketLocationService({
    this.timeout = const Duration(seconds: 12),
    this.maxLastKnownAge = const Duration(seconds: 60),
    this.preflightTimeout = const Duration(seconds: 8),
    DateTime Function()? clock,
  }) : _clock = clock;

  final Duration timeout;
  final Duration maxLastKnownAge;
  // Giới hạn riêng cho bước kiểm tra dịch vụ/quyền (không gồm hộp thoại xin
  // quyền do người dùng thao tác) để nút không kẹt "Đang lấy vị trí…" mãi
  // nếu dịch vụ vị trí hệ thống không phản hồi.
  final Duration preflightTimeout;
  final DateTime Function()? _clock;

  static const Duration _lastKnownTimeout = Duration(seconds: 3);
  static const Duration _activeInterval = Duration(seconds: 1);

  // Chỉ hỏi nâng cấp từ vị trí gần đúng sang chính xác tối đa một lần mỗi
  // phiên chạy để tránh lặp hộp thoại nếu người dùng chủ động giữ mức gần đúng.
  static bool _requestedPreciseUpgrade = false;

  @visibleForTesting
  static void resetPreciseUpgradePromptForTest() {
    _requestedPreciseUpgrade = false;
  }

  DateTime _nowUtc() => (_clock?.call() ?? DateTime.now()).toUtc();

  LocationSettings _buildSettings({
    required LocationAccuracy accuracy,
    required Duration timeLimit,
    bool forceAndroidLocationManager = false,
  }) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: accuracy,
        forceLocationManager: forceAndroidLocationManager,
        intervalDuration: _activeInterval,
        maxUpdateAge: maxLastKnownAge,
        timeLimit: timeLimit,
      );
    }
    return LocationSettings(accuracy: accuracy, timeLimit: timeLimit);
  }

  Future<LocationAccuracyStatus?> _tryGetLocationAccuracy() async {
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      return await Geolocator.getLocationAccuracy().timeout(preflightTimeout);
    } catch (_) {
      return null;
    }
  }

  // Nếu Google Play services quá hạn hoặc lỗi nền tảng, hỏi LocationManager
  // của Android trong phần thời gian còn lại. Khi đã có quyền vị trí chính xác
  // (Android 12+), ưu tiên mức high ngay lượt đầu để bật GNSS khi thiếu mạng.
  Future<({Position? position, bool timedOut})>
  _getCurrentPositionWithFallback({bool preciseGranted = false}) async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: _buildSettings(
            accuracy: LocationAccuracy.low,
            timeLimit: timeout,
          ),
        );
        return (position: pos, timedOut: false);
      } on TimeoutException {
        return (position: null, timedOut: true);
      }
    }

    final totalMs = timeout.inMilliseconds;
    final primaryMs = totalMs >= 2 ? (totalMs * 5) ~/ 12 : totalMs;
    final effectivePrimaryMs = primaryMs > 0 ? primaryMs : totalMs;
    final fallbackMs = totalMs - effectivePrimaryMs;

    var timedOut = false;
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: _buildSettings(
          accuracy: preciseGranted
              ? LocationAccuracy.high
              : LocationAccuracy.medium,
          timeLimit: Duration(milliseconds: effectivePrimaryMs),
        ),
      );
      return (position: pos, timedOut: false);
    } on TimeoutException {
      timedOut = true;
    } on PlatformException {
      // Dịch vụ Fused/Google Play Services gặp lỗi tạm thời; tiếp tục thử
      // LocationManager rồi kiểm tra vị trí đệm còn mới.
    }

    final effectiveFallbackMs = fallbackMs > 0 ? fallbackMs : totalMs;
    if (effectiveFallbackMs <= 0) {
      return (position: null, timedOut: timedOut);
    }
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: _buildSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(milliseconds: effectiveFallbackMs),
          forceAndroidLocationManager: true,
        ),
      );
      return (position: pos, timedOut: false);
    } on TimeoutException {
      return (position: null, timedOut: true);
    } on PermissionDeniedException {
      // Quyền gần đúng đã được xác minh; chuyển sang kiểm tra bộ nhớ đệm.
      return (position: null, timedOut: timedOut);
    } on PlatformException {
      // Android cũ có thể từ chối nguồn GPS khi ứng dụng chỉ có quyền coarse.
      return (position: null, timedOut: timedOut);
    }
  }

  GeoPoint? _freshPoint(Position? position) {
    if (position == null) return null;
    final point = GeoPoint(
      latitude: position.latitude,
      longitude: position.longitude,
    );
    if (!point.isValid) return null;
    final age = _nowUtc().difference(position.timestamp.toUtc());
    if (age.isNegative || age > maxLastKnownAge) {
      return null;
    }
    return point;
  }

  // Sau khi các lượt lấy vị trí quá hạn, chỉ nhận vị trí đệm còn mới
  // ở mức coarse do hệ điều hành cung cấp.
  Future<GeoPoint?> _tryRecentLastKnown() async {
    try {
      final fused = await Geolocator.getLastKnownPosition(
        forceAndroidLocationManager: false,
      ).timeout(_lastKnownTimeout);
      final fusedPoint = _freshPoint(fused);
      if (fusedPoint != null) return fusedPoint;
    } catch (_) {
      // Tiếp tục kiểm tra bộ nhớ đệm LocationManager trên Android.
    }
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final manager = await Geolocator.getLastKnownPosition(
        forceAndroidLocationManager: true,
      ).timeout(_lastKnownTimeout);
      return _freshPoint(manager);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<MarketLocationResult> getApproximateLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled()
          .timeout(preflightTimeout);
      if (!serviceEnabled) {
        return const MarketLocationResult.failure(
          MarketLocationStatus.serviceDisabled,
        );
      }

      var permission = await Geolocator.checkPermission().timeout(
        preflightTimeout,
      );
      var askedPermissionNow = false;
      if (permission == LocationPermission.denied) {
        askedPermissionNow = true;
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        return const MarketLocationResult.failure(
          MarketLocationStatus.permissionDenied,
        );
      }
      if (permission == LocationPermission.deniedForever) {
        return const MarketLocationResult.failure(
          MarketLocationStatus.permissionDeniedForever,
        );
      }
      if (permission == LocationPermission.unableToDetermine) {
        return const MarketLocationResult.failure(
          MarketLocationStatus.unavailable,
        );
      }

      var accuracyStatus = await _tryGetLocationAccuracy();
      if (!askedPermissionNow &&
          accuracyStatus == LocationAccuracyStatus.reduced &&
          !_requestedPreciseUpgrade) {
        _requestedPreciseUpgrade = true;
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return const MarketLocationResult.failure(
            MarketLocationStatus.permissionDenied,
          );
        }
        if (permission == LocationPermission.deniedForever) {
          return const MarketLocationResult.failure(
            MarketLocationStatus.permissionDeniedForever,
          );
        }
        if (permission == LocationPermission.unableToDetermine) {
          return const MarketLocationResult.failure(
            MarketLocationStatus.unavailable,
          );
        }
        accuracyStatus = await _tryGetLocationAccuracy();
      }

      final (:position, :timedOut) = await _getCurrentPositionWithFallback(
        preciseGranted: accuracyStatus == LocationAccuracyStatus.precise,
      );
      if (position == null) {
        final cached = await _tryRecentLastKnown();
        if (cached != null) {
          return MarketLocationResult.ok(cached);
        }
        return MarketLocationResult.failure(
          timedOut
              ? MarketLocationStatus.timeout
              : MarketLocationStatus.unavailable,
        );
      }

      final point = GeoPoint(
        latitude: position.latitude,
        longitude: position.longitude,
      );
      if (!point.isValid) {
        return const MarketLocationResult.failure(
          MarketLocationStatus.unavailable,
        );
      }
      return MarketLocationResult.ok(point);
    } on TimeoutException {
      return const MarketLocationResult.failure(MarketLocationStatus.timeout);
    } on LocationServiceDisabledException {
      return const MarketLocationResult.failure(
        MarketLocationStatus.serviceDisabled,
      );
    } on PermissionDeniedException {
      return const MarketLocationResult.failure(
        MarketLocationStatus.permissionDenied,
      );
    } catch (_) {
      return const MarketLocationResult.failure(
        MarketLocationStatus.unavailable,
      );
    }
  }
}
