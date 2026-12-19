import 'package:flutter/material.dart';
import '../models/demo_complaint.dart';

class ComplaintPhotoView extends StatelessWidget {
  const ComplaintPhotoView({
    super.key,
    required this.photo,
    this.onRemove,
    this.index = 0,
    this.enabled = true,
  });
  final ComplaintPhoto photo;
  final VoidCallback? onRemove;
  final int index;
  final bool enabled;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 150,
    child: Column(
      children: [
        InkWell(
          key: ValueKey('view_complaint_photo_$index'),
          onTap: !enabled
              ? null
              : () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      appBar: AppBar(
                        title: const Text('Ảnh minh chứng · Demo'),
                      ),
                      body: SafeArea(
                        child: Center(
                          child: InteractiveViewer(
                            child: Image.memory(
                              photo.bytes,
                              cacheWidth: 1024,
                              errorBuilder: (_, error, stack) =>
                                  const Text('Không hiển thị được ảnh.'),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
          child: Image.memory(
            photo.bytes,
            height: 110,
            width: 150,
            cacheWidth: 320,
            fit: BoxFit.cover,
            errorBuilder: (_, error, stack) => const SizedBox(
              height: 110,
              child: Center(child: Text('Ảnh không khả dụng')),
            ),
          ),
        ),
        Text('Ảnh ${index + 1} · ${photo.format}'),
        if (onRemove != null)
          TextButton(
            key: ValueKey('remove_complaint_photo_$index'),
            onPressed: onRemove,
            child: const Text('Bỏ ảnh'),
          ),
      ],
    ),
  );
}
