import 'package:flutter/foundation.dart';
import '../models/demo_complaint.dart';
import '../models/demo_order.dart';
import '../services/mock_complaint_service.dart';
import 'demo_order_controller.dart';

class DemoComplaintController extends ChangeNotifier {
  DemoComplaintController({required this.orders, DateTime Function()? now})
    : now = now ?? DateTime.now;
  final DemoOrderController orders;
  final DateTime Function() now;
  final List<DemoComplaint> _complaints = [];
  final Map<Object, Future<DemoComplaint>> _pending = {};
  final Map<Object, DemoComplaint> _completed = {};
  final Set<String> _savingOrders = {};
  final Map<Object, String> _requestOrders = {};
  bool _disposed = false;
  int _nextId = 0;

  DemoComplaint? forOrder(String orderId) {
    for (final complaint in _complaints) {
      if (complaint.orderId == orderId) return complaint;
    }
    return null;
  }

  DemoComplaint? byId(String id) {
    for (final complaint in _complaints) {
      if (complaint.id == id) return complaint;
    }
    return null;
  }

  static String? validateContent(String? value) {
    final length = (value ?? '').trim().runes.length;
    return length < 10 || length > 1000
        ? 'Nội dung cần từ 10 đến 1.000 ký tự sau khi bỏ khoảng trắng đầu/cuối.'
        : null;
  }

  void _validate(String orderId, String content, List<ComplaintPhoto> photos) {
    if (_disposed ||
        orders.byId(orderId)?.status != DemoOrderStatus.delivered) {
      throw const ComplaintException(
        'Chỉ tạo khiếu nại cho đơn đã giao trong phiên demo hiện tại.',
      );
    }
    if (forOrder(orderId) != null) {
      throw const ComplaintException('Đơn đã có một khiếu nại mẫu.');
    }
    final error = validateContent(content);
    if (error != null) throw ComplaintException(error);
    if (photos.isEmpty || photos.length > 3) {
      throw const ComplaintException(
        'Vui lòng chọn từ 1 đến 3 ảnh minh chứng.',
      );
    }
  }

  Future<DemoComplaint> submit({
    required Object requestToken,
    required String orderId,
    required String content,
    required List<ComplaintPhoto> photos,
    MockComplaintService service = const MockComplaintService(),
  }) {
    final boundOrder = _requestOrders[requestToken];
    if (boundOrder != null && boundOrder != orderId) {
      return Future.error(
        const ComplaintException('Lượt xác nhận không thuộc đơn này.'),
      );
    }
    final saved = _completed[requestToken];
    if (saved != null) {
      if (saved.orderId != orderId) {
        return Future.error(
          const ComplaintException('Lượt xác nhận không thuộc đơn này.'),
        );
      }
      return Future.value(saved);
    }
    if (_pending.containsKey(requestToken)) return _pending[requestToken]!;
    if (_savingOrders.contains(orderId)) {
      return Future.error(
        const ComplaintException('Đơn này đang được lưu khiếu nại mẫu.'),
      );
    }
    final snapshot = List<ComplaintPhoto>.of(photos);
    _requestOrders[requestToken] = orderId;
    _savingOrders.add(orderId);
    final future = _submit(
      requestToken,
      orderId,
      content.trim(),
      snapshot,
      service,
    );
    _pending[requestToken] = future;
    return future;
  }

  Future<DemoComplaint> _submit(
    Object token,
    String orderId,
    String content,
    List<ComplaintPhoto> photos,
    MockComplaintService service,
  ) async {
    try {
      await Future<void>.value();
      _validate(orderId, content, photos);
      await service.save();
      _validate(orderId, content, photos);
      final complaint = DemoComplaint(
        id: 'DEMO-KN-${(++_nextId).toString().padLeft(4, "0")}',
        orderId: orderId,
        marketName: orders.byId(orderId)!.marketName,
        content: content,
        photos: photos,
        createdAt: now().toUtc(),
      );
      _complaints.add(complaint);
      _completed[token] = complaint;
      notifyListeners();
      return complaint;
    } finally {
      _pending.remove(token);
      _savingOrders.remove(orderId);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
