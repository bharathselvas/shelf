import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// The reader's profile photo, kept on this device.
///
/// A picked image is cropped to a centred square, scaled to [size] pixels and
/// saved as `<app documents>/avatar/avatar-<millis>.png`. Its `file:` URI is
/// what the profile stores, in the existing avatar column — so no schema
/// change, and `ShelfState` only accepts URIs of exactly that shape.
///
/// The original photo is never kept or uploaded anywhere.
class AvatarStore {
  AvatarStore._();

  /// Side of the saved square. Larger than any avatar is ever drawn at 3×.
  static const int size = 512;

  /// Overridable for tests.
  @visibleForTesting
  static Future<Directory> Function() directory = _defaultDirectory;

  static Future<Directory> _defaultDirectory() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/avatar');
    await dir.create(recursive: true);
    return dir;
  }

  /// Opens the system photo picker. Returns the saved photo's URI, or null
  /// when the reader backed out. Throws when the picked file is not an image
  /// that can be decoded.
  static Future<String?> pick() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    final file = result?.files.singleOrNull;
    if (file == null) return null;
    final bytes = file.bytes ?? await File(file.path!).readAsBytes();
    return save(bytes);
  }

  /// Crops [encoded] to a square, scales it and writes it. Returns its URI.
  static Future<String> save(Uint8List encoded) async {
    final codec = await ui.instantiateImageCodec(encoded);
    final frame = await codec.getNextFrame();
    final source = frame.image;
    final side = source.width < source.height ? source.width : source.height;
    final crop = ui.Rect.fromLTWH(
      (source.width - side) / 2,
      (source.height - side) / 2,
      side.toDouble(),
      side.toDouble(),
    );
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImageRect(
      source,
      crop,
      ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.high,
    );
    final picture = recorder.endRecording();
    final square = await picture.toImage(size, size);
    final png = await square.toByteData(format: ui.ImageByteFormat.png);
    source.dispose();
    square.dispose();
    picture.dispose();
    codec.dispose();
    if (png == null) throw StateError('The photo could not be encoded.');
    final dir = await directory();
    final out = File(
      '${dir.path}/avatar-${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await out.writeAsBytes(png.buffer.asUint8List(), flush: true);
    return out.uri.toString();
  }

  /// Deletes every saved photo except the one at [keepUri] (all of them when
  /// it is null or not a local photo). Called once the profile has settled,
  /// so a photo picked and then abandoned does not linger.
  static Future<void> prune({String? keepUri}) async {
    try {
      final dir = await directory();
      final keep = keepUri == null || !keepUri.startsWith('file:')
          ? null
          : Uri.parse(keepUri).toFilePath();
      await for (final entity in dir.list()) {
        if (entity is File && entity.path != keep) await entity.delete();
      }
    } catch (_) {
      // Housekeeping only: a leftover file costs a few kilobytes, nothing more.
    }
  }
}
