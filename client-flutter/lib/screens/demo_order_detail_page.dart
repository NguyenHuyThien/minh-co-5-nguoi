import '../state/demo_complaint_scope.dart';
import 'demo_complaint_form_page.dart';
import 'demo_complaint_detail_page.dart';
import 'package:flutter/material.dart';
import '../models/demo_order.dart';
import '../state/demo_order_scope.dart';
import '../utils/currency_formatter.dart';

class DemoOrderDetailPage extends StatelessWidget {
  const DemoOrderDetailPage({super.key, required this.orderId, this.now});
  final String orderId;
  final DateTime Function()? now;
  @override
  Widget build(BuildContext context) {
    final controller = DemoOrderScope.maybeOf(context);
    final order = controller?.byId(orderId);
    final complaints = DemoComplaintScope.maybeOf(context);
    final complaint = complaints?.forOrder(orderId);
    return Scaffold(
      appBar: AppBar(title: const Text('Chi tiết đơn · Demo')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: order == null
                ? const Center(
                    child: Text(
                      'Không tìm thấy đơn trong phiên demo hiện tại.',
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: order.lines.length + 2,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Đơn local trong bộ nhớ — chưa gửi Backend, chưa thanh toán và chưa có người đi chợ thực nhận đơn. Mất khi khởi động lại.',
                            ),
                            Text(
                              order.id,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            Text('Chợ: ${order.marketName}'),
                            Text(
                              'Trạng thái mẫu: ${order.status.label}',
                              key: const ValueKey('order_status'),
                            ),
                            const Text('Thanh toán: Chưa thanh toán — demo'),
                            Text('Tạo lúc: ${formatDemoTime(order.createdAt)}'),
                            Text(
                              'Người nhận: ${order.recipient.name} · ${order.recipient.phone}',
                            ),
                            Text('Địa chỉ: ${order.recipient.address}'),
                            Text('Khung giờ mẫu: ${order.slot.label}'),
                            if (complaint != null)
                              OutlinedButton(
                                key: const ValueKey('view_order_complaint'),
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => DemoComplaintDetailPage(
                                      complaintId: complaint.id,
                                    ),
                                  ),
                                ),
                                child: const Text('Xem khiếu nại mẫu'),
                              )
                            else if (order.status ==
                                    DemoOrderStatus.delivered &&
                                complaints != null)
                              OutlinedButton(
                                key: const ValueKey('create_order_complaint'),
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => DemoComplaintFormPage(
                                      orderId: order.id,
                                    ),
                                  ),
                                ),
                                child: const Text('Tạo khiếu nại mẫu'),
                              ),
                          ],
                        );
                      }
                      if (index == order.lines.length + 1) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Tiền hàng mẫu: ${formatVnd(order.subtotalVnd)}',
                            ),
                            Text('Phí dịch vụ mẫu: ${formatVnd(order.feeVnd)}'),
                            Text('Tổng mẫu: ${formatVnd(order.totalVnd)}'),
                            const SizedBox(height: 16),
                            const Text(
                              'Lịch sử mô phỏng',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            for (final event in order.history)
                              ListTile(
                                title: Text(event.status.label),
                                subtitle: Text(
                                  'Thao tác demo: ${formatDemoTime(event.at)}',
                                ),
                              ),
                            const Divider(),
                            const Text(
                              'Công cụ mô phỏng — không phải thao tác khách hàng thật. Không thay đổi trạng thái đơn trên Backend.',
                            ),
                            FilledButton(
                              key: const ValueKey('simulate_order_next'),
                              onPressed: order.status.next == null
                                  ? null
                                  : () => controller!.simulateNext(
                                      order.id,
                                      (now ?? DateTime.now)(),
                                    ),
                              child: const Text('Mô phỏng bước tiếp theo'),
                            ),
                            if (order.status.next == null)
                              const Text('Kịch bản đơn đã kết thúc.'),
                          ],
                        );
                      }
                      final line = order.lines[index - 1];
                      return Card(
                        child: ListTile(
                          title: Text(line.name),
                          subtitle: Text(
                            'Gian hàng: ${line.stallName}\nGiá mẫu: ${formatVnd(line.priceVnd)} / ${line.unit}\nSố lượng: ${line.quantity} ${line.unit}\nGhi chú: ${line.note.isEmpty ? "Chưa có" : line.note}\nThành tiền mẫu: ${formatVnd(line.subtotalVnd)}',
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }
}
