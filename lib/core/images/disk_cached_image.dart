import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// A network image that is kept on disk once it has been fetched.
///
/// `NetworkImage` only caches in memory, so every cold start re-downloaded
/// every cover and, offline, a library full of real covers turned into
/// placeholders. This provider reads `<app cache>/covers/<hash>` first and only
/// goes to the network when that file is missing. The operating system may
/// clear the cache directory under storage pressure; that only costs a
/// re-download, never reader data.
///
/// Only absolute `http`/`https` URLs are fetched, matching what `ShelfState`
/// accepts for covers and avatars.
@immutable
class DiskCachedImage extends ImageProvider<DiskCachedImage> {
  const DiskCachedImage(this.url, {this.timeout = const Duration(seconds: 20)});

  final String url;
  final Duration timeout;

  /// Overridable for tests. Returns null when no cache directory is available
  /// (for example in a widget test without the path_provider plugin), in which
  /// case images still load from the network, just without a disk copy.
  @visibleForTesting
  static Future<Directory?> Function() cacheDirectory = _defaultCacheDirectory;

  /// Overridable for tests.
  @visibleForTesting
  static http.Client Function() clientFactory = http.Client.new;

  static Future<Directory?>? _directory;

  static Future<Directory?> _defaultCacheDirectory() async {
    try {
      final base = await getApplicationCacheDirectory();
      final dir = Directory('${base.path}/covers');
      await dir.create(recursive: true);
      return dir;
    } catch (_) {
      // No platform cache directory (tests, unsupported platform). Caching is
      // an optimisation; the image still loads from the network.
      return null;
    }
  }

  /// Resets the memoised cache directory. Tests only.
  @visibleForTesting
  static void resetForTesting() => _directory = null;

  /// The file name for [url]: a stable 64-bit FNV-1a hash in hex. Stable across
  /// runs (unlike `String.hashCode`), so the same URL always finds its file.
  @visibleForTesting
  static String fileNameFor(String url) {
    var hash = 0xcbf29ce484222325;
    const prime = 0x100000001b3;
    for (final unit in url.codeUnits) {
      hash ^= unit;
      hash = (hash * prime) & 0xFFFFFFFFFFFFFFFF;
    }
    return '${hash.toUnsigned(64).toRadixString(16).padLeft(16, '0')}.img';
  }

  @override
  Future<DiskCachedImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<DiskCachedImage>(this);

  @override
  ImageStreamCompleter loadImage(
    DiskCachedImage key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _load(key, decode),
      scale: 1,
      debugLabel: url,
      informationCollector: () => [
        DiagnosticsProperty<ImageProvider>('Image provider', this),
      ],
    );
  }

  Future<ui.Codec> _load(
    DiskCachedImage key,
    ImageDecoderCallback decode,
  ) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !uri.isAbsolute ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw ArgumentError.value(url, 'url', 'not an http(s) image URL');
    }

    final dir = await (_directory ??= cacheDirectory());
    final file = dir == null ? null : File('${dir.path}/${fileNameFor(url)}');

    if (file != null) {
      try {
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          if (bytes.isNotEmpty) {
            try {
              return await decode(
                await ui.ImmutableBuffer.fromUint8List(bytes),
              );
            } catch (_) {
              // A corrupt or truncated file: drop it and fetch a fresh copy.
              await _deleteQuietly(file);
            }
          }
        }
      } on FileSystemException {
        // Unreadable cache entry: fall through to the network.
      }
    }

    final client = clientFactory();
    final Uint8List bytes;
    try {
      final response = await client.get(uri).timeout(timeout);
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        throw NetworkImageLoadException(
          statusCode: response.statusCode,
          uri: uri,
        );
      }
      bytes = response.bodyBytes;
    } finally {
      client.close();
    }

    // Decode before persisting, so a response that is not an image (a captive
    // portal page, say) is never written to the cache.
    final codec = await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
    if (file != null) unawaited(_writeAtomically(file, bytes));
    return codec;
  }

  static Future<void> _writeAtomically(File file, Uint8List bytes) async {
    final temp = File('${file.path}.part');
    try {
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(file.path);
    } catch (_) {
      await _deleteQuietly(temp);
    }
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Best effort: a stale cache file is harmless.
    }
  }

  @override
  bool operator ==(Object other) =>
      other is DiskCachedImage && other.url == url;

  @override
  int get hashCode => url.hashCode;

  @override
  String toString() => '${objectRuntimeType(this, 'DiskCachedImage')}("$url")';
}
