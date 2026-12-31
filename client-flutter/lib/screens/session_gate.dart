import 'package:flutter/material.dart';
import '../services/catalog_http_client.dart';
import '../services/market_location_service.dart';
import '../state/session_controller.dart';
import '../state/session_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/render_ui_surfaces.dart';
import 'api_session_page.dart';
import 'login_page.dart';
import 'merchant_session_page.dart';
import 'shopper_session_page.dart';

class SessionGate extends StatelessWidget {
  const SessionGate({
    super.key,
    this.catalogClientFactory,
    this.marketLocationService,
    this.loginOptions,
    this.allowOrderCreation = false,
    this.now,
  });
  final CatalogHttpClient Function(SessionController session)?
  catalogClientFactory;
  final MarketLocationService? marketLocationService;
  final LoginViewOptions? loginOptions;
  final bool allowOrderCreation;
  final DateTime Function()? now;
  @override
  Widget build(BuildContext context) {
    final session = SessionScope.maybeOf(context);
    if (session == null || session.status == SessionStatus.signedOut) {
      return LoginPage(options: loginOptions);
    }
    if (session.status == SessionStatus.signedIn) {
      final user = session.user!;
      if (catalogClientFactory != null) {
        final sessionKey = ValueKey((session, session.sessionRevision));
        if (user.role == 'shopper') {
          return ShopperSessionPage(
            key: sessionKey,
            session: session,
            catalogClientFactory: catalogClientFactory!,
          );
        }
        if (user.role == 'merchant') {
          return MerchantSessionPage(
            key: sessionKey,
            session: session,
            catalogClientFactory: catalogClientFactory!,
          );
        }
        if (user.role == 'customer') {
          return ApiSessionPage(
            key: sessionKey,
            session: session,
            catalogClientFactory: catalogClientFactory!,
            locationService: marketLocationService,
            enableCart: loginOptions != null,
            allowOrderCreation: allowOrderCreation,
            now: now,
          );
        }
        return Scaffold(
          appBar: AppBar(title: const Text('Vai trò không được hỗ trợ')),
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Tài khoản này không hỗ trợ trên ứng dụng Đi Chợ Hộ.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      key: const ValueKey('session_logout'),
                      onPressed: session.busy ? null : session.logout,
                      child: const Text('Đăng xuất'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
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
    final renderMode = loginOptions != null;
    if (renderMode) {
      final theme = Theme.of(context);
      final isChecking = session.status == SessionStatus.checking;
      return Scaffold(
        appBar: AppBar(title: const Text('Kiểm tra phiên đăng nhập')),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(RenderDesignTokens.spaceXl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: RenderDesignTokens.maxAuthCardWidth,
                ),
                child: isChecking
                    ? RenderSurfaceCard(
                        borderRadius: RenderDesignTokens.radiusHero,
                        padding: const EdgeInsets.symmetric(
                          horizontal: RenderDesignTokens.spaceXxl,
                          vertical: 28,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: RenderStatusPill(
                                label: session.logoutPending
                                    ? 'Đang đăng xuất'
                                    : 'Đang khôi phục phiên',
                                icon: session.logoutPending
                                    ? Icons.logout_rounded
                                    : Icons.verified_user_outlined,
                                backgroundColor:
                                    RenderDesignTokens.softGreenSurface,
                                borderColor: RenderDesignTokens.softGreenBorder,
                                foregroundColor: RenderDesignTokens.deepGreen,
                              ),
                            ),
                            const SizedBox(height: RenderDesignTokens.spaceXl),
                            const Center(child: CircularProgressIndicator()),
                            const SizedBox(height: RenderDesignTokens.spaceLg),
                            Text(
                              session.logoutPending
                                  ? 'Đang đăng xuất…'
                                  : 'Đang kiểm tra phiên…',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: RenderDesignTokens.spaceSm),
                            Text(
                              session.logoutPending
                                  ? 'Đang xóa phiên đăng nhập đã lưu trên thiết bị.'
                                  : 'Đang xác minh lại phiên đăng nhập của bạn…',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: RenderDesignTokens.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      )
                    : RenderStatusStateView(
                        icon: session.logoutPending
                            ? Icons.logout_rounded
                            : Icons.wifi_off_outlined,
                        iconBackground: RenderDesignTokens.errorSurface,
                        iconColor: RenderDesignTokens.errorForeground,
                        title: session.logoutPending
                            ? 'Chưa đăng xuất hoàn tất. Vui lòng thử lại.'
                            : 'Chưa xác minh được phiên đăng nhập.',
                        message:
                            session.failure?.message ?? 'Vui lòng thử lại.',
                        action: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: RenderStatusPill(
                                label: session.logoutPending
                                    ? 'Cần thử lại đăng xuất'
                                    : 'Cần xác minh lại phiên',
                                icon: Icons.lock_outline_rounded,
                                backgroundColor:
                                    RenderDesignTokens.warningSurface,
                                borderColor: RenderDesignTokens.warningBorder,
                                foregroundColor:
                                    RenderDesignTokens.warningForeground,
                                compact: true,
                              ),
                            ),
                            const SizedBox(height: RenderDesignTokens.spaceMd),
                            RenderInfoBanner(
                              icon: Icons.shield_outlined,
                              backgroundColor: RenderDesignTokens.softCreamTint,
                              borderColor: RenderDesignTokens.cardBorder,
                              iconColor: RenderDesignTokens.inkSecondary,
                              textColor: RenderDesignTokens.inkSecondary,
                              message: session.logoutPending
                                  ? 'Vui lòng thử lại để hoàn tất đăng xuất trước khi tiếp tục.'
                                  : 'Phiên đăng nhập vẫn được giữ trên thiết bị. Hãy thử kiểm tra lại khi mạng ổn định hoặc đăng xuất để đăng nhập lại.',
                            ),
                            const SizedBox(height: RenderDesignTokens.spaceLg),
                            FilledButton.icon(
                              key: const ValueKey('retry_session'),
                              onPressed: session.busy
                                  ? null
                                  : (session.logoutPending
                                        ? session.logout
                                        : session.restoreSession),
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: Text(
                                session.logoutPending
                                    ? 'Thử lại đăng xuất'
                                    : 'Thử lại kiểm tra phiên',
                              ),
                            ),
                            if (!session.logoutPending) ...[
                              const SizedBox(
                                height: RenderDesignTokens.spaceSm,
                              ),
                              OutlinedButton.icon(
                                key: const ValueKey('session_failed_logout'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor:
                                      RenderDesignTokens.errorForeground,
                                  side: const BorderSide(
                                    color: RenderDesignTokens.errorBorder,
                                  ),
                                ),
                                onPressed: session.busy ? null : session.logout,
                                icon: const Icon(
                                  Icons.logout_rounded,
                                  size: 18,
                                ),
                                label: const Text('Đăng xuất'),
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
