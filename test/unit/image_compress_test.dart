import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:rice_smart/core/utils/image_compress.dart';

Uint8List _png(int w, int h) =>
    Uint8List.fromList(img.encodePng(img.Image(width: w, height: h)));

void main() {
  test('shrinks a 3000x2000 image to <= 1024 wide and emits JPEG', () {
    final out = compressBytes(_png(3000, 2000));
    expect(out[0], 0xFF);
    expect(out[1], 0xD8);
    final decoded = img.decodeJpg(out)!;
    expect(decoded.width, 1024);
    expect(decoded.height, lessThanOrEqualTo(1024));
  });

  test('shrinks a portrait image by its height', () {
    final decoded = img.decodeJpg(compressBytes(_png(1000, 3000)))!;
    expect(decoded.height, 1024);
    expect(decoded.width, lessThan(1024));
  });

  test('never upscales a small image', () {
    final decoded = img.decodeJpg(compressBytes(_png(200, 100)))!;
    expect(decoded.width, 200);
    expect(decoded.height, 100);
  });

  test('throws FormatException for non-image bytes', () {
    expect(
      () => compressBytes(Uint8List.fromList([1, 2, 3])),
      throwsFormatException,
    );
  });

  test('compressForUpload reads a file and compresses it', () async {
    final dir = await Directory.systemTemp.createTemp('compress_test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/a.png')..writeAsBytesSync(_png(2048, 512));
    final out = await compressForUpload(file.path);
    expect(img.decodeJpg(out)!.width, 1024);
  });
}
