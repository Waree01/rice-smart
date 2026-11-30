// ============================================================
// storage_image.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: วิดเจ็ตแสดงรูปจาก Firebase Storage ด้วย object path
//   หา download URL ผ่าน FutureProvider.family (แคชต่อ path ตลอดเซสชัน) แล้วแสดงด้วย CachedNetworkImage
//   ถ้า path เป็น null หรือโหลดไม่สำเร็จ จะแสดงไอคอนสำรองแทน
// ============================================================

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/image_store.dart';

/// Download URL per Storage object path (cached while a widget watches it).
final storageUrlProvider = FutureProvider.autoDispose.family<String, String>(
  (ref, path) => ref.watch(imageStoreProvider).downloadUrl(path),
);

/// Shows a Firebase Storage image; falls back to an icon when [path] is null
/// or the image cannot be resolved.
class StorageImage extends ConsumerWidget {
  const StorageImage({
    super.key,
    required this.path,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.version,
  });

  final String? path;
  final double? width;
  final double? height;
  final BoxFit fit;

  /// Last-modified time of the image. When set it is appended to the URL so an
  /// image overwritten at the same path is fetched again instead of cached.
  final DateTime? version;

  /// Shown when there is no path or loading fails. Defaults to an image icon.
  final Widget? placeholder;

  String _versioned(String url) {
    final v = version;
    if (v == null) return url;
    return '$url${url.contains('?') ? '&' : '?'}v=${v.millisecondsSinceEpoch}';
  }

  Widget _fallback() =>
      placeholder ??
      SizedBox(
        width: width,
        height: height,
        child: const Center(child: Icon(Icons.image_outlined)),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = path;
    if (p == null) return _fallback();
    return ref.watch(storageUrlProvider(p)).when(
          data: (url) => CachedNetworkImage(
            imageUrl: _versioned(url),
            width: width,
            height: height,
            fit: fit,
            placeholder: (_, __) => SizedBox(
              width: width,
              height: height,
              child: const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            errorWidget: (_, __, ___) => _fallback(),
          ),
          loading: () => SizedBox(
            width: width,
            height: height,
            child: const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
          error: (_, __) => _fallback(),
        );
  }
}
