import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../../../core/images/artwork_backdrop.dart';
import '../../../../core/theme/app_fonts.dart';
import '../../../../core/theme/shelf_colors.dart';

/// What goes on a quote card.
@immutable
class QuoteCardContent {
  const QuoteCardContent({
    required this.text,
    required this.seed,
    this.title,
    this.author,
    this.page,
    this.coverUrl = '',
  });

  final String text;

  /// Picks the fallback palette when there is no cover: the book id.
  final String seed;
  final String? title;

  /// The book's author — or, for a personal quote, the reader's chosen name.
  final String? author;
  final int? page;
  final String coverUrl;

  /// A quote of the reader's own: no book, no sleeve.
  bool get isPersonal => title == null;

  /// The name a personal card is signed with.
  String get authorOrDefault {
    final name = author?.trim() ?? '';
    return name.isEmpty ? 'Personal' : name;
  }
}

/// The two shapes a card comes in.
enum QuoteCardLayout {
  /// 1080×1920: the book's colours fill the frame and the quote sits in a
  /// frosted panel in the middle, clear of a story app's own furniture.
  story,

  /// 1080 wide and only as tall as the quote needs (at most 1920).
  card,
}

/// Draws a quote as one picture you can send.
///
/// ## Why it is drawn rather than screenshotted
///
/// A screenshot carries whatever the phone's text size, width and theme
/// happened to be, so the same quote shared twice could look different. This
/// card is laid out on a fixed 1080-pixel canvas from the quote, the cover and
/// the Shelf mark alone, and the sheet previews these exact pixels — so what
/// is seen is what is sent.
///
/// The look — a blurred, shaded cover as the field, heavy white type set from
/// a ladder of sizes, the book's sleeve and credit at the foot, and a frosted
/// panel for the story layout — follows the BitChord player's "Share lyrics"
/// card, rebuilt here from its published proportions.
class QuoteCardRenderer {
  QuoteCardRenderer._();

  static const double width = 1080;
  static const double maxHeight = 1920;

  /// Type sizes tried for the card, largest first. The last rung is a floor:
  /// under it the card grows rather than the type shrinking.
  static const List<double> cardLadder = [
    96,
    88,
    80,
    72,
    64,
    56,
    50,
    44,
    38,
    32,
  ];

  /// Smaller for the story: a quote in a frame, not a poster of it.
  static const List<double> storyLadder = [60, 56, 52, 48, 44, 40, 36, 32];

  // Card geometry.
  static const double _margin = 72;
  static const double _headerBaseline = 132;
  static const double _headerBottom = 170;
  static const double _gapAboveBody = 20;
  static const double _gapBelowBody = 56;
  static const double _footerPad = 96;
  static const double _thumbH = 180;
  static const double _thumbW = 120;
  static const double _personalFootH = 64;

  // Story geometry.
  static const double _panelW = 760;
  static const double _panelMaxH = 1280;
  static const double _panelPad = 52;
  static const double _panelRadius = 44;
  static const double _storyThumbH = 150;
  static const double _storyThumbW = 100;
  static const double _bandPad = 40;

  /// Tracking and line advance of the quote, as ratios of its size.
  static const double _tracking = -0.7 / 34;
  static const double _lead = 41 / 34;

  static const String _mark = 'Shelf';

  /// The largest size on [ladder] whose text, measured by [heightAt], fits in
  /// [room]; the last rung when none does.
  @visibleForTesting
  static double fittestSize(
    List<double> ladder,
    double Function(double size) heightAt,
    double room,
  ) {
    for (final size in ladder) {
      if (heightAt(size) <= room) return size;
    }
    return ladder.last;
  }

  /// Renders [content] in [layout]. [colors] supplies the artwork shade and
  /// the fallback palette.
  static Future<ui.Image> render(
    QuoteCardContent content, {
    required QuoteCardLayout layout,
    required bool showMark,
    required ShelfColors colors,
    List<Color>? mesh,
  }) async {
    // Awaited in turn: these can be SynchronousFutures (cached, or no
    // cover), which Future.wait does not combine correctly.
    final blur = mesh == null ? await ArtworkBlur.load(content.coverUrl) : null;
    final cover = await ArtworkBlur.loadCover(content.coverUrl, width: 300);
    try {
      return layout == QuoteCardLayout.card
          ? await _card(content, showMark, colors, blur, cover, mesh)
          : await _story(content, showMark, colors, blur, cover, mesh);
    } finally {
      cover?.dispose();
    }
  }

