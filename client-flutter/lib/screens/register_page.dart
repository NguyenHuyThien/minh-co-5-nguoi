import '../state/session_scope.dart';
import '../theme/app_theme.dart';
import '../utils/keyboard_layout.dart';
import '../widgets/render_ui_surfaces.dart';
import 'package:flutter/material.dart';

import '../validators/auth_validators.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key, this.renderMode = false, this.hostLabel});

  final bool renderMode;
  final String? hostLabel;

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage>
    with KeepFieldVisibleOnResize<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _hidePassword = true;
  bool _working = false;
  bool _hideConfirmPassword = true;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final session = SessionScope.maybeOf(context);
    if (_working ||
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
            content: Text('Chức năng đăng ký đang chờ kết nối Backend.'),
          ),
        );
      return;
    }
    setState(() => _working = true);
    try {
      final user = await session.register(
        fullName: _nameController.text,
        email: _emailController.text,
        phone: _phoneController.text,
        password: _passwordController.text,
      );
      if (!mounted || user == null) return;
      _passwordController.clear();
      _confirmController.clear();
      final route = ModalRoute.of(context);
      if (route == null || !route.isCurrent) return;
      Navigator.pop(context, user.email);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  static Widget _defaultContextMenuBuilder(
    BuildContext context,
    EditableTextState editableTextState,
  ) => AdaptiveTextSelectionToolbar.editableText(
    editableTextState: editableTextState,
  );

  InputDecoration _fieldDecoration({
    required String labelText,
    required IconData icon,
    String? hintText,
    String? helperText,
    Widget? suffixIcon,
  }) {
    if (!widget.renderMode) {
      return InputDecoration(
        labelText: labelText,
        hintText: hintText,
        helperText: helperText,
        prefixIcon: Icon(icon),
        border: const OutlineInputBorder(),
        suffixIcon: suffixIcon,
      );
    }
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      helperText: helperText,
      prefixIcon: Icon(icon, color: RenderDesignTokens.deepGreen),
      suffixIcon: suffixIcon,
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.maybeOf(context);
    final busy = _working || session?.busy == true;
    final renderMode = widget.renderMode;
    final theme = Theme.of(context);
    final tightKeyboard = hasTightKeyboardSpace(context);
    final fieldGap = renderMode
        ? RenderDesignTokens.spaceMd
        : RenderDesignTokens.spaceLg;
    final formFields = <Widget>[
      TextFormField(
        key: const ValueKey('register_name'),
        enabled: !busy,
        controller: _nameController,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        autofillHints: null,
        enableSuggestions: !renderMode,
        enableIMEPersonalizedLearning: !renderMode,
        decoration: _fieldDecoration(
          labelText: 'Họ tên',
          icon: Icons.person_outline,
        ),
        validator: AuthValidators.fullName,
      ),
      SizedBox(height: fieldGap),
      TextFormField(
        key: const ValueKey('register_email'),
        enabled: !busy,
        controller: _emailController,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.next,
        autocorrect: false,
        autofillHints: null,
        enableSuggestions: !renderMode,
        enableIMEPersonalizedLearning: !renderMode,
        enableInteractiveSelection: renderMode ? false : null,
        contextMenuBuilder: renderMode ? null : _defaultContextMenuBuilder,
        decoration: _fieldDecoration(
          labelText: 'Email',
          icon: Icons.email_outlined,
        ),
        validator: AuthValidators.email,
      ),
      SizedBox(height: fieldGap),
      TextFormField(
        key: const ValueKey('register_phone'),
        enabled: !busy,
        controller: _phoneController,
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.next,
        autofillHints: null,
        enableSuggestions: !renderMode,
        enableIMEPersonalizedLearning: !renderMode,
        enableInteractiveSelection: renderMode ? false : null,
        contextMenuBuilder: renderMode ? null : _defaultContextMenuBuilder,
        decoration: _fieldDecoration(
          labelText: 'Số điện thoại',
          hintText: 'Ví dụ: 0912345678',
          icon: Icons.phone_outlined,
        ),
        validator: AuthValidators.phone,
      ),
      SizedBox(height: fieldGap),
      TextFormField(
        key: const ValueKey('register_password'),
        enabled: !busy,
        controller: _passwordController,
        obscureText: _hidePassword,
        autocorrect: false,
        enableSuggestions: false,
        autofillHints: null,
        enableIMEPersonalizedLearning: !renderMode,
        enableInteractiveSelection: renderMode ? false : null,
        contextMenuBuilder: renderMode ? null : _defaultContextMenuBuilder,
        textInputAction: TextInputAction.next,
        decoration: _fieldDecoration(
          labelText: 'Mật khẩu',
          helperText: 'Tối thiểu 8 ký tự',
          icon: Icons.lock_outline,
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
        validator: AuthValidators.registerPassword,
      ),
      SizedBox(height: fieldGap),
      TextFormField(
        key: const ValueKey('register_confirm'),
        enabled: !busy,
        controller: _confirmController,
        obscureText: _hideConfirmPassword,
        autocorrect: false,
        enableSuggestions: false,
        autofillHints: null,
        enableIMEPersonalizedLearning: !renderMode,
        enableInteractiveSelection: renderMode ? false : null,
        contextMenuBuilder: renderMode ? null : _defaultContextMenuBuilder,
        textInputAction: TextInputAction.done,
        onFieldSubmitted: renderMode ? null : (_) => _submit(),
        decoration: _fieldDecoration(
          labelText: 'Xác nhận mật khẩu',
          icon: Icons.lock_outline,
          suffixIcon: IconButton(
            tooltip: _hideConfirmPassword
                ? 'Hiện mật khẩu xác nhận'
                : 'Ẩn mật khẩu xác nhận',
            onPressed: busy
                ? null
                : () => setState(
                    () => _hideConfirmPassword = !_hideConfirmPassword,
                  ),
            icon: Icon(
              _hideConfirmPassword
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
          ),
        ),
        validator: (value) =>
            AuthValidators.confirmPassword(value, _passwordController.text),
      ),
      SizedBox(
        height: renderMode
            ? RenderDesignTokens.spaceLg
            : RenderDesignTokens.spaceXxl,
      ),
      if (busy) ...[
        const Center(child: CircularProgressIndicator()),
        if (renderMode) const SizedBox(height: RenderDesignTokens.spaceMd),
      ],
      if (session?.failure != null) ...[
        if (renderMode)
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
          )
        else
          Text(
            session!.failure!.message,
            key: const ValueKey('auth_error'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (renderMode) const SizedBox(height: RenderDesignTokens.spaceMd),
      ],
      FilledButton(
        key: const ValueKey('register_submit'),
        onPressed: busy ? null : _submit,
        child: const Text('Đăng ký'),
      ),
      const SizedBox(height: RenderDesignTokens.spaceSm),
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Đã có tài khoản? Đăng nhập'),
      ),
    ];

    return Scaffold(
      appBar: tightKeyboard
          ? null
          : AppBar(title: const Text('Đăng ký khách hàng')),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (renderMode) ...[
                      if (!tightKeyboard) ...[
                        Center(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: RenderDesignTokens.softGreenSurface,
                              borderRadius: BorderRadius.circular(
                                RenderDesignTokens.radiusHero,
                              ),
                              border: Border.all(
                                color: RenderDesignTokens.softGreenBorder,
                              ),
                            ),
                            child: const Padding(
                              padding: EdgeInsets.all(14),
                              child: Icon(
                                Icons.person_add_alt_1_rounded,
                                size: 34,
                                color: RenderDesignTokens.deepGreen,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: RenderDesignTokens.spaceMd),
                        Text(
                          'Tạo tài khoản Đi Chợ Hộ',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall,
                        ),
                        const SizedBox(height: RenderDesignTokens.spaceXs),
                        Text(
                          'Dành cho khách hàng mua sắm tại chợ truyền thống.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: RenderDesignTokens.inkSecondary,
                          ),
                        ),
                        const SizedBox(height: RenderDesignTokens.spaceLg),
                      ] else ...[
                        Text(
                          'Tạo tài khoản Đi Chợ Hộ',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: RenderDesignTokens.spaceSm),
                      ],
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
                                title: 'Thông tin khách hàng',
                                icon: Icons.badge_outlined,
                              ),
                            ...formFields,
                          ],
                        ),
                      ),
                      if (!tightKeyboard) ...[
                        const SizedBox(height: RenderDesignTokens.spaceMd),
                        RenderInfoBanner(
                          icon: Icons.info_outline_rounded,
                          backgroundColor: RenderDesignTokens.softCreamTint,
                          borderColor: RenderDesignTokens.cardBorder,
                          iconColor: RenderDesignTokens.inkSecondary,
                          textColor: RenderDesignTokens.inkSecondary,
                          message: session == null
                              ? 'Chức năng đăng ký tạm chưa khả dụng. Thông tin chưa được gửi hoặc lưu vào thiết bị.'
                              : 'Đăng ký không tạo phiên đăng nhập. Vui lòng đăng nhập sau khi tạo tài khoản.',
                        ),
                      ],
                    ] else ...[
                      Text(
                        'Tạo tài khoản Đi Chợ Hộ',
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      const Text('Dành cho khách hàng mua sắm tại chợ.'),
                      const SizedBox(height: 24),
                      ...formFields,
                      const SizedBox(height: 16),
                      Text(
                        session == null
                            ? 'Đăng ký đang chờ kết nối Backend. Thông tin chưa được gửi hoặc lưu vào thiết bị.'
                            : 'Đăng ký không tạo phiên đăng nhập. Vui lòng đăng nhập sau khi tạo tài khoản.',
                        textAlign: TextAlign.center,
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
