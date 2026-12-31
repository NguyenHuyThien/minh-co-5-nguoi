import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

import '../theme/app_theme.dart';

/// Tạo ma trận mã QR thuần Dart từ chuỗi VietQR EMVCo do backend trả về.
/// Trả về `null` nếu payload rỗng hoặc vượt giới hạn dung lượng chuẩn QR.
QrImage? buildVietQrMatrix(
  String? payload, {
  int errorCorrectLevel = QrErrorCorrectLevel.M,
}) {
  final trimmed = payload?.trim() ?? '';
  if (trimmed.isEmpty) return null;
  try {
    final bytes = Uint8List.fromList(utf8.encode(trimmed));
    final qrCode = QrCode.fromUint8List(
      data: bytes,
      errorCorrectLevel: errorCorrectLevel,
    );
    return QrImage(qrCode);
  } catch (_) {
    return null;
  }
}

/// Vẽ ma trận QR với vùng trống chuẩn ISO/IEC 18004 (mặc định 4 module) và độ tương phản cao.
class VietQrPainter extends CustomPainter {
  const VietQrPainter({
    required this.qrImage,
    this.quietZoneModules = 4,
    this.darkColor = Colors.black,
    this.lightColor = Colors.white,
  });

  final QrImage qrImage;
  final int quietZoneModules;
  final Color darkColor;
  final Color lightColor;

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    if (side <= 0) return;

    final offsetX = (size.width - side) / 2;
    final offsetY = (size.height - side) / 2;

    final bgPaint = Paint()
      ..color = lightColor
      ..style = PaintingStyle.fill;
    canvas.drawRect(Rect.fromLTWH(offsetX, offsetY, side, side), bgPaint);

    final moduleCount = qrImage.moduleCount;
    final totalModules = moduleCount + quietZoneModules * 2;
    if (totalModules <= 0) return;
    final moduleSize = side / totalModules;

    final darkPaint = Paint()
      ..color = darkColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = false;

    for (var row = 0; row < moduleCount; row++) {
      for (var col = 0; col < moduleCount; col++) {
        if (!qrImage.isDark(row, col)) continue;
        final left = offsetX + (col + quietZoneModules) * moduleSize;
        final top = offsetY + (row + quietZoneModules) * moduleSize;
        final right = offsetX + (col + quietZoneModules + 1) * moduleSize;
        final bottom = offsetY + (row + quietZoneModules + 1) * moduleSize;
        canvas.drawRect(Rect.fromLTRB(left, top, right, bottom), darkPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant VietQrPainter oldDelegate) =>
      oldDelegate.qrImage != qrImage ||
      oldDelegate.quietZoneModules != quietZoneModules ||
      oldDelegate.darkColor != darkColor ||
      oldDelegate.lightColor != lightColor;
}

/// Khối hiển thị mã VietQR vẽ cục bộ từ `qr_payload` do backend tạo.
/// Khi thiếu hoặc lỗi payload, tự động chuyển sang trạng thái dự phòng an toàn.
class VietQrCodeBox extends StatefulWidget {
  const VietQrCodeBox({
    super.key,
    required this.qrPayload,
    required this.amountText,
    required this.reference,
    this.bankLabel,
    this.maxSize = 220,
    this.errorCorrectLevel = QrErrorCorrectLevel.M,
  });

  final String? qrPayload;
  final String amountText;
  final String reference;
  final String? bankLabel;
  final double maxSize;
  final int errorCorrectLevel;

  @override
  State<VietQrCodeBox> createState() => _VietQrCodeBoxState();
}

class _VietQrCodeBoxState extends State<VietQrCodeBox> {
  QrImage? _qrImage;

  @override
  void initState() {
    super.initState();
    _qrImage = buildVietQrMatrix(
      widget.qrPayload,
      errorCorrectLevel: widget.errorCorrectLevel,
    );
  }

  @override
  void didUpdateWidget(covariant VietQrCodeBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.qrPayload != widget.qrPayload ||
        oldWidget.errorCorrectLevel != widget.errorCorrectLevel) {
      _qrImage = buildVietQrMatrix(
        widget.qrPayload,
        errorCorrectLevel: widget.errorCorrectLevel,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qrImage = _qrImage;

    if (qrImage == null) {
      return DecoratedBox(
        key: const ValueKey('bank_transfer_qr_unavailable'),
        decoration: BoxDecoration(
          color: RenderDesignTokens.warningSurface,
          borderRadius: BorderRadius.circular(RenderDesignTokens.radiusControl),
          border: Border.all(color: RenderDesignTokens.warningBorder),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.qr_code_2_outlined,
                  size: 20,
                  color: RenderDesignTokens.warningForeground,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Chưa thể hiển thị hình mã VietQR từ dữ liệu hiện tại. '
                  'Bạn vẫn có thể sao chép chính xác thông tin chuyển khoản bên dưới '
                  'hoặc kéo làm mới.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: RenderDesignTokens.inkPrimary,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final bankLabel = widget.bankLabel?.trim();
    return DecoratedBox(
      key: const ValueKey('bank_transfer_qr_code'),
      decoration: BoxDecoration(
        color: RenderDesignTokens.softCreamTint,
        borderRadius: BorderRadius.circular(RenderDesignTokens.radiusCard),
        border: Border.all(color: RenderDesignTokens.softGreenBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final available = constraints.maxWidth.isFinite
                ? math.max(0.0, constraints.maxWidth - 28)
                : widget.maxSize;
            final qrSide = available <= 0
                ? widget.maxSize
                : math.min(widget.maxSize, available);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (bankLabel != null && bankLabel.isNotEmpty) ...[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: RenderDesignTokens.softGreenSurface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: RenderDesignTokens.softGreenBorder,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.qr_code_2_rounded,
                            size: 15,
                            color: RenderDesignTokens.deepGreen,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              'VietQR · $bankLabel',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: RenderDesignTokens.deepGreenDark,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: RenderDesignTokens.cardBorder),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Semantics(
                      label:
                          'Mã VietQR chuyển khoản số tiền ${widget.amountText} với mã đối soát ${widget.reference}',
                      image: true,
                      child: CustomPaint(
                        key: const ValueKey('bank_transfer_qr_canvas'),
                        size: Size.square(qrSide),
                        painter: VietQrPainter(qrImage: qrImage),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Quét mã VietQR bằng ứng dụng ngân hàng để tự điền đúng số tiền '
                  '${widget.amountText} và nội dung ${widget.reference}.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: RenderDesignTokens.inkSecondary,
                    height: 1.35,
                    fontFeatures: RenderDesignTokens.tabularFigures,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