  static Future<ui.Image> _card(
    QuoteCardContent content,
    bool showMark,
    ShelfColors c,
    ui.Image? blur,
    ui.Image? cover,
    List<Color>? mesh,
  ) async {
    const contentW = width - _margin * 2;
    final personal = content.isPersonal;
    // A personal quote has no sleeve: its foot is the author's name alone.
    final footH = personal ? _personalFootH : _thumbH;
    final headTop = showMark ? _headerBottom + _gapAboveBody : _footerPad;
    final room = maxHeight - footH - _footerPad - _gapBelowBody - headTop;
    final size = fittestSize(
      cardLadder,
      (s) => _quote(content.text, s, contentW, c).height,
      room,
    );
    final quote = _quote(content.text, size, contentW, c);
    final height = (headTop + quote.height + _gapBelowBody + footH + _footerPad)
        .ceilToDouble();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    _backdrop(canvas, Size(width, height), c, blur, content, mesh);

    if (showMark) {
      final mark = _line(
        _mark,
        46,
        FontWeight.w700,
        c.onArtwork.withValues(alpha: 0.9),
        contentW,
        align: TextAlign.right,
      );
      canvas.drawParagraph(
        mark,
        Offset(_margin, _headerBaseline - mark.alphabeticBaseline),
      );
    }

    canvas.drawParagraph(quote, Offset(_margin, headTop));

    if (personal) {
      final name = _line(
        content.authorOrDefault,
        50,
        FontWeight.w700,
        c.onArtwork,
        contentW,
      );
      final y = height - _footerPad - footH;
      canvas.drawParagraph(name, Offset(_margin, y + footH - name.height));
      final picture = recorder.endRecording();
      final image = await picture.toImage(width.toInt(), height.toInt());
      picture.dispose();
      return image;
    }

    final thumbY = height - _footerPad - _thumbH;
    _thumb(
      canvas,
      Rect.fromLTWH(_margin, thumbY, _thumbW, _thumbH),
      cover,
      c,
      content.seed,
    );
    const textX = _margin + _thumbW + 34;
    const textW = width - _margin - textX;
    final title = _line(
      content.title ?? 'Personal',
      50,
      FontWeight.w700,
      c.onArtwork,
      textW,
    );
    final credit = _line(
      _credit(content),
      42,
      FontWeight.w400,
      c.onArtworkSecondary,
      textW,
    );
    canvas.drawParagraph(
      title,
      Offset(textX, thumbY + 84 - title.alphabeticBaseline),
    );
    canvas.drawParagraph(
      credit,
      Offset(textX, thumbY + 142 - credit.alphabeticBaseline),
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(width.toInt(), height.toInt());
    picture.dispose();
    return image;
  }

  static Future<ui.Image> _story(
    QuoteCardContent content,
    bool showMark,
    ShelfColors c,
    ui.Image? blur,
    ui.Image? cover,
    List<Color>? mesh,
  ) async {
    const left = (width - _panelW) / 2;
    const contentW = _panelW - _panelPad * 2;
    const lineH = 44.0;
    final personal = content.isPersonal;
    final bandH = personal
        ? _bandPad * 2 + lineH * (showMark ? 2 : 1)
        : _bandPad * 2 + _storyThumbH;
    final room = _panelMaxH - _panelPad * 2 - bandH;
    final size = fittestSize(
      storyLadder,
      (s) => _quote(content.text, s, contentW, c).height,
      room,
    );
    final quote = _quote(content.text, size, contentW, c);
    final panelH = _panelPad + quote.height + _panelPad + bandH;
    final top = (maxHeight - panelH) / 2;
    final panel = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, top, _panelW, panelH),
      const Radius.circular(_panelRadius),
    );

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    _backdrop(canvas, const Size(width, maxHeight), c, blur, content, mesh);

