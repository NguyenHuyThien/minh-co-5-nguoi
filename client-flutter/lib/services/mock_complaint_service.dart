import '../models/demo_complaint.dart';

class MockComplaintService {
  const MockComplaintService({
    this.delay = const Duration(milliseconds: 400),
    this.failSave = false,
  });
  final Duration delay;
  final bool failSave;
  Future<void> save() async {
    await Future<void>.delayed(delay);
    if (failSave) {
      throw const ComplaintException(
        'Kịch bản mẫu: lưu khiếu nại thất bại. Nội dung và ảnh được giữ để thử lại.',
      );
    }
  }
}
