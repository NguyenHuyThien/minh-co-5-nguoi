import 'package:flutter/material.dart';

import '../services/catalog_http_client.dart';
import '../theme/app_theme.dart';
import '../utils/render_delivery_slot.dart';
import '../widgets/catalog_access_boundary.dart';
import '../widgets/render_ui_surfaces.dart';

/// Màn chọn khung giờ giao hàng theo giờ Việt Nam (UTC+7) cho luồng xác nhận Render UI.
/// Không gọi API riêng; kiểm tra lại ngưỡng trước 30 phút ngay tại thời điểm chạm.
class RenderDeliverySlotPage extends StatefulWidget {
  const RenderDeliverySlotPage({
    super.key,
    required this.transport,
    required this.now,
    this.selectedSlot,
  });

  final CatalogHttpClient transport;
  final DateTime Function() now;
  final RenderDeliverySlot? selectedSlot;

  @override
  State<RenderDeliverySlotPage> createState() => _RenderDeliverySlotPageState();
}

class _RenderDeliverySlotPageState extends State<RenderDeliverySlotPage> {
  late DateTime _snapshotNow;
  late List<RenderDeliverySlot> _slots;

  @override
  void initState() {
    super.initState();
    _reloadSlots();
  }

  void _reloadSlots() {
    _snapshotNow = widget.now();
    _slots = RenderDeliverySlot.availableSlots(_snapshotNow);
  }