    // Frosted glass, faked: the field is already a blur, so a light veil and
    // a hairline rim read as the same material.
    canvas.drawRRect(panel, Paint()..color = c.artworkPanelShade);
    canvas.drawRRect(panel, Paint()..color = c.artworkPanel);
    final bandTop = panel.bottom - bandH;
    canvas
      ..save()
      ..clipRRect(panel)
      ..drawRect(
        Rect.fromLTRB(panel.left, bandTop, panel.right, panel.bottom),
        Paint()..color = c.onArtwork.withValues(alpha: 0.10),
      )
      ..restore();
    canvas.drawRRect(
      panel,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = c.artworkPanel,
    );

    const x = left + _panelPad;
    canvas.drawParagraph(quote, Offset(x, top + _panelPad));

    final thumbY = bandTop + _bandPad;
    if (!personal) {
      _thumb(
        canvas,
        Rect.fromLTWH(x, thumbY, _storyThumbW, _storyThumbH),
        cover,
        c,
        content.seed,
      );
    }
    final textX = personal ? x : x + _storyThumbW + 28;
    final textW = left + _panelW - _panelPad - textX;
    final lines = personal
        ? [
            _line(
              content.authorOrDefault,
              36,
              FontWeight.w700,
              c.onArtwork,
              textW,
            ),
            if (showMark)
              _line(_mark, 30, FontWeight.w700, c.onArtworkSecondary, textW),
          ]
        : [
            _line(
              content.title ?? 'Personal',
              36,
              FontWeight.w700,
              c.onArtwork,
              textW,
            ),
            _line(
              _credit(content),
              36,
              FontWeight.w400,
              c.onArtwork.withValues(alpha: 0.9),
              textW,
            ),
            if (showMark)
              _line(_mark, 30, FontWeight.w700, c.onArtworkSecondary, textW),
          ];
    final blockH = personal ? lineH * lines.length : _storyThumbH;
    var baseline = thumbY + (blockH - lineH * lines.length) / 2 + lineH - 10;
    for (final line in lines) {
      canvas.drawParagraph(
        line,
        Offset(textX, baseline - line.alphabeticBaseline),
      );
      baseline += lineH;
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(width.toInt(), maxHeight.toInt());
    picture.dispose();
    return image;
  }

  static String _credit(QuoteCardContent content) {
    final author = content.author ?? '';
    final page = content.page;
    return page == null ? author : '$author · p. $page';
  }

