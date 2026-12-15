import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/auth/auth_session.dart';
import '../../core/theme/app_theme.dart';
import '../calendar/calendar_legacy_cover_frame.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_system_bars.dart';
import 'clip_edit_project.dart';
import 'clip_edit_style.dart';
import 'video_strip_stills.dart';

/// Reads one upright still of [video] at [frameTimeMs], scaled to fill
/// [width] x [height]; null when it cannot.
typedef ClipCropFrameSource = Future<Uint8List?> Function(
    File video, int frameTimeMs, int width, int height);

/// What the crop screen opens with.
@immutable
class ClipCropRequest {
  const ClipCropRequest({
    required this.videoFile,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.frameSeconds,
    this.initialCrop,
    this.title,
    this.frameSource,
    this.ownerSession,
  });

  final File videoFile;

  /// Upright size of the piece's source.
  final int sourceWidth;
  final int sourceHeight;

  /// Source time of the still to show.
  final double frameSeconds;

  /// The piece's current crop; null when it has none yet.
  final ClipEditCrop? initialCrop;

  /// Shown at the top, e.g. "ครอบตัด · คลิป 2"; null shows "ครอบตัด".
  final String? title;

  /// Null reads the still with FFmpeg.
  final ClipCropFrameSource? frameSource;

  /// The account that opened the screen; null captures the current one. When
  /// it stops being current the screen closes without a crop.
  final AuthSessionBinding? ownerSession;
}

/// Pushes [ClipCropScreen] as a full-screen route. Returns the chosen crop
/// (a full-frame crop with [ClipCropRatio.original] for "ต้นฉบับ"), or null
/// when closed without saving.
Future<ClipEditCrop?> showClipCropScreen(
  BuildContext context,
  ClipCropRequest request,
) =>
    Navigator.of(context).push<ClipEditCrop>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ClipCropScreen(request: request),
      ),
    );

/// Longest side of the still read for the stage.
const _stillLongSide = 720;

/// How close to 9:16 a source may be and still open on "ต้นฉบับ".
const _nineBySixteenSlack = 0.02;

/// The smallest box, as a part of the largest box of the same shape.
const _minimumBoxShare = 0.2;

/// Touch radius around a corner that resizes instead of moving.
const _cornerTouch = 28.0;
const _cornerLength = 18.0;
const _cornerThickness = 4.0;
const _boxBorder = 2.0;

/// The ratios in chip order.
const _ratios = [
  ClipCropRatio.portrait9x16,
  ClipCropRatio.portrait4x5,
  ClipCropRatio.square,
  ClipCropRatio.original,
];

enum _Corner { topLeft, topRight, bottomLeft, bottomRight }

/// Lets the seller choose which part of one piece's frame to keep.
class ClipCropScreen extends StatefulWidget {
  const ClipCropScreen({super.key, required this.request});

  final ClipCropRequest request;

  @override
  State<ClipCropScreen> createState() => _ClipCropScreenState();
}

class _ClipCropScreenState extends State<ClipCropScreen> {
  late final AuthSessionBinding _owner;
  late final double _sourceW;
  late final double _sourceH;
  late ClipCropRatio _ratio;

  /// The box in source pixels.
  late Rect _box;

  Uint8List? _still;
  bool _closed = false;
  bool _disposed = false;

  // Drag state; the stage scale is source pixels per display pixel.
  Rect? _dragOrigin;
  Offset? _dragStart;
  _Corner? _dragCorner;
  bool _dragMoves = false;
  double _displayScale = 1;
  Offset _frameOffset = Offset.zero;

