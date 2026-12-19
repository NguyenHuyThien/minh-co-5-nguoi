import 'package:flutter/material.dart';
import '../state/session_controller.dart';
import '../state/session_scope.dart';
import 'login_page.dart';

class SessionGate extends StatelessWidget {
  const SessionGate({super.key});
  @override
  Widget build(BuildContext context) {
    final session = SessionScope.maybeOf(context);
    if (session == null || session.status == SessionStatus.signedOut) {
      return const LoginPage();
    }
    if (session.status == SessionStatus.signedIn) {
      final user = session.user!;
      return Scaffold(
        appBar: AppBar(title: const Text('Tài khoản khách hàng')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  user.fullName,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text(user.email),
                if (user.phone != null) Text(user.phone!),
                const SizedBox(height: 16),
                const Text(
                  'Danh mục, đơn hàng và khiếu nại bằng API chưa được tích hợp. Dữ liệu demo được giữ riêng.',
                ),
                OutlinedButton(
                  key: const ValueKey('session_recheck'),
                  onPressed: session.busy ? null : session.restoreSession,
                  child: const Text('Kiểm tra lại phiên'),
                ),
                FilledButton(
                  key: const ValueKey('session_logout'),
                  onPressed: session.busy ? null : session.logout,
                  child: const Text('Đăng xuất local'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Kiểm tra phiên đăng nhập')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (session.status == SessionStatus.checking) ...[
                  const CircularProgressIndicator(),
                  Text(
                    session.logoutPending
                        ? 'Đang đăng xuất local…'
                        : 'Đang kiểm tra phiên…',
                  ),
                ] else ...[
                  Text(
                    session.logoutPending
                        ? 'Chưa đăng xuất hoàn tất. Các thao tác API đang bị khóa.'
                        : 'Chưa xác minh được phiên. Các thao tác API đang bị khóa.',
                  ),
                  Text(session.failure?.message ?? 'Vui lòng thử lại.'),
                  FilledButton(
                    key: const ValueKey('retry_session'),
                    onPressed: session.busy
                        ? null
                        : (session.logoutPending
                              ? session.logout
                              : session.restoreSession),
                    child: Text(
                      session.logoutPending
                          ? 'Thử lại đăng xuất'
                          : 'Thử lại kiểm tra phiên',
                    ),
                  ),
                  if (!session.logoutPending)
                    TextButton(
                      key: const ValueKey('session_failed_logout'),
                      onPressed: session.busy ? null : session.logout,
                      child: const Text('Đăng xuất local'),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
