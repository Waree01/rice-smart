// ============================================================
// image_compress.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: ย่อและบีบอัดรูปเป็น JPEG ก่อนอัปโหลดขึ้น Firebase Storage
//   compressBytes เป็นฟังก์ชันล้วน (ทดสอบได้ตรง ๆ) ส่วน compressForUpload อ่านไฟล์แล้วรันใน isolate ผ่าน compute
//   หมุนรูปตาม EXIF, ย่อให้ด้านยาวสุดไม่เกิน maxSide (ไม่ขยายรูปเล็ก) เพื่อให้ไฟล์ < 1MB ตามกฎ Storage
// ============================================================

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Decode [bytes], bake EXIF orientation, shrink so the longest side is at
/// most [maxSide] (never upscales) and re-encode as JPEG.
///
/// Throws [FormatException] when [bytes] is not a decodable image.
/// ฟังก์ชันล้วน: ใช้ใน test ได้โดยไม่ต้องพึ่ง compute
Uint8List compressBytes(
  Uint8List bytes, {
  int maxSide = 1024,
  int quality = 80,
}) {
  img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } catch (_) {
    // Truncated/garbage data can make a decoder throw instead of returning null.
    decoded = null;
  }
  if (decoded == null) {
    throw const FormatException('Unsupported or corrupt image');
  }
  var image = img.bakeOrientation(decoded);
  final longest = image.width > image.height ? image.width : image.height;
  if (longest > maxSide) {
    image = image.width >= image.height
        ? img.copyResize(image, width: maxSide)
        : img.copyResize(image, height: maxSide);
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: quality));
}

class _CompressArgs {
  const _CompressArgs(this.bytes, this.maxSide, this.quality);
  final Uint8List bytes;
  final int maxSide;
  final int quality;
}

Uint8List _compressEntry(_CompressArgs a) =>
    compressBytes(a.bytes, maxSide: a.maxSide, quality: a.quality);

/// Read the image at [path] and compress it off the UI thread.
/// อ่านไฟล์แล้วบีบอัดใน isolate เพื่อไม่ให้ UI กระตุก
Future<Uint8List> compressForUpload(
  String path, {
  int maxSide = 1024,
  int quality = 80,
}) async {
  final bytes = await File(path).readAsBytes();
  return compute(_compressEntry, _CompressArgs(bytes, maxSide, quality));
}
