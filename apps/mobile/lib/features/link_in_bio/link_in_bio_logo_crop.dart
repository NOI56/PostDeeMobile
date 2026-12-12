import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import 'link_in_bio_image_picker.dart';
import 'link_in_bio_localizations.dart';

/// The same source rectangle drives the circular preview and saved PNG.
Rect linkInBioLogoCropRect(Size imageSize, {double zoom = 1, Offset? center}) {
  final side = imageSize.shortestSide / zoom.clamp(1.0, 4.0);
  final half = side / 2;
  final focus = center ?? imageSize.center(Offset.zero);
  return Rect.fromLTWH(focus.dx.clamp(half, imageSize.width - half) - half,
      focus.dy.clamp(half, imageSize.height - half) - half, side, side);
}

Future<Uint8List> cropLinkInBioLogo(ui.Image image, Rect source) async {
  final dimension = math.min(512, source.width.round()).clamp(1, 512);
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawImageRect(
      image,
      source,
      Rect.fromLTWH(0, 0, dimension.toDouble(), dimension.toDouble()),
      Paint()..filterQuality = FilterQuality.high);
  final picture = recorder.endRecording();
  ui.Image? output;
  try {
    output = await picture.toImage(dimension, dimension);
    final data = await output.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw const FormatException('บันทึกโลโก้ไม่สำเร็จ');
    return await normalizeLinkInBioImage(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
  } finally {
    output?.dispose();
    picture.dispose();
  }
}

class LinkInBioLogoCropDialog extends StatefulWidget {
  const LinkInBioLogoCropDialog(
      {super.key,
      required this.bytes,
      this.exportImage,
      this.profilePicture = false});

  final Uint8List bytes;
  final Future<Uint8List> Function(ui.Image image, Rect source)? exportImage;

  /// Words for the member's profile picture (owner request 2026-12-12)
  /// instead of a store logo; the crop itself is the same.
  final bool profilePicture;

  @override
  State<LinkInBioLogoCropDialog> createState() =>
      _LinkInBioLogoCropDialogState();
}

class _LinkInBioLogoCropDialogState extends State<LinkInBioLogoCropDialog> {
  ui.Image? _image;
  Offset _center = Offset.zero;
  double _zoom = 1;
  double _startZoom = 1;
  Offset _gestureAnchor = Offset.zero;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  Size get _imageSize =>
      Size(_image!.width.toDouble(), _image!.height.toDouble());
  Rect get _crop =>
      linkInBioLogoCropRect(_imageSize, zoom: _zoom, center: _center);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    ui.Codec? codec;
    try {
      codec = await ui.instantiateImageCodec(widget.bytes);
      final image = (await codec.getNextFrame()).image;
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() {
        _image = image;
        _center = _imageSize.center(Offset.zero);
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'เปิดรูปนี้ไม่ได้ กรุณาเลือกรูปอื่น';
        });
      }
    } finally {
      codec?.dispose();
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  void _updateCrop(double zoom, Offset center) {
    setState(() {
      _zoom = zoom.clamp(1.0, 4.0);
      _center =
          linkInBioLogoCropRect(_imageSize, zoom: _zoom, center: center).center;
    });
  }

  Future<void> _confirm() async {
    if (_image == null || _saving) return;
    setState(() => _saving = true);
    final route = ModalRoute.of(context);
    // Keep export alive if the owned dialog is dismissed during encoding.
    final image = _image!.clone();
    try {
      final bytes =
          await (widget.exportImage ?? cropLinkInBioLogo)(image, _crop);
      if (mounted && route?.isCurrent == true) {
        Navigator.of(context).pop(bytes);
      }
    } catch (_) {
      if (mounted && route?.isCurrent == true) {
        setState(() {
          _saving = false;
          _error = widget.profilePicture
              ? linkInBioText(context, 'บันทึกรูปไม่สำเร็จ กรุณาลองใหม่',
                  'Could not save the picture. Try again.')
              : 'บันทึกโลโก้ไม่สำเร็จ กรุณาลองใหม่';
        });
      }
    } finally {
      image.dispose();
    }
  }

  Widget _preview(double diameter) => Semantics(
      label: widget.profilePicture
          ? linkInBioText(context, 'ลากรูปเพื่อเลือกตำแหน่งรูปในวงกลม',
              'Drag the picture to position it in the circle')
          : linkInBioText(context, 'ลากรูปเพื่อเลือกตำแหน่งโลโก้ในวงกลม',
              'Drag the image to position your logo in the circle'),
      child: GestureDetector(
          key: const ValueKey('link-in-bio-logo-crop-preview'),
          behavior: HitTestBehavior.opaque,
          onScaleStart: _saving
              ? null
              : (details) {
                  _startZoom = _zoom;
                  _gestureAnchor = _crop.center +
                      (details.localFocalPoint -
                              Offset(diameter / 2, diameter / 2)) *
                          (_crop.width / diameter);
                },
          onScaleUpdate: _saving
              ? null
              : (details) {
                  final zoom = (_startZoom * details.scale).clamp(1.0, 4.0);
                  final side = _imageSize.shortestSide / zoom;
                  _updateCrop(
                      zoom,
                      _gestureAnchor -
                          (details.localFocalPoint -
                                  Offset(diameter / 2, diameter / 2)) *
                              (side / diameter));
                },
          child: Container(
              width: diameter,
              height: diameter,
              foregroundDecoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: Theme.of(context).colorScheme.primary, width: 2)),
              child: ClipOval(
                  child: ColoredBox(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      child: CustomPaint(
                          painter: _LogoCropPainter(_image!, _crop)))))));

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: PostDeeBalancedWrap(
              child: Text(widget.profilePicture
                  ? linkInBioText(
                      context, 'ปรับตำแหน่งรูปโปรไฟล์', 'Adjust profile picture')
                  : linkInBioText(context, 'ปรับตำแหน่งโลโก้', 'Adjust logo'))),
          content: SizedBox(
              width: 320,
              child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                PostDeeBalancedWrap(child: Text(linkInBioText(context, 'ลากรูปเพื่อจัดตำแหน่ง ใช้สองนิ้วหรือเลื่อนแถบเพื่อซูม',
                    'Drag to reposition. Pinch or use the slider to zoom.'),
                    textAlign: TextAlign.center)),
                const SizedBox(height: 20),
                if (_loading) const CircularProgressIndicator(),
                if (_image != null) ...[
                  LayoutBuilder(
                      builder: (context, constraints) => Center(
                          child:
                              _preview(math.min(260, constraints.maxWidth)))),
                  const SizedBox(height: 16),
                  PostDeeBalancedWrap(child: Text(linkInBioText(context, 'ซูม ${_zoom.toStringAsFixed(1)} เท่า',
                      'Zoom ${_zoom.toStringAsFixed(1)}×'))),
                  Slider(
                      key: const ValueKey('link-in-bio-logo-crop-zoom'),
                      min: 1,
                      max: 4,
                      value: _zoom,
                      label: linkInBioText(context, '${_zoom.toStringAsFixed(1)} เท่า',
                          '${_zoom.toStringAsFixed(1)}×'),
                      onChanged: _saving
                          ? null
                          : (value) => _updateCrop(value, _center)),
                  TextButton.icon(
                      key: const ValueKey('link-in-bio-logo-crop-reset'),
                      onPressed: _saving
                          ? null
                          : () =>
                              _updateCrop(1, _imageSize.center(Offset.zero)),
                      icon: const Icon(Icons.center_focus_strong),
                      label: PostDeeBalancedWrap(child: Text(linkInBioText(context, 'รีเซ็ต', 'Reset')))),
                ],
                if (_error != null)
                  PostDeeBalancedWrap(child: Text(localizeLinkInBioMessage(context, _error!),
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error))),
              ]))),
          actions: [
            TextButton(
                key: const ValueKey('link-in-bio-logo-crop-cancel'),
                onPressed: _saving ? null : () => Navigator.of(context).pop(),
                child: PostDeeBalancedWrap(child: Text(linkInBioText(context, 'ยกเลิก', 'Cancel')))),
            PostDeePressFeedback(child: FilledButton(
                key: const ValueKey('link-in-bio-logo-crop-confirm'),
                onPressed: _image == null || _saving ? null : _confirm,
                child: PostDeeBalancedWrap(child: Text(_saving
                    ? linkInBioText(context, 'กำลังบันทึก…', 'Saving…')
                    : widget.profilePicture
                        ? linkInBioText(context, 'ใช้รูปนี้', 'Use this picture')
                        : linkInBioText(context, 'ใช้โลโก้นี้', 'Use this logo'))))),
          ]);
}

class _LogoCropPainter extends CustomPainter {
  const _LogoCropPainter(this.image, this.source);
  final ui.Image image;
  final Rect source;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawImageRect(image, source,
      Offset.zero & size, Paint()..filterQuality = FilterQuality.high);

  @override
  bool shouldRepaint(_LogoCropPainter oldDelegate) =>
      image != oldDelegate.image || source != oldDelegate.source;
}
