import 'dart:async';

import 'package:flutter/material.dart';

import '../models/api_order.dart';
import '../models/demo_complaint.dart';
import '../services/catalog_http_client.dart';
import '../services/complaint_image_service.dart';
import '../utils/keyboard_layout.dart';
import '../utils/render_complaint_rules.dart';
import '../widgets/complaint_photo_view.dart';
import '../widgets/customer_order_widgets.dart';

/// Màn soạn khiếu nại kèm ảnh minh chứng mở từ Chi tiết đơn hàng Render.
/// Tái dùng bộ chọn và kiểm định ảnh thật (`ComplaintImageService`, `ComplaintPhoto`);
/// hiện khóa nút gửi thật vì Backend chưa mở hợp đồng tạo khiếu nại/upload ảnh cho customer.
class RenderComplaintFormPage extends StatefulWidget {
  const RenderComplaintFormPage({
    super.key,
    required this.order,
    required this.transport,
    this.imageService,
  });

  final ApiOrder order;
  final CatalogHttpClient transport;
  final ComplaintImageService? imageService;

  @override
  State<RenderComplaintFormPage> createState() =>
      _RenderComplaintFormPageState();
}

class _RenderComplaintFormPageState extends State<RenderComplaintFormPage>
    with KeepFieldVisibleOnResize<RenderComplaintFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  final _photos = <ComplaintPhoto>[];
  late final ComplaintImageService _images =
      widget.imageService ?? ComplaintImageService();

  bool _sessionBlocked = false;
  bool _picking = false;
  bool _askingLeave = false;
  bool _allowPop = false;
  String? _error;
  String? _readyNotice;

  bool get _hasAccess => !_sessionBlocked && widget.transport.hasAccess;

  bool get _dirty =>
      _titleController.text.isNotEmpty ||
      _contentController.text.isNotEmpty ||
      _photos.isNotEmpty;

  @override
  void initState() {
    super.initState();
    widget.transport.session.addListener(_onSessionChanged);
    if (!_hasAccess) {
      _sessionBlocked = true;
    } else {
      unawaited(_discardLostData());
    }
  }

  @override
  void didUpdateWidget(covariant RenderComplaintFormPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transport != widget.transport) {
      oldWidget.transport.session.removeListener(_onSessionChanged);
      widget.transport.session.addListener(_onSessionChanged);
    }
    if (!_hasAccess) {
      _clearOnAccessLoss();
    }
  }

  @override
  void dispose() {
    widget.transport.session.removeListener(_onSessionChanged);
    _titleController.dispose();
    _contentController.dispose();
    _photos.clear();
    super.dispose();
  }

  void _onSessionChanged() {
    if (!mounted) return;
    if (!_sessionBlocked && !widget.transport.hasAccess) {
      _clearOnAccessLoss();
    }
  }

  void _clearOnAccessLoss() {
    if (!mounted) return;
    setState(() {
      _sessionBlocked = true;
      _picking = false;
      _photos.clear();
      _error = null;
      _readyNotice = null;
    });
  }

  Future<void> _discardLostData() async {
    final hadLostData = await _images.discardLostData();
    if (!mounted || !hadLostData || !_hasAccess) return;
    setState(() {
      _error =
          'Ảnh chọn từ lần trước đã bị hủy sau khi khởi động lại. Vui lòng chọn lại đúng ảnh cho đơn này.';
    });
  }

  Future<void> _pickPhoto() async {
    if (_picking ||
        !_hasAccess ||
        _photos.length >= RenderComplaintRules.maxPhotos) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _picking = true;
      _error = null;
      _readyNotice = null;
    });
    try {
      final photo = await _images.pick();
      if (!mounted || !_hasAccess) return;
      if (photo != null && _photos.length < RenderComplaintRules.maxPhotos) {
        setState(() => _photos.add(photo));
      }
    } on ComplaintException catch (error) {
      if (mounted && _hasAccess) {
        setState(() => _error = error.message);
      }
    } catch (_) {
      if (mounted && _hasAccess) {
        setState(
          () => _error = 'Không chọn được ảnh. Các ảnh đã chọn vẫn được giữ.',
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _validateDraft() {
    if (_picking || !_hasAccess) return;
    FocusScope.of(context).unfocus();
    final formValid = _formKey.currentState?.validate() ?? false;
    final photoError = RenderComplaintRules.validatePhotoCount(_photos.length);
    if (!formValid || photoError != null) {
      setState(() {
        _error = photoError;
        _readyNotice = null;
      });
      return;
    }
    setState(() {
      _error = null;
      _readyNotice =
          'Biểu mẫu và ${_photos.length} ảnh minh chứng hợp lệ. '
          'Chức năng gửi khiếu nại trực tuyến hiện tạm khóa.';
    });
  }

  Future<void> _confirmLeave() async {
    if (_picking || _askingLeave) return;
    _askingLeave = true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bỏ bản nháp khiếu nại?'),
        content: const Text('Tiêu đề, nội dung và ảnh đã chọn sẽ bị bỏ.'),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shortCode = formatShortOrderCode(widget.order.id);
    final statusVisual = resolveOrderStatusVisual(widget.order.status);
    final eligibility = RenderComplaintRules.evaluateEligibility(
      order: widget.order,
      currentUser: widget.transport.session.user,
    );

    return CustomerOrderAccessBoundary(
      transport: widget.transport,
      blocked: _sessionBlocked,
      title: 'Khiếu nại đơn hàng',
      child: PopScope<void>(
        canPop: !_picking && (_allowPop || !_dirty),
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_confirmLeave());
        },
        child: Scaffold(
          backgroundColor: CustomerOrderPalette.creamBackground,
          appBar: hasTightKeyboardSpace(context)
              ? null
              : buildCustomerOrderAppBar('Khiếu nại đơn hàng'),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Form(
                  key: _formKey,
                  child: ListView(
                    key: const ValueKey('render_complaint_form_list'),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                    children: [
                      CustomerOrderSectionCard(
                        title: 'Đơn $shortCode',
                        icon: Icons.receipt_long_outlined,
                        trailing: CustomerOrderPillBadge(
                          visual: statusVisual,
                          compact: true,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.order.marketName,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: CustomerOrderPalette.inkPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Khung giờ giao: ${formatOrderDeliverySlot(widget.order.deliverySlot)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: CustomerOrderPalette.inkSecondary,
                                fontFeatures:
                                    CustomerOrderPalette.tabularFigures,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (!eligibility.eligible)
                        CustomerOrderStateView(
                          key: const ValueKey(
                            'render_complaint_form_ineligible',
                          ),
                          icon: Icons.block_outlined,
                          iconBackground: CustomerOrderPalette.softCreamTint,
                          iconColor: CustomerOrderPalette.deepGreen,
                          title: 'Chưa thể tạo khiếu nại',
                          message: eligibility.reason!,
                        )
                      else ...[
                        DecoratedBox(
                          key: const ValueKey(
                            'render_complaint_api_pending_banner',
                          ),
                          decoration: BoxDecoration(
                            color: CustomerOrderPalette.softCreamTint,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: CustomerOrderPalette.cardBorder,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Text(
                              'Chức năng gửi khiếu nại trực tuyến hiện tạm khóa. '
                              'Bạn có thể soạn nội dung và kiểm tra 1–3 ảnh chọn từ thư viện; '
                              'nút gửi hiện chưa khả dụng.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: CustomerOrderPalette.inkPrimary,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        CustomerOrderSectionCard(
                          title: 'Nội dung khiếu nại',
                          icon: Icons.edit_note_rounded,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextFormField(
                                key: const ValueKey('render_complaint_title'),
                                controller: _titleController,
                                enabled: !_picking,
                                maxLength: RenderComplaintRules.maxTitleLength,
                                textInputAction: TextInputAction.next,
                                validator: RenderComplaintRules.validateTitle,
                                onChanged: (_) =>
                                    setState(() => _readyNotice = null),
                                decoration: const InputDecoration(
                                  labelText: 'Tiêu đề khiếu nại *',
                                  hintText: 'Ví dụ: Thiếu sản phẩm khi giao',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                key: const ValueKey('render_complaint_content'),
                                controller: _contentController,
                                enabled: !_picking,
                                minLines: 3,
                                maxLines: 6,
                                validator: RenderComplaintRules.validateContent,
                                onChanged: (_) =>
                                    setState(() => _readyNotice = null),
                                decoration: InputDecoration(
                                  counter: Text(
                                    '${_contentController.text.trim().length}/${RenderComplaintRules.maxContentLength}',
                                    key: const ValueKey(
                                      'render_complaint_content_counter',
                                    ),
                                  ),
                                  labelText: 'Nội dung chi tiết *',
                                  helperText:
                                      '10–1.000 ký tự sau khi bỏ khoảng trắng đầu/cuối',
                                  border: const OutlineInputBorder(),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        CustomerOrderSectionCard(
                          title:
                              'Ảnh minh chứng (${_photos.length}/${RenderComplaintRules.maxPhotos})',
                          icon: Icons.photo_library_outlined,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Chọn 1–3 ảnh JPEG, PNG hoặc WebP từ thư viện, tối đa 5 MiB/ảnh. '
                                'Ảnh được kiểm định trong bộ nhớ, chưa tải lên máy chủ.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: CustomerOrderPalette.inkSecondary,
                                  height: 1.35,
                                ),
                              ),
                              if (_photos.isEmpty) ...[
                                const SizedBox(height: 12),
                                DecoratedBox(
                                  key: const ValueKey(
                                    'render_complaint_photo_empty',
                                  ),
                                  decoration: BoxDecoration(
                                    color: CustomerOrderPalette.softCreamTint,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: CustomerOrderPalette.cardBorder,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.image_outlined,
                                          color: CustomerOrderPalette.deepGreen,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'Chưa có ảnh nào. Thêm ít nhất 1 ảnh minh chứng (tối đa 3).',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: CustomerOrderPalette
                                                      .inkPrimary,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                              if (_photos.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 12,
                                  children: [
                                    for (var i = 0; i < _photos.length; i++)
                                      ComplaintPhotoView(
                                        photo: _photos[i],
                                        index: i,
                                        enabled: !_picking,
                                        renderStyle: true,
                                        previewTitle:
                                            'Ảnh minh chứng khiếu nại',
                                        onRemove: _picking
                                            ? null
                                            : () => setState(() {
                                                _photos.removeAt(i);
                                                _error = null;
                                                _readyNotice = null;
                                              }),
                                      ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 12),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: OutlinedButton.icon(
                                  key: const ValueKey(
                                    'render_pick_complaint_photo',
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                    foregroundColor:
                                        CustomerOrderPalette.deepGreen,
                                    side: const BorderSide(
                                      color: CustomerOrderPalette.deepGreen,
                                    ),
                                  ),
                                  onPressed:
                                      _picking ||
                                          _photos.length >=
                                              RenderComplaintRules.maxPhotos
                                      ? null
                                      : _pickPhoto,
                                  icon: const Icon(
                                    Icons.add_photo_alternate_outlined,
                                  ),
                                  label: const Text('Thêm ảnh từ thư viện'),
                                ),
                              ),
                              if (_picking) ...[
                                const SizedBox(height: 12),
                                const Center(
                                  child: CircularProgressIndicator(
                                    color: CustomerOrderPalette.deepGreen,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          DecoratedBox(
                            key: const ValueKey('render_complaint_error'),
                            decoration: BoxDecoration(
                              color: CustomerOrderPalette.errorSurface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: CustomerOrderPalette.errorBorder,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                _error!,
                                style: const TextStyle(
                                  color: CustomerOrderPalette.errorForeground,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (_readyNotice != null) ...[
                          const SizedBox(height: 12),
                          DecoratedBox(
                            key: const ValueKey(
                              'render_complaint_ready_notice',
                            ),
                            decoration: BoxDecoration(
                              color: CustomerOrderPalette.softGreenSurface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: CustomerOrderPalette.softGreenBorder,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                _readyNotice!,
                                style: const TextStyle(
                                  color: CustomerOrderPalette.deepGreenDark,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        OutlinedButton.icon(
                          key: const ValueKey('render_complaint_validate'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: CustomerOrderPalette.deepGreen,
                            side: const BorderSide(
                              color: CustomerOrderPalette.deepGreen,
                            ),
                          ),
                          onPressed: _picking ? null : _validateDraft,
                          icon: const Icon(Icons.fact_check_outlined),
                          label: const Text('Kiểm tra biểu mẫu và ảnh'),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          key: const ValueKey('render_complaint_submit'),
                          onPressed: null,
                          icon: const Icon(Icons.lock_outline_rounded),
                          label: const Text('Gửi khiếu nại (tạm khóa)'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