  void _selectSlot(RenderDeliverySlot slot) {
    final current = widget.now();
    if (!slot.isSelectableAt(current)) {
      setState(_reloadSlots);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Khung giờ vừa hết hạn chọn (cần chọn trước 30 phút). Vui lòng chọn khung khác.',
            ),
          ),
        );
      return;
    }
    Navigator.pop(context, slot);
  }

  String _two(int value) => value.toString().padLeft(2, '0');

  int _dayOffsetVn(RenderDeliverySlot slot) {
    final vnNow = _snapshotNow.toUtc().add(RenderDeliverySlot.vietnamOffset);
    final todayVn = DateTime.utc(vnNow.year, vnNow.month, vnNow.day);
    final slotVn = slot.startUtc.add(RenderDeliverySlot.vietnamOffset);
    final slotDayVn = DateTime.utc(slotVn.year, slotVn.month, slotVn.day);
    return slotDayVn.difference(todayVn).inDays;
  }

  String _dayDateLabel(RenderDeliverySlot slot) {
    final s = slot.startUtc.add(RenderDeliverySlot.vietnamOffset);
    return '${_two(s.day)}/${_two(s.month)}/${s.year}';
  }

  (IconData, String, String) _slotPresentation(RenderDeliverySlot slot) {
    final startVn = slot.startUtc.add(RenderDeliverySlot.vietnamOffset);
    final endVn = slot.endUtc.add(RenderDeliverySlot.vietnamOffset);
    final range =
        '${_two(startVn.hour)}:${_two(startVn.minute)}–${_two(endVn.hour)}:${_two(endVn.minute)}';
    return switch (startVn.hour) {
      8 => (Icons.wb_twilight_outlined, range, 'Buổi sáng'),
      10 => (Icons.wb_sunny_outlined, range, 'Giữa trưa'),
      14 => (Icons.light_mode_outlined, range, 'Buổi chiều'),
      _ => (Icons.schedule_outlined, range, 'Khung giao'),
    };
  }

  Widget _buildSlotCard(
    BuildContext context,
    RenderDeliverySlot slot,
    bool isSelected,
  ) {
    final theme = Theme.of(context);
    final (icon, range, periodLabel) = _slotPresentation(slot);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: RenderSurfaceCard(
        inkWellKey: ValueKey('slot_option_${slot.id}'),
        onTap: () => _selectSlot(slot),
        backgroundColor: isSelected
            ? RenderDesignTokens.softGreenSurface
            : RenderDesignTokens.cardSurface,
        borderColor: isSelected
            ? RenderDesignTokens.deepGreen
            : RenderDesignTokens.cardBorder,
        borderWidth: isSelected ? 1.6 : 1,
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: isSelected
                    ? RenderDesignTokens.deepGreen
                    : RenderDesignTokens.softGreenSurface,
                borderRadius: BorderRadius.circular(
                  RenderDesignTokens.radiusControl,
                ),
              ),
              child: SizedBox(
                width: 44,
                height: 44,
                child: Icon(
                  icon,
                  size: 22,
                  color: isSelected
                      ? Colors.white
                      : RenderDesignTokens.deepGreen,
                ),
              ),
            ),
            const SizedBox(width: RenderDesignTokens.spaceMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        range,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: isSelected
                              ? RenderDesignTokens.deepGreenDark
                              : RenderDesignTokens.inkPrimary,
                          fontWeight: FontWeight.w700,
                          fontFeatures: RenderDesignTokens.tabularFigures,
                        ),
                      ),
                      RenderStatusPill(
                        label: periodLabel,
                        icon: Icons.schedule_outlined,
                        backgroundColor: isSelected
                            ? RenderDesignTokens.cardSurface
                            : RenderDesignTokens.softCreamTint,
                        borderColor: isSelected
                            ? RenderDesignTokens.softGreenBorder
                            : RenderDesignTokens.cardBorder,
                        foregroundColor: isSelected
                            ? RenderDesignTokens.deepGreen
                            : RenderDesignTokens.inkSecondary,
                        compact: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    slot.labelFor(_snapshotNow),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: RenderDesignTokens.inkPrimary,
                      fontFeatures: RenderDesignTokens.tabularFigures,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Bắt đầu giao: ${slot.serverStartLabel}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: RenderDesignTokens.inkSecondary,
                      fontFeatures: RenderDesignTokens.tabularFigures,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: RenderDesignTokens.spaceSm),
            Icon(
              isSelected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked,
              color: isSelected
                  ? RenderDesignTokens.deepGreen
                  : RenderDesignTokens.cardBorder,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selectedSlot;
    final useFallbackSurface = !AppTheme.isRenderTheme(context);
    final todaySlots = <RenderDeliverySlot>[];
    final tomorrowSlots = <RenderDeliverySlot>[];
    final otherSlots = <RenderDeliverySlot>[];
    for (final slot in _slots) {
      final offset = _dayOffsetVn(slot);
      if (offset == 0) {
        todaySlots.add(slot);
      } else if (offset == 1) {
        tomorrowSlots.add(slot);
      } else {
        otherSlots.add(slot);
      }
    }

    return CatalogAccessBoundary(
      transport: widget.transport,
      child: Scaffold(
        backgroundColor: useFallbackSurface
            ? RenderDesignTokens.creamBackground
            : null,
        appBar: AppBar(title: const Text('Chọn khung giờ giao')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: RenderDesignTokens.maxContentWidth,
              ),
              child: ListView(
                key: const ValueKey('render_delivery_slot_list'),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  const RenderInfoBanner(
                    icon: Icons.schedule_outlined,
                    message:
                        'Chọn khung giờ giao hôm nay hoặc ngày mai theo giờ Việt Nam: '
                        '08:00–10:00, 10:00–12:00 hoặc 14:00–16:00. '
                        'Chỉ chọn được khung còn ít nhất 30 phút trước giờ bắt đầu.',
                  ),
                  const SizedBox(height: RenderDesignTokens.spaceLg),
                  if (_slots.isEmpty)
                    const RenderStatusStateView(
                      icon: Icons.event_busy_outlined,
                      iconBackground: RenderDesignTokens.softGreenSurface,
                      iconColor: RenderDesignTokens.deepGreen,
                      title: 'Chưa có khung giờ phù hợp',
                      message:
                          'Hiện chưa có khung giờ khả dụng trong hôm nay và ngày mai.',
                    )
                  else ...[
                    if (todaySlots.isNotEmpty) ...[
                      RenderSectionHeader(
                        title: 'Hôm nay · ${_dayDateLabel(todaySlots.first)}',
                        icon: Icons.today_outlined,
                        showDivider: false,
                      ),
                      const SizedBox(height: 10),
                      for (final slot in todaySlots)
                        _buildSlotCard(context, slot, selected == slot),
                      const SizedBox(height: RenderDesignTokens.spaceMd),
                    ],
                    if (tomorrowSlots.isNotEmpty) ...[
                      if (todaySlots.isEmpty) ...[
                        const RenderInfoBanner(
                          icon: Icons.event_busy_outlined,
                          message:
                              'Hôm nay đã hết khung giờ có thể đặt. '
                              'Mỗi khung cần được đặt trước ít nhất 30 phút. '
                              'Bạn có thể chọn khung giờ ngày mai.',
                        ),
                        const SizedBox(height: RenderDesignTokens.spaceMd),
                      ],
                      RenderSectionHeader(
                        title:
                            'Ngày mai · ${_dayDateLabel(tomorrowSlots.first)}',
                        icon: Icons.event_outlined,
                        showDivider: false,
                      ),
                      const SizedBox(height: 10),
                      for (final slot in tomorrowSlots)
                        _buildSlotCard(context, slot, selected == slot),
                    ],
                    if (otherSlots.isNotEmpty) ...[
                      const SizedBox(height: RenderDesignTokens.spaceMd),
                      for (final slot in otherSlots)
                        _buildSlotCard(context, slot, selected == slot),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
