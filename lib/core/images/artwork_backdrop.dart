import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/shelf_colors.dart';
import 'disk_cached_image.dart';

/// A book's cover reduced to its own colours: a small copy, heavily blurred,
/// for type to stand on.
///
/// ## Why a baked blur and not `ImageFilter.blur`
///
/// A live blur is a full-screen render effect paid on every frame the
/// backdrop is visible, and on scroll. Here a [sourceWidth]-pixel copy of the
/// cover is decoded once, box-blurred once off the UI isolate, and cached by
/// URL; drawing it afterwards is one bilinear image sample stretched by the
/// GPU. Nothing re-blurs while the page moves.
///
/// The recipe — a 128 px source, three box passes at a radius of a twelfth of
/// its short side, under a black shade that deepens toward the foot — is the
/// one the BitChord music player uses behind its lyrics and on its share
/// cards, rebuilt here from those numbers.
class ArtworkBlur {
  ArtworkBlur._();

  /// Width the cover is decoded at. Detail finer than this cannot survive the
  /// blur, so a larger decode would only cost memory and time.
  static const int sourceWidth = 128;

  /// Box passes. Three box blurs approximate a Gaussian closely.
  static const int passes = 3;

  static const int _cacheSize = 32;
  static final LinkedHashMap<String, Future<ui.Image?>> _pending =
      LinkedHashMap();
  static final LinkedHashMap<String, ui.Image> _ready = LinkedHashMap();

  /// The blur for [coverUrl] if it has already been made, for a first frame
  /// that does not flash the fallback.
  static ui.Image? cached(String coverUrl) => _ready[coverUrl];

  /// The blurred cover at [coverUrl], or null when there is no cover or it
  /// could not be read (offline with nothing cached, a dead link).
  static Future<ui.Image?> load(String coverUrl) {
    if (coverUrl.isEmpty) return SynchronousFuture(null);
    final ready = _ready[coverUrl];
    if (ready != null) return SynchronousFuture(ready);
    final existing = _pending[coverUrl];
    if (existing != null) return existing;
    final future = _makeAndKeep(coverUrl);
    _pending[coverUrl] = future;
    return future;
  }

  static Future<ui.Image?> _makeAndKeep(String coverUrl) async {
    final image = await _make(coverUrl);
    _pending.remove(coverUrl)?.ignore();
    if (image != null) {
      _ready[coverUrl] = image;
      while (_ready.length > _cacheSize) {
        _ready.remove(_ready.keys.first);
      }
    }
    return image;
  }

  static Future<ui.Image?> _make(String coverUrl) async {
    try {
      final source = await _resolve(
        ResizeImage(DiskCachedImage(coverUrl), width: sourceWidth),
      );
      if (source == null) return null;
      final width = source.width;
      final height = source.height;
      final bytes = await source.toByteData(format: ui.ImageByteFormat.rawRgba);
      source.dispose();
      if (bytes == null || width < 2 || height < 2) return null;
      final blurred = await compute(
        _blurEntry,
        _BlurJob(bytes.buffer.asUint8List(), width, height),
      );
      return await _fromPixels(blurred, width, height);
    } catch (_) {
      // A cover that cannot be read is not an error the reader can act on;
      // the backdrop falls back to the book's palette.
      return null;
    }
  }

  /// The cover itself (not blurred) decoded [width] pixels wide, for a share
  /// card's thumbnail. Null when there is no readable cover.
  static Future<ui.Image?> loadCover(String coverUrl, {required int width}) {
    if (coverUrl.isEmpty) return SynchronousFuture(null);
    return _resolve(ResizeImage(DiskCachedImage(coverUrl), width: width));
  }

  static Future<ui.Image?> _resolve(ImageProvider provider) {
    final completer = Completer<ui.Image?>();
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        if (!completer.isCompleted) completer.complete(info.image.clone());
        info.dispose();
        stream.removeListener(listener);
      },
      onError: (_, _) {
        if (!completer.isCompleted) completer.complete(null);
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    return completer.future;
  }

  static Future<ui.Image> _fromPixels(Uint8List pixels, int width, int height) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      width,
      height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  /// Clears the cache. Tests only.
  @visibleForTesting
  static void resetForTesting() {
    _pending.clear();
    _ready.clear();
  }
}