  /// The blurred cover cropped to fill [size], or the book's palette, under
  /// the artwork shade.
  static void _backdrop(
    Canvas canvas,
    Size size,
    ShelfColors c,
    ui.Image? blur,
    QuoteCardContent content,
    List<Color>? mesh,
  ) {
    final bounds = Offset.zero & size;
    canvas.drawRect(bounds, Paint()..color = c.artworkFallback);
    if (mesh != null) {
      _drawMesh(canvas, size, mesh);
    } else if (blur != null) {
      final scale = math.max(
        size.width / blur.width,
        size.height / blur.height,
      );
      final w = blur.width * scale;
      final h = blur.height * scale;
      canvas.drawImageRect(
        blur,
        Rect.fromLTWH(0, 0, blur.width.toDouble(), blur.height.toDouble()),
        Rect.fromLTWH((size.width - w) / 2, (size.height - h) / 2, w, h),
        Paint()..filterQuality = FilterQuality.medium,
      );
    } else {
      canvas.drawRect(
        bounds,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: c.coverColorsFor(content.seed),
          ).createShader(bounds),
      );
    }
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: c.artworkScrim,
          stops: ShelfColors.artworkScrimStops,
        ).createShader(bounds),
    );
  }

  /// Four soft colour blobs on a dark base of the first colour, blurred
  /// together — the BitChord player's mesh, at its proportions: anchors near
  /// the corners, a radius of 62% of the long side, 85% opacity at the centre
  /// fading along smootherstep, colours pushed into a mid lightness band.
  static void _drawMesh(Canvas canvas, Size size, List<Color> colors) {
    final bounds = Offset.zero & size;
    final slots = [for (final color in colors.take(4)) _tuned(color)];
    canvas.drawRect(bounds, Paint()..color = _dimmed(slots.first));
    canvas.saveLayer(
      bounds,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: size.width * 0.06,
          sigmaY: size.width * 0.06,
          tileMode: TileMode.clamp,
        ),
    );
    const anchors = [
      Offset(0.20, 0.25),
      Offset(0.80, 0.20),
      Offset(0.75, 0.80),
      Offset(0.25, 0.75),
    ];
    final radius = size.longestSide * 0.62;
    for (var i = 0; i < slots.length; i++) {
      final center = Offset(
        anchors[i].dx * size.width,
        anchors[i].dy * size.height,
      );
      const stops = 16;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              for (var k = 0; k <= stops; k++)
                slots[i].withValues(
                  alpha: 0.85 * (1 - _smootherStep(k / stops)),
                ),
            ],
            stops: [for (var k = 0; k <= stops; k++) k / stops],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }
    canvas.restore();
  }

  static double _smootherStep(double t) {
    final x = t.clamp(0.0, 1.0);
    return x * x * x * (x * (x * 6 - 15) + 10);
  }

  static Color _tuned(Color color) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withSaturation((hsl.saturation * 1.35).clamp(0.0, 1.0))
        .withLightness(hsl.lightness.clamp(0.28, 0.58))
        .toColor();
  }

  static Color _dimmed(Color color) =>
      HSLColor.fromColor(color).withLightness(0.12).toColor();

  static void _thumb(
    Canvas canvas,
    Rect rect,
    ui.Image? cover,
    ShelfColors c,
    String seed,
  ) {
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.width * 0.08),
    );
    canvas
      ..save()
      ..clipRRect(rrect);
    if (cover == null) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: c.coverColorsFor(seed),
          ).createShader(rect),
      );
      // A printed mark in place of the missing sleeve: the opening quote.
      final glyph = _line(
        '“',
        rect.width * 0.9,
        FontWeight.w700,
        c.onArtwork.withValues(alpha: 0.85),
        rect.width,
        align: TextAlign.center,
      );
      canvas.drawParagraph(
        glyph,
        Offset(rect.left, rect.center.dy - glyph.height * 0.35),
      );
    } else {
      // Crop the cover to the thumbnail's shape from its middle.
      final scale = math.max(
        rect.width / cover.width,
        rect.height / cover.height,
      );
      final srcW = rect.width / scale;
      final srcH = rect.height / scale;
      canvas.drawImageRect(
        cover,
        Rect.fromLTWH(
          (cover.width - srcW) / 2,
          (cover.height - srcH) / 2,
          srcW,
          srcH,
        ),
        rect,
        Paint()..filterQuality = FilterQuality.high,
      );
    }
    canvas.restore();
  }

  static ui.Paragraph _quote(
    String text,
    double size,
    double maxWidth,
    ShelfColors c,
  ) {
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              fontFamily: AppFonts.inter,
              fontSize: size,
              fontWeight: FontWeight.w700,
              height: _lead,
            ),
          )
          ..pushStyle(
            ui.TextStyle(
              color: c.onArtwork,
              letterSpacing: _tracking * size,
              fontFamily: AppFonts.inter,
              fontSize: size,
              fontWeight: FontWeight.w700,
              height: _lead,
            ),
          )
          ..addText(text.trim());
    return builder.build()..layout(ui.ParagraphConstraints(width: maxWidth));
  }

  static ui.Paragraph _line(
    String text,
    double size,
    FontWeight weight,
    Color color,
    double maxWidth, {
    TextAlign align = TextAlign.left,
  }) {
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              fontFamily: AppFonts.inter,
              fontSize: size,
              fontWeight: weight,
              maxLines: 1,
              ellipsis: '…',
              textAlign: align,
            ),
          )
          ..pushStyle(
            ui.TextStyle(
              color: color,
              fontFamily: AppFonts.inter,
              fontSize: size,
              fontWeight: weight,
            ),
          )
          ..addText(text);
    return builder.build()..layout(ui.ParagraphConstraints(width: maxWidth));
  }
}
