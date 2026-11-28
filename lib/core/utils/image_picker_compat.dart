import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';

/// true เมื่อรันบนเดสก์ท็อป (macOS/Windows/Linux) ซึ่ง image_picker
/// ไม่รองรับการถ่ายจากกล้อง และใช้ไฟล์เลือกจากระบบแทนคลังภาพ
bool get isDesktopPlatform =>
    !kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux);

/// เลือกรูปด้วย image_picker แบบข้ามแพลตฟอร์ม
///
/// บนเดสก์ท็อป [ImageSource.camera] ใช้ไม่ได้ (plugin จะ throw)
/// จึงเปลี่ยนเป็นเปิดหน้าต่างเลือกไฟล์ (gallery) แทน เพื่อให้เดโมบน Mac ได้
Future<XFile?> pickImageCompat({
  required ImageSource source,
  double? maxWidth,
  double? maxHeight,
  int? imageQuality,
}) {
  final effectiveSource = isDesktopPlatform ? ImageSource.gallery : source;
  return ImagePicker().pickImage(
    source: effectiveSource,
    maxWidth: maxWidth,
    maxHeight: maxHeight,
    imageQuality: imageQuality,
  );
}
