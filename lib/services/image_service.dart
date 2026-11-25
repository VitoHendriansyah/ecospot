import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

import '../models/report_submission.dart';

enum PhotoSource { camera, gallery }

class ImageFailure implements Exception {
  const ImageFailure(this.message);
  final String message;
}

class ImageService {
  ImageService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();
  final ImagePicker _picker;

  Future<List<ReportPhoto>> pick(PhotoSource source, int remaining) async {
    if (remaining < 1) return const [];
    try {
      final List<XFile> files;
      if (source == PhotoSource.gallery && remaining > 1) {
        files = await _picker.pickMultiImage(limit: remaining);
      } else {
        final file = await _picker.pickImage(
          source: source == PhotoSource.camera
              ? ImageSource.camera
              : ImageSource.gallery,
        );
        files = file == null ? [] : [file];
      }
      final result = <ReportPhoto>[];
      for (final file in files.take(remaining)) {
        result.add(
          ReportPhoto(
            id: newReportId(),
            bytes: await compress(await file.readAsBytes()),
          ),
        );
      }
      return result;
    } on ImageFailure {
      rethrow;
    } catch (_) {
      throw const ImageFailure(
        'Foto belum dapat dibuka. Periksa izin kamera atau foto di pengaturan aplikasi, lalu coba lagi.',
      );
    }
  }

  static (int, int) targetSize(int width, int height) {
    final scale = math.min(1.0, 1280 / math.max(width, height));
    return (
      math.max(1, (width * scale).floor()),
      math.max(1, (height * scale).floor()),
    );
  }

  static Future<(int, int)> dimensions(Uint8List bytes) async {
    // ImageDescriptor.width/height for encoded images throw on Flutter web.
    if (kIsWeb) {
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        final frame = await codec.getNextFrame();
        try {
          return (frame.image.width, frame.image.height);
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        return (descriptor.width, descriptor.height);
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  }

  Future<Uint8List> compress(Uint8List bytes) async {
    try {
      var result = bytes;
      // Recheck output because EXIF orientation and native codecs can round sizes.
      for (var attempt = 0; attempt < 3; attempt++) {
        final (width, height) = await dimensions(result);
        final (targetWidth, targetHeight) = targetSize(width, height);
        result = await FlutterImageCompress.compressWithList(
          result,
          minWidth: targetWidth,
          minHeight: targetHeight,
          quality: 80,
          format: CompressFormat.jpeg,
          autoCorrectionAngle: true,
          keepExif: false,
        );
        final (actualWidth, actualHeight) = await dimensions(result);
        if (actualWidth <= 1280 && actualHeight <= 1280 && result.isNotEmpty) {
          return result;
        }
      }
      throw const ImageFailure(
        'Ukuran foto belum sesuai. Coba pilih foto lain.',
      );
    } on ImageFailure {
      rethrow;
    } catch (_) {
      throw const ImageFailure(
        'Foto tidak dapat diproses. Coba gunakan foto lain.',
      );
    }
  }
}
