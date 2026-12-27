import 'dart:io';
import 'package:flutter/material.dart';
import 'render_probe.dart';

void main() => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    home: RenderForm(probe: RenderProbe(), report: publishCounts),
  ),
);

// Chỉ xuất số liệu sau khi hủy phiên. Tệp cache riêng của APK kiểm thử.
Future<void> publishCounts(List<int> values) async {
  final file = File('${Directory.systemTemp.path}/render_counts_v1');
  await file.writeAsString(values.join(' '), flush: true);
}

class RenderForm extends StatefulWidget {
  const RenderForm({super.key, required this.probe, required this.report});
  final RenderProbe probe;
  final Future<void> Function(List<int>) report;
  @override
  State<RenderForm> createState() => _RenderFormState();
}

class _RenderFormState extends State<RenderForm> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  int? _health;
  bool _started = false;
  bool _finished = false;
  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    final code = await widget.probe.health();
    if (mounted) setState(() => _health = code);
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    widget.probe.finish();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_started ||
        _health != 200 ||
        _email.text.trim().isEmpty ||
        _password.text.isEmpty) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _started = true);
    final run = widget.probe.run(_email.text, _password.text);
    _password.clear();
    _email.clear();
    await run;
    if (!mounted) return;
    final c = widget.probe.counts;
    setState(() => _finished = true);
    try {
      await widget.report([
        c.httpCodes[200] ?? 0,
        c.httpCodes.keys.firstWhere((k) => k != 200, orElse: () => 0),
        c.login,
        c.me,
        c.authenticated,
        c.matched,
        c.markets,
        c.areas,
        c.stalls,
        c.pages,
        c.products,
        c.details,
        c.completed,
        c.cleared,
      ]);
    } on FileSystemException {
      // Kết quả vẫn có trên thiết bị.
    }
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool secret = false,
  }) => TextField(
    controller: controller,
    obscureText: secret,
    enableSuggestions: false,
    autocorrect: false,
    autofillHints: null,
    enableIMEPersonalizedLearning: false,
    enableInteractiveSelection: false,
    keyboardType: secret
        ? TextInputType.visiblePassword
        : TextInputType.emailAddress,
    textInputAction: secret ? TextInputAction.done : TextInputAction.next,
    onChanged: (_) => setState(() {}),
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final counts = widget.probe.counts;
    return Scaffold(
      appBar: AppBar(title: const Text('Đi Chợ Hộ · Render')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_health == null)
                const LinearProgressIndicator()
              else if (_started) ...[
                if (!_finished) const LinearProgressIndicator(),
                const SizedBox(height: 18),
                Text(
                  counts.summary,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Đạt 1 = khớp tài khoản, customer active và hoàn tất danh mục. Đạt 0 = chưa hoàn tất.',
                ),
              ] else ...[
                Text(renderOrigin.host),
                Text('HTTP $_health'),
                if (_health == 200) ...[
                  const SizedBox(height: 18),
                  _field(_email, 'Email'),
                  const SizedBox(height: 14),
                  _field(_password, 'Mật khẩu', secret: true),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed:
                        _email.text.trim().isEmpty || _password.text.isEmpty
                        ? null
                        : _submit,
                    child: const Text('Đăng nhập một lần'),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Sau khi bấm, ứng dụng tự kiểm tra phiên, đọc danh mục rồi xóa phiên.',
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
