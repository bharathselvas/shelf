import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/core/images/artwork_backdrop.dart';
import 'package:shelf/domain/services/reading_heatmap.dart';

void main() {
  group('GitHub-style heat levels', () {
    test('no reading is level 0, any reading at least 1', () {
      expect(relativeHeatLevel(0, 60), 0);
      expect(relativeHeatLevel(1, 60), 1);
    });

    test('levels spread across the reader\'s own range', () {
      expect(relativeHeatLevel(15, 60), 1);
      expect(relativeHeatLevel(30, 60), 2);
      expect(relativeHeatLevel(45, 60), 3);
      expect(relativeHeatLevel(60, 60), 4);
      expect(relativeHeatLevel(200, 60), 4, reason: 'capped at the top');
    });

    test('one marathon day does not wash the rest out', () {
      final days = [...List.filled(40, 30), 600];
      expect(heatScaleMax(days), 30);
      expect(relativeHeatLevel(30, heatScaleMax(days)), 4);
    });

    test('no reading at all has no scale', () {
      expect(heatScaleMax(const [0, 0]), 0);
    });

    test('years start at the first year with reading', () {
      expect(heatmapYears(const [], 2026), [2026]);
      expect(heatmapYears(const ['2024-05-01', '2026-01-02'], 2026), [
        2026,
        2025,
        2024,
      ]);
    });
  });

  group('artwork blur', () {
    test('keeps size, is opaque and smooths a hard edge', () {
      const w = 24, h = 24;
      final pixels = Uint8List(w * h * 4);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final i = (y * w + x) * 4;
          final v = x < w ~/ 2 ? 0 : 255;
          pixels[i] = v;
          pixels[i + 1] = v;
          pixels[i + 2] = v;
          pixels[i + 3] = 128;
        }
      }
      final out = boxBlurRgba(pixels, w, h);
      expect(out.length, pixels.length);
      expect(out[3], 255);
      // Either side of the edge is no longer pure black / white.
      final left = out[(12 * w + 11) * 4];
      final right = out[(12 * w + 12) * 4];
      expect(left, greaterThan(0));
      expect(right, lessThan(255));
      expect(right, greaterThanOrEqualTo(left));
    });
  });
}
