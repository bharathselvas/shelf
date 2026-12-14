import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shelf/core/images/disk_cached_image.dart';

// A valid 1×1 transparent PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

Future<void> _resolve(ImageProvider provider) {
  final done = Completer<void>();
  final stream = provider.resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (_, _) {
      stream.removeListener(listener);
      done.complete();
    },
    onError: (error, _) {
      stream.removeListener(listener);
      done.completeError(error);
    },
  );
  stream.addListener(listener);
  return done.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  var requests = 0;
  late http.Response Function() respond;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('shelf_covers_');
    requests = 0;
    respond = () => http.Response.bytes(_png, 200);
    DiskCachedImage.resetForTesting();
    DiskCachedImage.cacheDirectory = () async => dir;
    DiskCachedImage.clientFactory = () => MockClient((_) async {
      requests++;
      return respond();
    });
    PaintingBinding.instance.imageCache.clear();
  });

  tearDown(() async {
    PaintingBinding.instance.imageCache.clear();
    await dir.delete(recursive: true);
  });

  const url = 'https://books.example/cover.png';

  test('fetches once, then serves the cover from disk offline', () async {
    await _resolve(const DiskCachedImage(url));
    expect(requests, 1);
    // The write is fire-and-forget; give it a moment to land.
    final file = File('${dir.path}/${DiskCachedImage.fileNameFor(url)}');
    for (var i = 0; i < 50 && !file.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(file.existsSync(), isTrue);

    // A cold start: memory cache gone, network gone.
    PaintingBinding.instance.imageCache.clear();
    respond = () => throw const SocketException('offline');
    await _resolve(const DiskCachedImage(url));
    expect(requests, 1, reason: 'the second load must not touch the network');
  });

  test('never caches a response that is not an image', () async {
    respond = () => http.Response('<html>captive portal</html>', 200);
    await expectLater(_resolve(const DiskCachedImage(url)), throwsA(anything));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(
      File('${dir.path}/${DiskCachedImage.fileNameFor(url)}').existsSync(),
      isFalse,
    );
  });

  test('a failed HTTP status is an error, not a blank cover', () async {
    respond = () => http.Response('', 404);
    await expectLater(
      _resolve(const DiskCachedImage(url)),
      throwsA(isA<NetworkImageLoadException>()),
    );
  });

  test('refuses anything but an http(s) URL', () async {
    await expectLater(
      _resolve(const DiskCachedImage('file:///etc/passwd')),
      throwsA(isA<ArgumentError>()),
    );
    expect(requests, 0);
  });

  test('file names are stable and distinct', () {
    expect(DiskCachedImage.fileNameFor(url), DiskCachedImage.fileNameFor(url));
    expect(
      DiskCachedImage.fileNameFor(url),
      isNot(DiskCachedImage.fileNameFor('$url?v=2')),
    );
  });
}
