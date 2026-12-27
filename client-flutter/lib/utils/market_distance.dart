import 'dart:math' as math;

import '../models/market.dart';

class GeoPoint {
  const GeoPoint({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;

  bool get isValid =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;
}

class RankedMarket {
  const RankedMarket({
    required this.market,
    this.distanceMeters,
    this.isNearest = false,
  });

  final Market market;
  final double? distanceMeters;
  final bool isNearest;
}

const double _earthRadiusMeters = 6371000.0;

double _radians(double degrees) => degrees * math.pi / 180.0;

// Khoảng cách đường chim bay (Haversine) tính cục bộ trên thiết bị, không phải
// quãng đường giao thông thực tế.
double haversineMeters(GeoPoint from, GeoPoint to) {
  final dLat = _radians(to.latitude - from.latitude);
  final dLng = _radians(to.longitude - from.longitude);
  final lat1 = _radians(from.latitude);
  final lat2 = _radians(to.latitude);
  final sinHalfLat = math.sin(dLat / 2);
  final sinHalfLng = math.sin(dLng / 2);
  final a =
      sinHalfLat * sinHalfLat +
      math.cos(lat1) * math.cos(lat2) * sinHalfLng * sinHalfLng;
  final clamped = a.clamp(0.0, 1.0);
  final c = 2 * math.atan2(math.sqrt(clamped), math.sqrt(1 - clamped));
  return _earthRadiusMeters * c;
}

// Sắp xếp chợ có tọa độ hợp lệ theo khoảng cách tăng dần; chợ thiếu hoặc sai
// tọa độ giữ ở cuối theo thứ tự gốc để người dùng vẫn chọn thủ công được.
List<RankedMarket> rankMarketsByDistance(
  List<Market> markets,
  GeoPoint origin,
) {
  if (!origin.isValid) {
    return [for (final market in markets) RankedMarket(market: market)];
  }
  final scored =
      <({int index, Market market, double? distance})>[
        for (var i = 0; i < markets.length; i++)
          (
            index: i,
            market: markets[i],
            distance: markets[i].hasCoordinates
                ? haversineMeters(
                    origin,
                    GeoPoint(
                      latitude: markets[i].latitude!,
                      longitude: markets[i].longitude!,
                    ),
                  )
                : null,
          ),
      ]..sort((a, b) {
        final da = a.distance;
        final db = b.distance;
        if (da == null && db == null) return a.index.compareTo(b.index);
        if (da == null) return 1;
        if (db == null) return -1;
        final cmp = da.compareTo(db);
        return cmp != 0 ? cmp : a.index.compareTo(b.index);
      });

  return [
    for (var i = 0; i < scored.length; i++)
      RankedMarket(
        market: scored[i].market,
        distanceMeters: scored[i].distance,
        isNearest: i == 0 && scored[i].distance != null,
      ),
  ];
}

String formatApproxDistance(double meters) {
  final safeMeters = meters.isFinite && meters > 0 ? meters : 0.0;
  if (safeMeters < 995) {
    return '~${safeMeters.round()} m';
  }
  final km = (safeMeters / 1000).toStringAsFixed(1).replaceAll('.', ',');
  return '~$km km';
}
