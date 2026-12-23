import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:impetus/features/training/screens/training_page.dart';

void main() {
  group('convertPlanesToNv21', () {
    test('converte piani contigui YUV420 in buffer NV21 Y + VU interleaved', () {
      final yBytes = Uint8List.fromList([10, 20, 30, 40]);
      final uBytes = Uint8List.fromList([111]);
      final vBytes = Uint8List.fromList([222]);

      final nv21 = convertPlanesToNv21(
        width: 2,
        height: 2,
        yBytes: yBytes,
        yRowStride: 2,
        yPixelStride: 1,
        uBytes: uBytes,
        uRowStride: 1,
        uPixelStride: 1,
        vBytes: vBytes,
        vRowStride: 1,
        vPixelStride: 1,
      );

      expect(nv21, Uint8List.fromList([10, 20, 30, 40, 222, 111]));
    });

    test('gestisce padding rowStride e pixelStride Android senza disallineare UV',
        () {
      final yBytes = Uint8List.fromList([
        1, 2, 3, 4, 99, 99,
        5, 6, 7, 8, 99, 99,
      ]);
      final uBytes = Uint8List.fromList([50, 0, 51, 0]);
      final vBytes = Uint8List.fromList([200, 0, 201, 0]);

      final nv21 = convertPlanesToNv21(
        width: 4,
        height: 2,
        yBytes: yBytes,
        yRowStride: 6,
        yPixelStride: 1,
        uBytes: uBytes,
        uRowStride: 4,
        uPixelStride: 2,
        vBytes: vBytes,
        vRowStride: 4,
        vPixelStride: 2,
      );

      expect(
        nv21,
        Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8, 200, 50, 201, 51]),
      );
    });
  });
}
