import '../state/session_controller.dart';
import '../state/session_scope.dart';
import '../utils/keyboard_layout.dart';
import '../widgets/demo_market_picker.dart';
import 'demo_home_page.dart';
import 'demo_order_list_page.dart';
import 'package:flutter/material.dart';

import '../state/cart_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/cart_button.dart';
import '../widgets/render_ui_surfaces.dart';
import '../validators/auth_validators.dart';
import 'market_area_page.dart';
import 'register_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.options});

  final LoginViewOptions? options;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class LoginViewOptions {
  const LoginViewOptions({
    required this.hostLabel,
    required this.ready,
    required this.retryHealth,
  });

  final String hostLabel;
  // null khi đang kiểm tra, chỉ bật gửi khi Render xác nhận sẵn sàng.
  final bool? ready;
  final VoidCallback retryHealth;
}

class _LoginPageState extends State<LoginPage>
    with KeepFieldVisibleOnResize<LoginPage> {
  var _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _hidePassword = true;
  bool _working = false;

  bool get _renderMode => widget.options != null;

  static Widget _defaultContextMenuBuilder(
    BuildContext context,
    EditableTextState editableTextState,
  ) => AdaptiveTextSelectionToolbar.editableText(
    editableTextState: editableTextState,
  );

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _openMarketDemo() => chooseDemoMarket(context);

  Future<void> _submit() async {
    final session = SessionScope.maybeOf(context);
    if ((_renderMode && widget.options!.ready != true) ||
        _working ||
        session?.busy == true ||
        !_formKey.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    if (session == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Chức năng đăng nhập đang chờ kết nối Backend.'),
          ),
        );
      return;
    }
    final email = _emailController.text;
    final password = _passwordController.text;
    setState(() {
      _working = true;
      if (_renderMode) {
        _emailController.clear();
        _passwordController.clear();
        _hidePassword = true;
        _formKey = GlobalKey<FormState>();
      }
    });
    try {
      final success = await session.login(email: email, password: password);
      if (mounted && success && !_renderMode) _passwordController.clear();
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _openRegister() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final session = SessionScope.maybeOf(context);
    session?.clearFailure();
    final email = await Navigator.push<String>(
      context,
      MaterialPageRoute<String>(
        builder: (_) => RegisterPage(
          renderMode: _renderMode,
          hostLabel: widget.options?.hostLabel,
        ),
      ),
    );
    if (!mounted) return;
    session?.clearFailure();
    if (email == null) return;
    _emailController.text = email;
    _passwordController.clear();
    // Bắt đầu lượt đăng nhập mới, chỉ kiểm tra lại khi người dùng nhập hoặc gửi.
    setState(() => _formKey = GlobalKey<FormState>());
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Đăng ký thành công. Vui lòng đăng nhập.'),
        ),
      );
  }

  Widget _buildRenderHealthCard(
    BuildContext context, {
    required LoginViewOptions options,
    required bool tightKeyboard,
  }) {
    final theme = Theme.of(context);
    final (
      statusLabel,
      statusIcon,
      pillBg,
      pillBorder,
      pillFg,
      cardBg,
      cardBorder,
    ) = switch (options.ready) {
      true => (
        'Đã kết nối máy chủ',
        Icons.check_circle_outline,
        RenderDesignTokens.softGreenSurface,
        RenderDesignTokens.softGreenBorder,
        RenderDesignTokens.deepGreen,
        RenderDesignTokens.cardSurface,
        RenderDesignTokens.softGreenBorder,
      ),
      false => (
        'Chưa kết nối được máy chủ',
        Icons.cloud_off_outlined,
        RenderDesignTokens.errorSurface,
        RenderDesignTokens.errorBorder,
        RenderDesignTokens.errorForeground,
        RenderDesignTokens.errorSurface,
        RenderDesignTokens.errorBorder,
      ),
      null => (
        'Đang kết nối máy chủ…',
        Icons.sync,
        RenderDesignTokens.warningSurface,
        RenderDesignTokens.warningBorder,
        RenderDesignTokens.warningForeground,
        RenderDesignTokens.cardSurface,
        RenderDesignTokens.warningBorder,
      ),
    };

    return RenderSurfaceCard(
      key: const ValueKey('render_mode_banner'),
      backgroundColor: cardBg,
      borderColor: cardBorder,
      borderRadius: RenderDesignTokens.radiusBanner,
      padding: EdgeInsets.all(
        tightKeyboard ? RenderDesignTokens.spaceMd : RenderDesignTokens.spaceLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: RenderStatusPill(
                  key: const ValueKey('render_health_status'),
                  label: statusLabel,
                  icon: statusIcon,
                  backgroundColor: pillBg,
                  borderColor: pillBorder,
                  foregroundColor: pillFg,
                  compact: tightKeyboard,
                ),
              ),
              if (options.ready == null) ...[
                const SizedBox(width: RenderDesignTokens.spaceSm),
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ],
            ],
          ),
          if (options.ready == null && !tightKeyboard) ...[
            const SizedBox(height: RenderDesignTokens.spaceSm),
            Text(
              'Hệ thống có thể cần vài giây để khởi động. Nút đăng nhập sẽ tự mở khi sẵn sàng.',
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (options.ready == false) ...[
            const SizedBox(height: RenderDesignTokens.spaceSm),
            Text(
              'Không thể xác minh trạng thái máy chủ. Vui lòng kiểm tra kết nối mạng rồi thử lại.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: RenderDesignTokens.errorForeground,
              ),
            ),
            const SizedBox(height: RenderDesignTokens.spaceMd),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const ValueKey('render_health_retry'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: RenderDesignTokens.errorForeground,
                  backgroundColor: RenderDesignTokens.cardSurface,
                  side: const BorderSide(color: RenderDesignTokens.errorBorder),
                ),
                onPressed: options.retryHealth,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Thử lại kết nối'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRenderFormContent(
    BuildContext context, {
    required bool busy,
    required LoginViewOptions options,
    required SessionController? session,
  }) {
    final theme = Theme.of(context);
    final tightKeyboard = hasTightKeyboardSpace(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!tightKeyboard) ...[
          Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: RenderDesignTokens.softGreenSurface,
                borderRadius: BorderRadius.circular(
                  RenderDesignTokens.radiusHero,
                ),
                border: Border.all(color: RenderDesignTokens.softGreenBorder),
              ),
              child: const Padding(
                padding: EdgeInsets.all(RenderDesignTokens.spaceLg),
                child: Icon(
                  Icons.shopping_basket_rounded,
                  size: 38,
                  color: RenderDesignTokens.deepGreen,
                ),
              ),
            ),
          ),
          const SizedBox(height: RenderDesignTokens.spaceMd),
          Text(
            'Đăng nhập',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: RenderDesignTokens.spaceXs),
          Text(
            'Đăng nhập bằng tài khoản khách hàng, tiểu thương hoặc người đi chợ hộ.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: RenderDesignTokens.inkSecondary,
            ),
          ),
          const SizedBox(height: RenderDesignTokens.spaceLg),
        ] else ...[
          Text('Đăng nhập', style: theme.textTheme.titleMedium),
          const SizedBox(height: RenderDesignTokens.spaceSm),
        ],
        _buildRenderHealthCard(
          context,
          options: options,
          tightKeyboard: tightKeyboard,
        ),
        SizedBox(
          height: tightKeyboard
              ? RenderDesignTokens.spaceMd
              : RenderDesignTokens.spaceLg,
        ),
        RenderSurfaceCard(
          borderRadius: RenderDesignTokens.radiusDialog,
          padding: EdgeInsets.all(
            tightKeyboard
                ? RenderDesignTokens.spaceMd
                : RenderDesignTokens.spaceXl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!tightKeyboard)
                const RenderSectionHeader(
                  title: 'Thông tin tài khoản',
                  icon: Icons.verified_user_outlined,
                ),
              TextFormField(
                key: const ValueKey('login_email'),
                enabled: !busy,
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                enableSuggestions: false,
                autofillHints: null,
                enableIMEPersonalizedLearning: false,
                enableInteractiveSelection: false,
                contextMenuBuilder: null,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(
                    Icons.email_outlined,
                    color: RenderDesignTokens.deepGreen,
                  ),
                ),
                validator: AuthValidators.email,
              ),
              const SizedBox(height: RenderDesignTokens.spaceMd),
              TextFormField(
                key: const ValueKey('login_password'),
                enabled: !busy,
                controller: _passwordController,
                obscureText: _hidePassword,
                autocorrect: false,
                enableSuggestions: false,
                autofillHints: null,
                enableIMEPersonalizedLearning: false,
                enableInteractiveSelection: false,
                contextMenuBuilder: null,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: null,
                decoration: InputDecoration(
                  labelText: 'Mật khẩu',
                  prefixIcon: const Icon(
                    Icons.lock_outline,
                    color: RenderDesignTokens.deepGreen,
                  ),
                  suffixIcon: IconButton(
                    tooltip: _hidePassword ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                    onPressed: busy
                        ? null
                        : () => setState(() => _hidePassword = !_hidePassword),
                    icon: Icon(
                      _hidePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: AuthValidators.loginPassword,
              ),
              const SizedBox(height: RenderDesignTokens.spaceLg),
              if (busy) ...[
                const Center(child: CircularProgressIndicator()),
                const SizedBox(height: RenderDesignTokens.spaceMd),
              ],
              if (session?.failure != null) ...[
                RenderSurfaceCard(
                  backgroundColor: RenderDesignTokens.errorSurface,
                  borderColor: RenderDesignTokens.errorBorder,
                  borderRadius: RenderDesignTokens.radiusControl,
                  padding: const EdgeInsets.all(RenderDesignTokens.spaceMd),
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
                      const SizedBox(width: RenderDesignTokens.spaceSm),
                      Expanded(
                        child: Text(
                          session!.failure!.message,
                          key: const ValueKey('auth_error'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: RenderDesignTokens.errorForeground,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: RenderDesignTokens.spaceMd),
              ],
              FilledButton(
                key: const ValueKey('login_submit'),
                onPressed: busy || options.ready != true ? null : _submit,
                child: const Text('Đăng nhập'),
              ),
              const SizedBox(height: RenderDesignTokens.spaceSm),
              OutlinedButton(
                key: const ValueKey('open_register'),
                onPressed: busy || options.ready != true ? null : _openRegister,
                child: const Text('Chưa có tài khoản? Đăng ký'),
              ),
            ],
          ),
        ),
        if (!tightKeyboard) ...[
          const SizedBox(height: RenderDesignTokens.spaceMd),
          const RenderInfoBanner(
            icon: Icons.shield_outlined,
            backgroundColor: RenderDesignTokens.softCreamTint,
            borderColor: RenderDesignTokens.cardBorder,
            iconColor: RenderDesignTokens.inkSecondary,
            textColor: RenderDesignTokens.inkSecondary,
            message:
                'Phiên đăng nhập được lưu an toàn trên thiết bị và xác minh lại khi mở ứng dụng. Không lưu mật khẩu; đăng xuất sẽ xóa phiên.',
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.maybeOf(context);
    final busy = _working || session?.busy == true;
    final renderMode = _renderMode;
    final options = widget.options;
    final demoMarket = renderMode ? null : CartScope.maybeOf(context)?.market;
    final theme = Theme.of(context);
    final tightKeyboard = hasTightKeyboardSpace(context);
    return Scaffold(
      appBar: tightKeyboard
          ? null
          : AppBar(
              title: const Text('Đi Chợ Hộ'),
              actions: renderMode
                  ? null
                  : [IgnorePointer(ignoring: busy, child: const CartButton())],
            ),
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.all(
            renderMode
                ? (tightKeyboard
                      ? RenderDesignTokens.spaceMd
                      : RenderDesignTokens.spaceXl)
                : RenderDesignTokens.spaceXxl,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: renderMode
                    ? RenderDesignTokens.maxAuthCardWidth
                    : 480,
              ),
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: renderMode
                    ? _buildRenderFormContent(
                        context,
                        busy: busy,
                        options: options!,
                        session: session,
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Icon(
                            Icons.shopping_basket_outlined,
                            size: 64,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Đăng nhập',
                            style: theme.textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 8),
                          const Text('Đi chợ thuận tiện, nhận hàng tận nơi.'),
                          const SizedBox(height: 24),
                          TextFormField(
                            key: const ValueKey('login_email'),
                            enabled: !busy,
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            enableSuggestions: true,
                            autofillHints: null,
                            enableIMEPersonalizedLearning: true,
                            enableInteractiveSelection: null,
                            contextMenuBuilder: _defaultContextMenuBuilder,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              prefixIcon: Icon(Icons.email_outlined),
                              border: OutlineInputBorder(),
                            ),
                            validator: AuthValidators.email,
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            key: const ValueKey('login_password'),
                            enabled: !busy,
                            controller: _passwordController,
                            obscureText: _hidePassword,
                            autocorrect: false,
                            enableSuggestions: false,
                            autofillHints: null,
                            enableIMEPersonalizedLearning: true,
                            enableInteractiveSelection: null,
                            contextMenuBuilder: _defaultContextMenuBuilder,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _submit(),
                            decoration: InputDecoration(
                              labelText: 'Mật khẩu',
                              prefixIcon: const Icon(Icons.lock_outline),
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(
                                tooltip: _hidePassword
                                    ? 'Hiện mật khẩu'
                                    : 'Ẩn mật khẩu',
                                onPressed: busy
                                    ? null
                                    : () => setState(
                                        () => _hidePassword = !_hidePassword,
                                      ),
                                icon: Icon(
                                  _hidePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                            validator: AuthValidators.loginPassword,
                          ),
                          const SizedBox(height: 24),
                          if (busy)
                            const Center(child: CircularProgressIndicator()),
                          if (session?.failure != null)
                            Text(
                              session!.failure!.message,
                              key: const ValueKey('auth_error'),
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          FilledButton(
                            key: const ValueKey('login_submit'),
                            onPressed: busy ? null : _submit,
                            child: const Text('Đăng nhập'),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            key: const ValueKey('open_register'),
                            onPressed: busy ? null : _openRegister,
                            child: const Text('Chưa có tài khoản? Đăng ký'),
                          ),
                          const SizedBox(height: 24),
                          const Divider(),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            key: const ValueKey('open_full_demo'),
                            onPressed: busy
                                ? null
                                : () {
                                    FocusScope.of(context).unfocus();
                                    Navigator.push<void>(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => const DemoHomePage(),
                                      ),
                                    );
                                  },
                            icon: const Icon(Icons.explore_outlined),
                            label: const Text('Trải nghiệm demo đầy đủ'),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            key: const ValueKey('open_market_demo'),
                            onPressed: busy ? null : _openMarketDemo,
                            icon: const Icon(Icons.storefront_outlined),
                            label: const Text('Demo chọn chợ · Dữ liệu mẫu'),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Trải nghiệm dữ liệu mẫu; không đăng nhập hoặc đặt đơn thật.',
                            textAlign: TextAlign.center,
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('open_orders_demo'),
                            onPressed: busy
                                ? null
                                : () {
                                    FocusScope.of(context).unfocus();
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const DemoOrderListPage(),
                                      ),
                                    );
                                  },
                            icon: const Icon(Icons.receipt_long_outlined),
                            label: const Text('Đơn hàng · Demo'),
                          ),
                          if (demoMarket != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              'Chợ mẫu đã chọn: ${demoMarket.name}',
                              key: const ValueKey('selected_demo_market'),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              key: const ValueKey('open_market_directory_demo'),
                              onPressed: busy
                                  ? null
                                  : () {
                                      FocusScope.of(context).unfocus();
                                      Navigator.push<void>(
                                        context,
                                        MaterialPageRoute<void>(
                                          builder: (context) => MarketAreaPage(
                                            market: demoMarket,
                                          ),
                                        ),
                                      );
                                    },
                              icon: const Icon(Icons.category_outlined),
                              label: const Text(
                                'Demo xem khu vực và gian hàng',
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          Text(
                            session == null
                                ? 'Đăng nhập tài khoản khách hàng. Chức năng đang chờ kết nối Backend.'
                                : 'Đăng nhập tài khoản khách hàng.',
                            textAlign: TextAlign.center,
                          ),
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
