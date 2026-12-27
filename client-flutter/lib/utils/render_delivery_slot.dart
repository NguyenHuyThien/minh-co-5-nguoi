/// Khung giờ giao hàng chuẩn UTC+7 cho luồng xác nhận đặt đơn Render UI.
/// Luôn tính theo lịch Việt Nam (UTC+7) độc lập múi giờ thiết bị và lưu mốc UTC
/// để gửi `deliverySlot` ISO UTC khớp `backend/src/services/order.service.js`.
class RenderDeliverySlot {
  RenderDeliverySlot({required DateTime startUtc, required DateTime endUtc})
    : startUtc = startUtc.toUtc(),
      endUtc = endUtc.toUtc();

  static const Duration vietnamOffset = Duration(hours: 7);
  static const Duration minLeadTime = Duration(minutes: 30);
  static const Duration windowDuration = Duration(hours: 2);
  static const List<int> defaultStartHoursVn = [8, 10, 14];

  final DateTime startUtc;
  final DateTime endUtc;

  DateTime get _startVn => startUtc.add(vietnamOffset);
  DateTime get _endVn => endUtc.add(vietnamOffset);

  static String _two(int value) => value.toString().padLeft(2, '0');

  /// Mã định danh ổn định theo giờ bắt đầu UTC+7 (ví dụ `2026-12-26T08:00+07:00`).
  String get id {
    final s = _startVn;
    return '${s.year}-${_two(s.month)}-${_two(s.day)}T${_two(s.hour)}:${_two(s.minute)}+07:00';
  }

  /// Chuỗi ISO UTC gửi vào trường `deliverySlot` của `POST /api/orders`.
  String get isoStartUtc => startUtc.toIso8601String();

  /// Mốc bắt đầu hiển thị theo giờ Việt Nam `dd/MM/yyyy HH:mm (giờ Việt Nam)`.
  String get serverStartLabel {
    final s = _startVn;
    return '${_two(s.day)}/${_two(s.month)}/${s.year} ${_two(s.hour)}:${_two(s.minute)} (giờ Việt Nam)';
  }

  /// Khoảng giờ ngắn gọn (ví dụ `26/12/2026 · 08:00–10:00`).
  String get windowLabel {
    final s = _startVn;
    final e = _endVn;
    return '${_two(s.day)}/${_two(s.month)}/${s.year} · '
        '${_two(s.hour)}:${_two(s.minute)}–${_two(e.hour)}:${_two(e.minute)}';
  }

  /// Khoảng giờ đầy đủ kèm ngày và giờ Việt Nam (ví dụ `26/12/2026 · 08:00–10:00 (giờ Việt Nam)`).
  String get windowLabelWithTimezone => '$windowLabel (giờ Việt Nam)';

  /// Nhãn thân thiện kèm Hôm nay / Ngày mai tính theo ngày giờ Việt Nam của [now].
  String labelFor(DateTime now) {
    final vnNow = now.toUtc().add(vietnamOffset);
    final todayVn = DateTime.utc(vnNow.year, vnNow.month, vnNow.day);
    final slotDayVn = DateTime.utc(_startVn.year, _startVn.month, _startVn.day);
    final diffDays = slotDayVn.difference(todayVn).inDays;
    final prefix = switch (diffDays) {
      0 => 'Hôm nay',
      1 => 'Ngày mai',
      _ => null,
    };
    if (prefix != null) {
      final s = _startVn;
      final e = _endVn;
      final dateText = '${_two(s.day)}/${_two(s.month)}/${s.year}';
      final rangeText =
          '${_two(s.hour)}:${_two(s.minute)}–${_two(e.hour)}:${_two(e.minute)}';
      return '$prefix ($dateText) · $rangeText (giờ Việt Nam)';
    }
    return windowLabelWithTimezone;
  }

  /// Khớp mốc `delivery_slot` từ máy chủ với lịch Render (UTC+7), kể cả đơn lịch sử.
  /// Chỉ khớp khi quy đổi sang UTC+7 có giờ đúng `08`, `10` hoặc `14` (theo [startHoursVn])
  /// và phút, giây, mili giây, micro giây đều bằng `0`. Trả về `null` nếu ngoài lịch.
  static RenderDeliverySlot? tryFromServerTimestamp(
    DateTime serverTimestamp, {
    List<int> startHoursVn = defaultStartHoursVn,
  }) {
    final startUtc = serverTimestamp.toUtc();
    final startVn = startUtc.add(vietnamOffset);
    if (!startHoursVn.contains(startVn.hour) ||
        startVn.minute != 0 ||
        startVn.second != 0 ||
        startVn.millisecond != 0 ||
        startVn.microsecond != 0) {
      return null;
    }
    return RenderDeliverySlot(
      startUtc: startUtc,
      endUtc: startUtc.add(windowDuration),
    );
  }

  /// Chỉ hợp lệ khi mốc bắt đầu cách [now] ít nhất 30 phút (đúng biên 30:00 vẫn chọn được).
  bool isSelectableAt(DateTime now) =>
      !startUtc.isBefore(now.toUtc().add(minLeadTime));

  /// Tạo danh sách khung giờ giao khả dụng theo UTC+7 trong [days] ngày kể từ [now].
  static List<RenderDeliverySlot> availableSlots(
    DateTime now, {
    int days = 2,
    List<int> startHoursVn = defaultStartHoursVn,
  }) {
    final nowUtc = now.toUtc();
    final vnNow = nowUtc.add(vietnamOffset);
    final slots = <RenderDeliverySlot>[];
    for (var dayOffset = 0; dayOffset < days; dayOffset++) {
      for (final hour in startHoursVn) {
        final startUtc = DateTime.utc(
          vnNow.year,
          vnNow.month,
          vnNow.day + dayOffset,
          hour,
        ).subtract(vietnamOffset);
        final slot = RenderDeliverySlot(
          startUtc: startUtc,
          endUtc: startUtc.add(windowDuration),
        );
        if (slot.isSelectableAt(nowUtc)) {
          slots.add(slot);
        }
      }
    }
    return List.unmodifiable(slots);
  }

  @override
  bool operator ==(Object other) =>
      other is RenderDeliverySlot &&
      other.startUtc == startUtc &&
      other.endUtc == endUtc;

  @override
  int get hashCode => Object.hash(startUtc, endUtc);
}
