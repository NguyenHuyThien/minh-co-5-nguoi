import 'dart:async';

import 'package:flutter/material.dart';

import '../models/market.dart';
import '../models/market_area.dart';
import '../models/stall_application.dart';
import '../services/catalog_http_client.dart';
import '../services/catalog_services.dart';
import '../services/merchant_stall_application_service.dart';
import '../theme/app_theme.dart';
import '../validators/auth_validators.dart';
import '../widgets/customer_order_widgets.dart';
import '../widgets/render_ui_surfaces.dart';

/// Biểu mẫu gửi hồ sơ đăng ký mở sạp chưa gán vị trí sạp cho tiểu thương.
class MerchantApplicationFormPage extends StatefulWidget {
  const MerchantApplicationFormPage({
    super.key,
    required this.service,
    required this.markets,
    required this.directory,
    required this.transport,
  });

  final MerchantStallApplicationService service;
  final HttpMarketService markets;
  final HttpMarketDirectoryService directory;
  final CatalogHttpClient transport;

  @override
  State<MerchantApplicationFormPage> createState() =>
      _MerchantApplicationFormPageState();
}

class _MerchantApplicationFormPageState
    extends State<MerchantApplicationFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _stallNameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _phoneController = TextEditingController();

  int _marketGen = 0;
  int _areaGen = 0;
  bool _loadingMarkets = true;
  bool _loadingAreas = false;
  bool _submitting = false;
  bool _sessionBlocked = false;

  List<Market> _markets = const [];
  List<MarketArea> _areas = const [];
  String? _selectedMarketId;
  String? _selectedAreaId;
  String? _marketsError;
  String? _areasError;
  String? _submitError;

  bool get _hasAccess => !_sessionBlocked && widget.transport.hasAccess;

  @override
  void initState() {
    super.initState();
    final phone = widget.transport.session.user?.phone?.trim();
    if (phone != null && phone.isNotEmpty) {
      _phoneController.text = phone;
    }
    widget.transport.session.addListener(_onSessionChanged);
    if (_hasAccess) {
      unawaited(_loadMarkets());
    } else {
      _loadingMarkets = false;
    }
  }

  @override
  void dispose() {
    _marketGen++;
    _areaGen++;
    _stallNameController.dispose();
    _descriptionController.dispose();
    _phoneController.dispose();
    widget.transport.session.removeListener(_onSessionChanged);
    super.dispose();
  }

  void _onSessionChanged() {
    if (!mounted) return;
    if (!_sessionBlocked && !widget.transport.hasAccess) {
      _marketGen++;
      _areaGen++;
      setState(() {
        _sessionBlocked = true;
        _loadingMarkets = false;
        _loadingAreas = false;
        _submitting = false;
      });
    }
  }

  Future<void> _loadMarkets() async {
    final gen = ++_marketGen;
    setState(() {
      _loadingMarkets = true;
      _marketsError = null;
    });
    try {
      final list = await widget.markets.getMarkets();
      if (!mounted || gen != _marketGen || !_hasAccess) return;
      setState(() {
        _markets = list;
        _loadingMarkets = false;
        _marketsError = null;
      });
    } catch (error) {
      if (!mounted || gen != _marketGen) return;
      if (!_hasAccess || isOrderSessionFailure(error)) {
        setState(() => _sessionBlocked = true);
        return;
      }
      setState(() {
        _loadingMarkets = false;
        _marketsError = 'Không tải được danh sách chợ. Vui lòng thử lại.';
      });
    }
  }

  Future<void> _selectMarket(String? marketId) async {
    if (marketId == _selectedMarketId) return;
    final gen = ++_areaGen;
    setState(() {
      _selectedMarketId = marketId;
      _selectedAreaId = null;
      _areas = const [];
      _areasError = null;
      _submitError = null;
      _loadingAreas = marketId != null;
    });
    if (marketId == null || !_hasAccess) return;
    try {
      final list = await widget.directory.getAreas(marketId);
      if (!mounted || gen != _areaGen || !_hasAccess) return;
      setState(() {
        _areas = list;
        _loadingAreas = false;
        _areasError = null;
      });
    } catch (error) {
      if (!mounted || gen != _areaGen) return;
      if (!_hasAccess || isOrderSessionFailure(error)) {
        setState(() => _sessionBlocked = true);
        return;
      }
      setState(() {
        _loadingAreas = false;
        _areasError = 'Không tải được danh sách khu vực của chợ này.';
      });
    }
  }

  String? _validateStallName(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return 'Vui lòng nhập tên gian hàng dự kiến';
    if (trimmed.length > MerchantStallApplicationService.maxStallNameLength) {
      return 'Tên gian hàng tối đa 150 ký tự';
    }
    return null;
  }

  String? _validateOptionalPhone(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.length > MerchantStallApplicationService.maxPhoneLength) {
      return 'Số điện thoại tối đa 20 ký tự';
    }
    return AuthValidators.phone(trimmed);
  }

  Future<void> _submit() async {
    if (_submitting || !_hasAccess || _loadingMarkets || _loadingAreas) return;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    final marketId = _selectedMarketId;
    final areaId = _selectedAreaId;
    if (marketId == null || areaId == null) {
      setState(() {
        _submitError = 'Vui lòng chọn đầy đủ chợ và khu vực trước khi gửi.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _submitError = null;
    });
    try {
      final created = await widget.service.submitApplication(
        marketId: marketId,
        areaId: areaId,
        requestedStallName: _stallNameController.text,
        businessDescription: _descriptionController.text,
        contactPhone: _phoneController.text,
      );
      if (!mounted || !_hasAccess) return;
      Navigator.pop<StallApplication>(context, created);
    } on StallApplicationSubmitFailure catch (error) {
      if (!mounted) return;
      if (!_hasAccess || error.isSessionFailure) {
        setState(() {
          _sessionBlocked = true;
          _submitting = false;
        });
        return;
      }
      setState(() {
        _submitting = false;
        _submitError = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = 'Không thể gửi hồ sơ mở sạp lúc này. Vui lòng thử lại.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CustomerOrderAccessBoundary(
      transport: widget.transport,
      blocked: _sessionBlocked,
      title: 'Gửi hồ sơ mở sạp',
      child: Scaffold(
        backgroundColor: RenderDesignTokens.creamBackground,
        appBar: buildCustomerOrderAppBar('Gửi hồ sơ mở sạp'),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const RenderInfoBanner(
                        key: ValueKey('merchant_unassigned_position_notice'),
                        icon: Icons.storefront_outlined,
                        message:
                            'Hồ sơ gửi ở trạng thái chưa gán vị trí sạp. Ban quản lý sẽ kiểm duyệt và chọn ô sạp trống phù hợp cho bạn.',
                      ),
                      const SizedBox(height: 12),
                      RenderSurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const RenderSectionHeader(
                              title: 'Chợ và khu vực đăng ký',
                              icon: Icons.place_outlined,
                            ),
                            if (_loadingMarkets)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              )
                            else if (_marketsError != null) ...[
                              Text(
                                _marketsError!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: RenderDesignTokens.errorForeground,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: OutlinedButton.icon(
                                  key: const ValueKey(
                                    'merchant_form_retry_markets',
                                  ),
                                  onPressed: () => unawaited(_loadMarkets()),
                                  icon: const Icon(
                                    Icons.refresh_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Tải lại chợ'),
                                ),
                              ),
                            ] else
                              DropdownButtonFormField<String>(
                                key: const ValueKey('merchant_form_market'),
                                initialValue: _selectedMarketId,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Chọn chợ *',
                                ),
                                items: [
                                  for (final market in _markets)
                                    DropdownMenuItem<String>(
                                      value: market.id,
                                      child: Text(
                                        market.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: _submitting
                                    ? null
                                    : (value) =>
                                          unawaited(_selectMarket(value)),
                                validator: (value) =>
                                    value == null ? 'Vui lòng chọn chợ' : null,
                              ),
                            const SizedBox(height: 14),
                            if (_loadingAreas)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 8),
                                child: LinearProgressIndicator(),
                              )
                            else if (_areasError != null) ...[
                              Text(
                                _areasError!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: RenderDesignTokens.errorForeground,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: OutlinedButton.icon(
                                  key: const ValueKey(
                                    'merchant_form_retry_areas',
                                  ),
                                  onPressed: _selectedMarketId == null
                                      ? null
                                      : () {
                                          final current = _selectedMarketId;
                                          _selectedMarketId = null;
                                          unawaited(_selectMarket(current));
                                        },
                                  icon: const Icon(
                                    Icons.refresh_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Tải lại khu vực'),
                                ),
                              ),
                            ] else
                              DropdownButtonFormField<String>(
                                key: ValueKey(
                                  'merchant_form_area_${_selectedMarketId ?? 'none'}',
                                ),
                                initialValue: _selectedAreaId,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText: 'Chọn khu vực *',
                                  helperText: _selectedMarketId == null
                                      ? 'Chọn chợ trước để tải danh sách khu vực'
                                      : null,
                                ),
                                items: [
                                  for (final area in _areas)
                                    DropdownMenuItem<String>(
                                      value: area.id,
                                      child: Text(
                                        area.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged:
                                    _submitting || _selectedMarketId == null
                                    ? null
                                    : (value) => setState(() {
                                        _selectedAreaId = value;
                                        _submitError = null;
                                      }),
                                validator: (value) => value == null
                                    ? 'Vui lòng chọn khu vực'
                                    : null,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      RenderSurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const RenderSectionHeader(
                              title: 'Thông tin gian hàng đề xuất',
                              icon: Icons.edit_note_rounded,
                            ),
                            TextFormField(
                              key: const ValueKey('merchant_form_stall_name'),
                              controller: _stallNameController,
                              enabled: !_submitting,
                              maxLength: MerchantStallApplicationService
                                  .maxStallNameLength,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Tên gian hàng dự kiến *',
                                hintText: 'Ví dụ: Sạp Rau Sạch Minh Tâm',
                              ),
                              validator: _validateStallName,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              key: const ValueKey('merchant_form_description'),
                              controller: _descriptionController,
                              enabled: !_submitting,
                              maxLength: MerchantStallApplicationService
                                  .maxDescriptionLength,
                              maxLines: 3,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Mô tả kinh doanh (không bắt buộc)',
                                hintText:
                                    'Mặt hàng dự kiến bán, nguồn hàng hoặc giờ mở bán',
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              key: const ValueKey('merchant_form_phone'),
                              controller: _phoneController,
                              enabled: !_submitting,
                              keyboardType: TextInputType.phone,
                              maxLength: MerchantStallApplicationService
                                  .maxPhoneLength,
                              textInputAction: TextInputAction.done,
                              decoration: const InputDecoration(
                                labelText:
                                    'Số điện thoại liên hệ (không bắt buộc)',
                                hintText: 'Ví dụ: 0901234567',
                              ),
                              validator: _validateOptionalPhone,
                            ),
                          ],
                        ),
                      ),
                      if (_submitError != null) ...[
                        const SizedBox(height: 12),
                        RenderSurfaceCard(
                          key: const ValueKey('merchant_form_error'),
                          backgroundColor: RenderDesignTokens.errorSurface,
                          borderColor: RenderDesignTokens.errorBorder,
                          borderRadius: RenderDesignTokens.radiusControl,
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 1),
                                child: Icon(
                                  Icons.error_outline_rounded,
                                  size: 18,
                                  color: RenderDesignTokens.errorForeground,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _submitError!,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: RenderDesignTokens.errorForeground,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          key: const ValueKey('merchant_form_submit'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                          ),
                          onPressed:
                              _submitting || _loadingMarkets || _loadingAreas
                              ? null
                              : () => unawaited(_submit()),
                          icon: _submitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.send_rounded),
                          label: Text(
                            _submitting
                                ? 'Đang gửi hồ sơ…'
                                : 'Gửi hồ sơ mở sạp',
                          ),
                        ),
                      ),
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