class _BlurJob {
  const _BlurJob(this.pixels, this.width, this.height);
  final Uint8List pixels;
  final int width;
  final int height;
}

Uint8List _blurEntry(_BlurJob job) =>
    boxBlurRgba(job.pixels, job.width, job.height, passes: ArtworkBlur.passes);

/// [passes] rounds of a separable box blur over RGBA [pixels], edges clamped.
///
/// The radius is a twelfth of the short side (at least 2), so the softness is
/// the same fraction of the picture whatever size it was decoded at. Alpha is
/// forced opaque: a cover is a solid rectangle.
@visibleForTesting
Uint8List boxBlurRgba(
  Uint8List pixels,
  int width,
  int height, {
  int passes = ArtworkBlur.passes,
}) {
  final source = Uint8List.fromList(pixels);
  final target = Uint8List(pixels.length);
  final radius = math.max(2, math.min(width, height) ~/ 12);
  for (var pass = 0; pass < passes; pass++) {
    _boxPass(source, target, width, height, radius, horizontal: true);
    _boxPass(target, source, width, height, radius, horizontal: false);
  }
  for (var i = 3; i < source.length; i += 4) {
    source[i] = 255;
  }
  return source;
}

void _boxPass(
  Uint8List source,
  Uint8List target,
  int width,
  int height,
  int radius, {
  required bool horizontal,
}) {
  final major = horizontal ? width : height;
  final minor = horizontal ? height : width;
  final window = radius * 2 + 1;
  final last = major - 1;
  for (var fixed = 0; fixed < minor; fixed++) {
    int at(int i) {
      final clamped = i < 0 ? 0 : (i > last ? last : i);
      return (horizontal ? fixed * width + clamped : clamped * width + fixed) *
          4;
    }

    var r = 0, g = 0, b = 0;
    for (var i = -radius; i <= radius; i++) {
      final p = at(i);
      r += source[p];
      g += source[p + 1];
      b += source[p + 2];
    }
    for (var i = 0; i < major; i++) {
      final out = at(i);
      target[out] = r ~/ window;
      target[out + 1] = g ~/ window;
      target[out + 2] = b ~/ window;
      target[out + 3] = 255;
      final add = at(i + radius + 1);
      final drop = at(i - radius);
      r += source[add] - source[drop];
      g += source[add + 1] - source[drop + 1];
      b += source[add + 2] - source[drop + 2];
    }
  }
}

/// A surface painted with a book's blurred cover, shaded so white type reads
/// on it, with [child] on top.
///
/// Until the blur is ready, or when the book has no readable cover, the
/// book's own deterministic palette (the one its fallback cover uses) is
/// shown, so a backdrop is never a flat grey slab.
class ArtworkBackdrop extends StatefulWidget {
  const ArtworkBackdrop({
    super.key,
    required this.coverUrl,
    required this.seed,
    this.borderRadius = 0,
    this.child,
  });

  final String coverUrl;

  /// Picks the fallback palette — the book id, so it matches the book's
  /// fallback cover.
  final String seed;
  final double borderRadius;
  final Widget? child;

  @override
  State<ArtworkBackdrop> createState() => _ArtworkBackdropState();
}

class _ArtworkBackdropState extends State<ArtworkBackdrop> {
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    _request();
  }

  @override
  void didUpdateWidget(covariant ArtworkBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coverUrl != widget.coverUrl) _request();
  }

  void _request() {
    final url = widget.coverUrl;
    _image = ArtworkBlur.cached(url);
    if (_image != null || url.isEmpty) return;
    unawaited(
      ArtworkBlur.load(url).then((image) {
        if (!mounted || widget.coverUrl != url) return;
        setState(() => _image = image);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final palette = c.coverColorsFor(widget.seed);
    final image = _image;
    Widget content = Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: palette,
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: AnimatedOpacity(
            opacity: image == null ? 0 : 1,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOut,
            child: image == null
                ? const SizedBox.shrink()
                : RawImage(
                    image: image,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                  ),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: c.artworkScrim,
                stops: ShelfColors.artworkScrimStops,
              ),
            ),
          ),
        ),
        ?widget.child,
      ],
    );
    if (widget.borderRadius > 0) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        child: content,
      );
    }
    return content;
  }
}
