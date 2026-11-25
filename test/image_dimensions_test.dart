import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:ecospot/services/image_service.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Uint8List> samplePng(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF388E3C),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    image.dispose();
    picture.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final size in [(1800, 900), (900, 1800), (64, 32)]) {
    test(
      'reads encoded dimensions ${size.$1}x${size.$2} before compression',
      () async {
        final bytes = await samplePng(size.$1, size.$2);
        expect(await ImageService.dimensions(bytes), size);
      },
    );
  }
}
