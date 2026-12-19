import 'package:flutter/material.dart';
import '../models/demo_complaint.dart';
import '../models/demo_order.dart';
import '../services/complaint_image_service.dart';
import '../services/mock_complaint_service.dart';
import '../state/demo_complaint_scope.dart';
import '../state/demo_complaint_controller.dart';
import '../state/demo_order_scope.dart';
import '../widgets/complaint_photo_view.dart';
import 'demo_complaint_detail_page.dart';

class DemoComplaintFormPage extends StatefulWidget {
  const DemoComplaintFormPage({
    super.key,
    required this.orderId,
    this.imageService,
    this.saveService,
  });
  final String orderId;
  final ComplaintImageService? imageService;
  final MockComplaintService? saveService;
  @override
  State<DemoComplaintFormPage> createState() => _DemoComplaintFormPageState();
}

class _DemoComplaintFormPageState extends State<DemoComplaintFormPage> {
  final _form = GlobalKey<FormState>();
  final _content = TextEditingController();
  final _photos = <ComplaintPhoto>[];
  final _requestToken = Object();
  late final ComplaintImageService _images =
      widget.imageService ?? ComplaintImageService();
  bool _picking = false;
  bool _sending = false;
  bool _confirming = false;
  bool _askingLeave = false;
  bool _allowPop = false;
  bool _failSave = false;
  String? _error;
  bool get _busy => _picking || _sending || _confirming;
  bool get _dirty => _content.text.isNotEmpty || _photos.isNotEmpty;
  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    if (_busy || _photos.length >= 3) return;
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final photo = await _images.pick();
      if (mounted && photo != null) setState(() => _photos.add(photo));
    } on ComplaintException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Không chọn được ảnh. Các ảnh đã chọn vẫn được giữ.',
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _leave() async {
    if (_sending) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đang lưu khiếu nại mẫu. Vui lòng chờ kết quả.'),
        ),
      );
      return;
    }
    if (_askingLeave || _confirming) return;
    _askingLeave = true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bỏ nội dung khiếu nại?'),
        content: const Text('Nội dung và ảnh chưa lưu sẽ bị bỏ.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Ở lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Bỏ và quay lại'),
          ),
        ],
      ),
    );
    _askingLeave = false;
    if (!mounted || leave != true) return;
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    if (_photos.isEmpty) {
      setState(() => _error = 'Vui lòng chọn từ 1 đến 3 ảnh minh chứng.');
      return;
    }
    final controller = DemoComplaintScope.maybeOf(context);
    if (controller == null) {
      setState(() => _error = 'Chưa có phiên khiếu nại mẫu.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _confirming = true);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Lưu khiếu nại mẫu?'),
        content: Text(
          'Gắn với đơn ${widget.orderId}. Chỉ lưu nội dung và ảnh trong bộ nhớ, chưa gửi Backend hoặc Ban quản lý.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const ValueKey('confirm_save_complaint'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Lưu mẫu'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    setState(() {
      _confirming = false;
      _sending = confirmed == true;
      _error = null;
    });
    if (confirmed != true) return;
    try {
      final complaint = await controller.submit(
        requestToken: _requestToken,
        orderId: widget.orderId,
        content: _content.text,
        photos: _photos,
        service:
            widget.saveService ?? MockComplaintService(failSave: _failSave),
      );
      if (!mounted) return;
      setState(() {
        _sending = false;
        _allowPop = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Đã lưu khiếu nại mẫu trong bộ nhớ. Chưa gửi đến Backend hoặc Ban quản lý.',
          ),
        ),
      );
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => DemoComplaintDetailPage(complaintId: complaint.id),
        ),
      );
    } on ComplaintException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Không lưu được khiếu nại mẫu. Nội dung và ảnh vẫn được giữ để thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = DemoOrderScope.maybeOf(context)?.byId(widget.orderId);
    final complaint = DemoComplaintScope.maybeOf(
      context,
    )?.forOrder(widget.orderId);
    return PopScope(
      canPop: !_sending && (_allowPop || !_dirty),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Tạo khiếu nại · Demo')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Form(
                key: _form,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    const Text(
                      'Chỉ lưu khiếu nại và ảnh trong bộ nhớ, chưa gửi Backend hoặc Ban quản lý. Mất khi khởi động lại.',
                    ),
                    Text('Đơn: ${widget.orderId}'),
                    if (order == null ||
                        order.status != DemoOrderStatus.delivered)
                      const Text(
                        'Chỉ tạo khiếu nại cho đơn đã giao trong phiên demo hiện tại.',
                      )
                    else if (complaint != null && !_sending) ...[
                      const Text('Đơn đã có một khiếu nại mẫu.'),
                      OutlinedButton(
                        onPressed: () => Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (_) => DemoComplaintDetailPage(
                              complaintId: complaint.id,
                            ),
                          ),
                        ),
                        child: const Text('Xem khiếu nại mẫu'),
                      ),
                    ] else ...[
                      TextFormField(
                        key: const ValueKey('complaint_content'),
                        controller: _content,
                        enabled: !_busy,
                        decoration: const InputDecoration(
                          labelText: 'Nội dung khiếu nại',
                          helperText:
                              '10–1.000 ký tự sau khi bỏ khoảng trắng đầu/cuối',
                        ),
                        minLines: 3,
                        maxLines: 6,
                        validator: DemoComplaintController.validateContent,
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        '1–3 ảnh JPEG/PNG/WebP, tối đa 5 MiB/ảnh. Chọn ảnh từ thư viện, chưa upload.',
                      ),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (var i = 0; i < _photos.length; i++)
                            ComplaintPhotoView(
                              photo: _photos[i],
                              enabled: !_busy,
                              index: i,
                              onRemove: _busy
                                  ? null
                                  : () => setState(() {
                                      _photos.removeAt(i);
                                      _error = null;
                                    }),
                            ),
                        ],
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('pick_complaint_photo'),
                        onPressed: _busy || _photos.length >= 3 ? null : _pick,
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Thêm ảnh từ thư viện'),
                      ),
                      Text('Đã chọn ${_photos.length}/3 ảnh'),
                      if (widget.saveService == null)
                        SwitchListTile(
                          key: const ValueKey('fail_save_complaint'),
                          title: const Text('Mô phỏng lỗi lưu khiếu nại'),
                          value: _failSave,
                          onChanged: _busy
                              ? null
                              : (value) => setState(() => _failSave = value),
                        ),
                      if (_error != null)
                        Text(
                          _error!,
                          key: const ValueKey('complaint_error'),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      if (_picking || _sending)
                        const Center(child: CircularProgressIndicator()),
                      FilledButton(
                        key: const ValueKey('save_complaint'),
                        onPressed: _busy ? null : _submit,
                        child: Text(
                          _error == null
                              ? 'Lưu khiếu nại mẫu'
                              : 'Thử lại lưu khiếu nại mẫu',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
