import 'package:flutter/material.dart';
import '../models/checkout.dart';
import '../services/mock_checkout_service.dart';

class DeliverySlotPage extends StatefulWidget {
  const DeliverySlotPage({
    super.key,
    required this.marketId,
    required this.service,
  });
  final String marketId;
  final MockCheckoutService service;
  @override
  State<DeliverySlotPage> createState() => _DeliverySlotPageState();
}

class _DeliverySlotPageState extends State<DeliverySlotPage> {
  late Future<List<DeliverySlot>> _slots;
  @override
  void initState() {
    super.initState();
    _slots = widget.service.getSlots(widget.marketId);
  }

  void _retry() => setState(() {
    _slots = widget.service.getSlots(widget.marketId);
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Khung giờ nhận hàng · Mẫu')),
    body: SafeArea(
      child: FutureBuilder<List<DeliverySlot>>(
        future: _slots,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Không tải được khung giờ mẫu.'),
                  TextButton(onPressed: _retry, child: const Text('Thử lại')),
                ],
              ),
            );
          }
          final slots = (snapshot.data ?? [])
              .where(
                (slot) =>
                    slot.marketId == widget.marketId &&
                    slot.canSelect(widget.service.now()),
              )
              .toList();
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: slots.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Text(
                  slots.isEmpty
                      ? 'Chưa có khung giờ mẫu có thể chọn.'
                      : 'Dữ liệu mẫu · Giờ Việt Nam (UTC+7). Chọn trước ít nhất 30 phút.',
                );
              }
              final slot = slots[index - 1];
              return Card(
                child: ListTile(
                  title: Text(slot.label),
                  onTap: () {
                    if (!slot.canSelect(widget.service.now())) {
                      _retry();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Khung giờ đã hết hạn chọn.'),
                        ),
                      );
                      return;
                    }
                    Navigator.pop(context, slot);
                  },
                  trailing: const Icon(Icons.chevron_right),
                ),
              );
            },
          );
        },
      ),
    ),
  );
}
