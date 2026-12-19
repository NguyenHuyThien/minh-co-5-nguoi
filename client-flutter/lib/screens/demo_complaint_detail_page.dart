import 'package:flutter/material.dart';
import '../models/demo_order.dart';
import '../state/demo_complaint_scope.dart';
import '../widgets/complaint_photo_view.dart';

class DemoComplaintDetailPage extends StatelessWidget {
  const DemoComplaintDetailPage({super.key, required this.complaintId});
  final String complaintId;
  @override
  Widget build(BuildContext context) {
    final complaint = DemoComplaintScope.maybeOf(context)?.byId(complaintId);
    return Scaffold(
      appBar: AppBar(title: const Text('Khiếu nại · Demo')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: complaint == null
                ? const Text(
                    'Không tìm thấy khiếu nại trong phiên demo hiện tại.',
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Text(
                        'Khiếu nại chỉ lưu trong bộ nhớ. Chưa gửi Backend hoặc Ban quản lý, mất khi khởi động lại.',
                      ),
                      Text(
                        complaint.id,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        'Đơn: ${complaint.orderId} · ${complaint.marketName}',
                      ),
                      Text('Trạng thái: ${complaint.status.label}'),
                      Text('Tạo lúc: ${formatDemoTime(complaint.createdAt)}'),
                      const SizedBox(height: 16),
                      Text(complaint.content),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (var i = 0; i < complaint.photos.length; i++)
                            ComplaintPhotoView(
                              photo: complaint.photos[i],
                              index: i,
                            ),
                        ],
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
