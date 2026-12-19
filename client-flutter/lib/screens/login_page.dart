import '../state/session_scope.dart';
import '../utils/keyboard_layout.dart';
import '../widgets/demo_market_picker.dart';
import 'demo_home_page.dart';
import 'demo_order_list_page.dart';
import 'package:flutter/material.dart';

import '../state/cart_scope.dart';
import '../widgets/cart_button.dart';
import '../validators/auth_validators.dart';
import 'market_area_page.dart';
import 'register_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _hidePassword = true;
  bool _working = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _openMarketDemo() => chooseDemoMarket(context);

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
            content: Text('Chức năng đăng nhập đang chờ kết nối Backend.'),
          ),
        );
      return;
    }
    setState(() => _working = true);
    try {
      final success = await session.login(
        email: _emailController.text,
        password: _passwordController.text,
      );
      if (!mounted) return;
      if (success) _passwordController.clear();
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _openRegister() async {
    final email = await Navigator.push<String>(
      context,
      MaterialPageRoute<String>(builder: (_) => const RegisterPage()),
    );
    if (!mounted || email == null) return;
    _emailController.text = email;
    _passwordController.clear();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Đăng ký thành công. Vui lòng đăng nhập.'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.maybeOf(context);
    final busy = _working || session?.busy == true;
    final demoMarket = CartScope.maybeOf(context)?.market;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: hasTightKeyboardSpace(context)
          ? null
          : AppBar(
              title: const Text('Đi Chợ Hộ'),
              actions: [
                IgnorePointer(ignoring: busy, child: const CartButton()),
              ],
            ),
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.shopping_basket_outlined,
                      size: 64,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 16),
                    Text('Đăng nhập', style: theme.textTheme.headlineMedium),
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
                    if (busy) const Center(child: CircularProgressIndicator()),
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
                                  builder: (_) => const DemoOrderListPage(),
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
                                    builder: (context) =>
                                        MarketAreaPage(market: demoMarket),
                                  ),
                                );
                              },
                        icon: const Icon(Icons.category_outlined),
                        label: const Text('Demo xem khu vực và gian hàng'),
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