  @override
  void initState() {
    super.initState();
    final request = widget.request;
    final valid = request.sourceWidth > 0 && request.sourceHeight > 0;
    _sourceW = valid ? request.sourceWidth.toDouble() : 1080;
    _sourceH = valid ? request.sourceHeight.toDouble() : 1920;
    _owner = request.ownerSession ??
        PostDeeAuthSessionStore.instance.captureSession();
    PostDeeAuthSessionStore.instance.addListener(_sessionChanged);
    _startFrom(request.initialCrop);
    if (_owner.isCurrent) {
      unawaited(_loadStill());
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _close(null));
    }
  }

  @override
  void dispose() {
    _disposed = true;
    PostDeeAuthSessionStore.instance.removeListener(_sessionChanged);
    super.dispose();
  }

  void _sessionChanged() {
    if (_disposed || _owner.isCurrent) return;
    _close(null);
  }

  void _close(ClipEditCrop? result) {
    if (_disposed || _closed || !mounted) return;
    _closed = true;
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    if (route == null || route.isCurrent) {
      navigator.pop(result);
    } else {
      // Something sits above the screen; take it out from underneath.
      navigator.removeRoute(route);
    }
  }

  // ---- Geometry, in source pixels -----------------------------------------

  Rect get _frame => Rect.fromLTWH(0, 0, _sourceW, _sourceH);

  /// Width over height of [ratio]'s output picture.
  double _aspect(ClipCropRatio ratio) => ratio == ClipCropRatio.original
      ? _sourceW / _sourceH
      : ratio.width / ratio.height;

  /// The largest box of [ratio] that fits the frame.
  Size _largest(ClipCropRatio ratio) {
    final aspect = _aspect(ratio);
    return _sourceW / _sourceH > aspect
        ? Size(_sourceH * aspect, _sourceH)
        : Size(_sourceW, _sourceW / aspect);
  }

  /// A box of [size] centred on [center], kept inside the frame.
  Rect _placed(Size size, Offset center) {
    final width = math.min(size.width, _sourceW);
    final height = math.min(size.height, _sourceH);
    final left = (center.dx - width / 2).clamp(0.0, _sourceW - width);
    final top = (center.dy - height / 2).clamp(0.0, _sourceH - height);
    return Rect.fromLTWH(left, top, width, height);
  }

  void _startFrom(ClipEditCrop? initial) {
    if (initial != null && initial.isValid) {
      final rect = Rect.fromLTWH(
          initial.left * _sourceW,
          initial.top * _sourceH,
          initial.width * _sourceW,
          initial.height * _sourceH);
      final ratio = initial.ratio ??
          (initial.isFull ? ClipCropRatio.original : _closestPreset(rect));
      _ratio = ratio;
      if (ratio == ClipCropRatio.original) {
        _box = _frame;
      } else if (initial.ratio == null) {
        // A free crop becomes the largest box of the nearest shape inside it.
        final aspect = _aspect(ratio);
        final size = rect.width / rect.height > aspect
            ? Size(rect.height * aspect, rect.height)
            : Size(rect.width, rect.width / aspect);
        _box = _placed(_atLeastMinimum(size, ratio), rect.center);
      } else {
        _box = _placed(rect.size, rect.center);
      }
      return;
    }
    final nineBySixteen = 9 / 16;
    if (((_sourceW / _sourceH) / nineBySixteen - 1).abs() <=
        _nineBySixteenSlack) {
      _ratio = ClipCropRatio.original;
      _box = _frame;
    } else {
      _ratio = ClipCropRatio.portrait9x16;
      _box = _placed(_largest(_ratio), _frame.center);
    }
  }

  ClipCropRatio _closestPreset(Rect rect) {
    final aspect = rect.width / rect.height;
    var best = ClipCropRatio.portrait9x16;
    var bestDistance = double.infinity;
    for (final ratio in _ratios) {
      if (ratio == ClipCropRatio.original) continue;
      final distance = (math.log(aspect) - math.log(_aspect(ratio))).abs();
      if (distance < bestDistance) {
        best = ratio;
        bestDistance = distance;
      }
    }
    return best;
  }

  Size _atLeastMinimum(Size size, ClipCropRatio ratio) {
    final minimumWidth = _largest(ratio).width * _minimumBoxShare;
    if (size.width >= minimumWidth) return size;
    return Size(minimumWidth, minimumWidth / _aspect(ratio));
  }

  void _selectRatio(ClipCropRatio ratio) {
    if (ratio == _ratio) return;
    setState(() {
      _ratio = ratio;
      _box = ratio == ClipCropRatio.original
          ? _frame
          : _placed(_largest(ratio), _box.center);
    });
  }

  ClipEditCrop get _result {
    if (_ratio == ClipCropRatio.original) {
      return const ClipEditCrop(
          left: 0, top: 0, width: 1, height: 1, ratio: ClipCropRatio.original);
    }
    final left = (_box.left / _sourceW).clamp(0.0, 1.0);
    final top = (_box.top / _sourceH).clamp(0.0, 1.0);
    return ClipEditCrop(
      left: left,
      top: top,
      width: (_box.width / _sourceW).clamp(0.0, 1.0 - left),
      height: (_box.height / _sourceH).clamp(0.0, 1.0 - top),
      ratio: _ratio,
    );
  }

  void _done() {
    if (!_owner.isCurrent) {
      _close(null);
      return;
    }
    _close(_result);
  }

  // ---- Still ----------------------------------------------------------------

  Future<void> _loadStill() async {
    final scale = math.min(1.0, _stillLongSide / math.max(_sourceW, _sourceH));
    int even(double value) => math.max(2, (value / 2).round() * 2);
    final width = even(_sourceW * scale);
    final height = even(_sourceH * scale);
    final timeMs = math.max(0, (widget.request.frameSeconds * 1000).round());
    final source = widget.request.frameSource ??
        (File video, int frameTimeMs, int width, int height) => readVideoStill(
              video,
              frameTimeMs: frameTimeMs,
              width: width,
              height: height,
              fallback: () => FfmpegCalendarLegacyCoverFrame(
                      outputWidth: width, outputHeight: height)
                  .fromFile(video,
                      frameTimeMs: frameTimeMs,
                      isCurrent: () => !_disposed && _owner.isCurrent),
            );
    Uint8List? bytes;
    try {
      bytes = await source(widget.request.videoFile, timeMs, width, height);
    } catch (_) {
      bytes = null;
    }
    if (_disposed || !_owner.isCurrent) return;
    if (bytes != null && bytes.isNotEmpty) setState(() => _still = bytes);
  }

  // ---- Gestures -------------------------------------------------------------

  Offset _toSource(Offset display) => (display - _frameOffset) * _displayScale;

  Offset _cornerPoint(Rect box, _Corner corner) => switch (corner) {
        _Corner.topLeft => box.topLeft,
        _Corner.topRight => box.topRight,
        _Corner.bottomLeft => box.bottomLeft,
        _Corner.bottomRight => box.bottomRight,
      };

  void _panStart(DragStartDetails details) {
    _dragOrigin = null;
    _dragCorner = null;
    _dragMoves = false;
    if (_ratio == ClipCropRatio.original || !_owner.isCurrent) return;
    final touch = details.localPosition;
    final touchRadius = _cornerTouch * _displayScale;
    final point = _toSource(touch);
    _Corner? nearest;
    var nearestDistance = double.infinity;
    for (final corner in _Corner.values) {
      final distance = (_cornerPoint(_box, corner) - point).distance;
      if (distance <= touchRadius && distance < nearestDistance) {
        nearest = corner;
        nearestDistance = distance;
      }
    }
    if (nearest == null && !_box.contains(point)) return;
    _dragOrigin = _box;
    _dragStart = touch;
    _dragCorner = nearest;
    _dragMoves = nearest == null;
  }

  void _panUpdate(DragUpdateDetails details) {
    final origin = _dragOrigin;
    final start = _dragStart;
    if (origin == null || start == null) return;
    final delta = (details.localPosition - start) * _displayScale;
    final Rect next;
    final corner = _dragCorner;
    if (_dragMoves) {
      next = Rect.fromLTWH(
        (origin.left + delta.dx).clamp(0.0, _sourceW - origin.width),
        (origin.top + delta.dy).clamp(0.0, _sourceH - origin.height),
        origin.width,
        origin.height,
      );
    } else if (corner != null) {
      next = _resized(origin, corner, _cornerPoint(origin, corner) + delta);
    } else {
      return;
    }
    if (next != _box) setState(() => _box = next);
  }

  /// [origin] resized from the corner opposite [corner] towards [point],
  /// keeping the ratio and staying inside the frame.
  Rect _resized(Rect origin, _Corner corner, Offset point) {
    final aspect = _aspect(_ratio);
    final right = corner == _Corner.topRight || corner == _Corner.bottomRight;
    final bottom =
        corner == _Corner.bottomLeft || corner == _Corner.bottomRight;
    final anchor = Offset(right ? origin.left : origin.right,
        bottom ? origin.top : origin.bottom);
    final roomX = right ? _sourceW - anchor.dx : anchor.dx;
    final roomY = bottom ? _sourceH - anchor.dy : anchor.dy;
    final maximum = math.min(roomX, roomY * aspect);
    final minimum =
        math.min(maximum, _largest(_ratio).width * _minimumBoxShare);
    final wanted = math.max(
      right ? point.dx - anchor.dx : anchor.dx - point.dx,
      (bottom ? point.dy - anchor.dy : anchor.dy - point.dy) * aspect,
    );
    final width = wanted.clamp(minimum, maximum);
    final height = width / aspect;
    return Rect.fromLTWH(
      right ? anchor.dx : anchor.dx - width,
      bottom ? anchor.dy : anchor.dy - height,
      width,
      height,
    );
  }

  void _panEnd() {
    _dragOrigin = null;
    _dragStart = null;
    _dragCorner = null;
    _dragMoves = false;
  }

  // ---- Build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final title =
        widget.request.title ?? clipEditText(context, 'ครอบตัด', 'Crop');
    return Theme(
      data: ClipEditStyle.theme(Theme.of(context)),
      child: PostDeeSystemBars(
          navigationBarColor: ClipEditStyle.background,
          child: Scaffold(
            key: const ValueKey('clip-crop-screen'),
            backgroundColor: ClipEditStyle.background,
            body: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(AppTheme.spaceSm,
                        AppTheme.spaceSm, AppTheme.spaceSm, AppTheme.spaceSm),
                    child: Row(
                      children: [
                        ClipEditRoundButton(
                          key: const ValueKey('clip-crop-close'),
                          icon: Icons.close_rounded,
                          tooltip: clipEditText(context, 'ปิด', 'Close'),
                          onPressed: () => _close(null),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: AppTheme.spaceSm),
                            child: Text(
                              title,
                              key: const ValueKey('clip-crop-title'),
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.sectionTitle
                                  .copyWith(color: ClipEditStyle.text),
                            ),
                          ),
                        ),
                        ClipEditRoundButton(
                          key: const ValueKey('clip-crop-done'),
                          icon: Icons.check_rounded,
                          tooltip: clipEditText(context, 'เสร็จ', 'Done'),
                          primary: true,
                          onPressed: _done,
                        ),
                      ],
                    ),
                  ),
                  Expanded(child: _stage(context)),
                  const SizedBox(height: AppTheme.spaceLg),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppTheme.spaceLg),
                    child: PostDeeBalancedWrap(child: Text(
                      clipEditText(context, 'ลากกรอบเพื่อเลือกส่วนที่จะเก็บ',
                          'Drag the frame to choose what to keep'),
                      key: const ValueKey('clip-crop-caption'),
                      textAlign: TextAlign.center,
                      style: AppTheme.labelText
                          .copyWith(color: ClipEditStyle.textSecondary),
                    )),
                  ),
                  const SizedBox(height: AppTheme.spaceLg),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppTheme.spaceMd),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: AppTheme.spaceSm,
                      runSpacing: AppTheme.spaceSm,
                      children: [
                        for (final ratio in _ratios)
                          _RatioChip(
                            key: ValueKey('clip-crop-ratio-${ratio.name}'),
                            ratio: ratio,
                            label: ratio == ClipCropRatio.original
                                ? clipEditText(context, 'ต้นฉบับ', 'Original')
                                : '${ratio.width}:${ratio.height}',
                            selected: ratio == _ratio,
                            onTap: () => _selectRatio(ratio),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppTheme.spaceXl),
                ],
              ),
            ),
          )),
    );
  }

  Widget _stage(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          const margin = AppTheme.spaceLg;
          final roomW = math.max(1.0, constraints.maxWidth - margin * 2);
          final roomH = math.max(1.0, constraints.maxHeight - margin * 2);
          final fit = math.min(roomW / _sourceW, roomH / _sourceH);
          final frameSize = Size(_sourceW * fit, _sourceH * fit);
          _displayScale = 1 / fit;
          _frameOffset = Offset((constraints.maxWidth - frameSize.width) / 2,
              (constraints.maxHeight - frameSize.height) / 2);
          final frameRect = _frameOffset & frameSize;
          final boxRect = Rect.fromLTWH(
            _frameOffset.dx + _box.left * fit,
            _frameOffset.dy + _box.top * fit,
            _box.width * fit,
            _box.height * fit,
          );
          final still = _still;
          return RawGestureDetector(
            key: const ValueKey('clip-crop-stage'),
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            gestures: {
              PanGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
                () => PanGestureRecognizer(),
                (recognizer) {
                  recognizer
                    ..dragStartBehavior = DragStartBehavior.down
                    ..onStart = _panStart
                    ..onUpdate = _panUpdate
                    ..onEnd = (_) {
                      _panEnd();
                    }
                    ..onCancel = _panEnd;
                },
              ),
            },
            child: Stack(
              children: [
                Positioned.fromRect(
                  key: const ValueKey('clip-crop-frame'),
                  rect: frameRect,
                  child: ColoredBox(
                    color: ClipEditStyle.video,
                    child: still == null
                        ? const SizedBox.expand()
                        : Image.memory(
                            still,
                            key: const ValueKey('clip-crop-still'),
                            fit: BoxFit.fill,
                            gaplessPlayback: true,
                            errorBuilder: (_, __, ___) =>
                                const SizedBox.expand(),
                          ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _CropOverlayPainter(
                        frame: frameRect,
                        box: boxRect,
                      ),
                    ),
                  ),
                ),
                Positioned.fromRect(
                  rect: boxRect,
                  child: IgnorePointer(
                    child: Semantics(
                      container: true,
                      label: clipEditText(context, 'กรอบครอบตัด', 'Crop frame'),
                      child:
                          const SizedBox.expand(key: ValueKey('clip-crop-box')),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
}

/// Dims the frame outside the box and draws the box, its thirds and corners.
class _CropOverlayPainter extends CustomPainter {
  const _CropOverlayPainter({required this.frame, required this.box});

  final Rect frame;
  final Rect box;

  @override
  void paint(Canvas canvas, Size size) {
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(frame)
      ..addRect(box);
    canvas.drawPath(outside, Paint()..color = ClipEditStyle.dim);

    final grid = Paint()
      ..color = ClipEditStyle.cropFrame.withValues(alpha: 0.45)
      ..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      final x = box.left + box.width * i / 3;
      final y = box.top + box.height * i / 3;
      canvas.drawLine(Offset(x, box.top), Offset(x, box.bottom), grid);
      canvas.drawLine(Offset(box.left, y), Offset(box.right, y), grid);
    }

    canvas.drawRect(
      box.deflate(_boxBorder / 2),
      Paint()
        ..color = ClipEditStyle.selection
        ..style = PaintingStyle.stroke
        ..strokeWidth = _boxBorder,
    );

    // Each corner is an L sitting just outside the box edge.
    // The corners reach past the video onto the page, so they take the
    // selection green, which shows on both.
    final corner = Paint()..color = ClipEditStyle.selection;
    const t = _cornerThickness;
    final length =
        math.min(_cornerLength, math.min(box.width, box.height) / 2 + t);
    final outer = box.inflate(t / 2);
    for (final (x, y, dx, dy) in [
      (outer.left, outer.top, 1.0, 1.0),
      (outer.right, outer.top, -1.0, 1.0),
      (outer.left, outer.bottom, 1.0, -1.0),
      (outer.right, outer.bottom, -1.0, -1.0),
    ]) {
      canvas.drawRect(
          Rect.fromPoints(Offset(x, y), Offset(x + dx * length, y + dy * t)),
          corner);
      canvas.drawRect(
          Rect.fromPoints(Offset(x, y), Offset(x + dx * t, y + dy * length)),
          corner);
    }
  }

  @override
  bool shouldRepaint(_CropOverlayPainter oldDelegate) =>
      oldDelegate.frame != frame || oldDelegate.box != box;
}

/// One ratio pill: the app's selected choice (mint with the green outline)
/// when chosen, a plain card pill otherwise.
class _RatioChip extends StatelessWidget {
  const _RatioChip({
    super.key,
    required this.ratio,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  static const _height = 36.0;
  static const _iconHeight = 14.0;

  final ClipCropRatio ratio;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = ClipEditStyle.text;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: PostDeePressFeedback(
        child: Material(
          color: selected ? AppTheme.mint : ClipEditStyle.tile,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.pillRadius),
            side: BorderSide(
                color:
                    selected ? AppTheme.selectedOutline : ClipEditStyle.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: _height,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppTheme.spaceMd),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (ratio != ClipCropRatio.original) ...[
                      Container(
                        width: _iconHeight * ratio.width / ratio.height,
                        height: _iconHeight,
                        decoration: BoxDecoration(
                          border: Border.all(color: foreground, width: 1.5),
                        ),
                      ),
                      const SizedBox(width: AppTheme.spaceXs + 2),
                    ],
                    Text(
                      label,
                      maxLines: 1,
                      style: AppTheme.labelText.copyWith(
                          color: foreground, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
