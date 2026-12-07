import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import 'support_stickers.generated.dart';

/// Loads one of the member's support pictures by its id.
typedef SupportPictureLoader = Future<Uint8List> Function(String imageId);

/// The name of a sticker, read aloud and shown in the picker. An id this
/// build does not know (a sticker added later) reads as "Sticker".
String supportStickerLabel(BuildContext context, String id) {
  String text(String thai, String english) => postDeeText(context, thai, english);
  return switch (id) {
    'hello' => text('สวัสดี', 'Hello'),
    'thanks' => text('ขอบคุณ', 'Thank you'),
    'ok' => text('โอเค', 'OK'),
    'waiting' => text('รอสักครู่', 'Please wait'),
    'problem' => text('มีปัญหา', 'There is a problem'),
    'question' => text('มีคำถาม', 'I have a question'),
    'please' => text('ช่วยหน่อยนะ', 'Please help'),
    'yay' => text('เย้', 'Yay'),
    _ => text('สติกเกอร์', 'Sticker'),
  };
}

/// Opens the sticker picker; returns the chosen sticker id, or null.
Future<String?> showSupportStickerSheet(BuildContext context) {
  return showPostDeeSheet<String>(
    context: context,
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PostDeeSheetHeader(
          title: postDeeText(sheetContext, 'เลือกสติกเกอร์', 'Choose a sticker'),
          closeKey: const ValueKey('support-sticker-close'),
        ),
        // Four across on a phone; a wide screen gets more columns, and a
        // short one scrolls instead of cutting stickers off.
        Flexible(
          child: GridView.extent(
            key: const ValueKey('support-sticker-grid'),
            maxCrossAxisExtent: 96,
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            children: [
              for (final id in supportStickerIds)
                PostDeePressFeedback(
                  child: InkWell(
                    key: ValueKey('support-sticker-$id'),
                    borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                    onTap: () => Navigator.of(sheetContext).pop(id),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: SupportStickerImage(id: id),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// One of the app's stickers. Stickers are app-owned art, drawn without a
/// chat bubble around them.
class SupportStickerImage extends StatelessWidget {
  const SupportStickerImage({super.key, required this.id, this.size});

  final String id;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final label = supportStickerLabel(context, id);
    if (!supportStickerIds.contains(id)) {
      return PostDeeBalancedWrap(child: Text('[$label]',
          style: TextStyle(fontSize: AppTheme.fontBody, color: AppTheme.textSecondary)));
    }
    return Image.asset(
      supportStickerAsset(id),
      width: size,
      height: size,
      semanticLabel: label,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
  }
}

/// Remembers loaded pictures while the chat is open, so scrolling and
/// polling never fetch a picture twice.
class SupportPictureCache {
  SupportPictureCache(this._load);

  final SupportPictureLoader _load;
  final _pictures = <String, Future<Uint8List>>{};

  Future<Uint8List> load(String imageId) => _pictures.putIfAbsent(imageId, () => _load(imageId));

  void forget(String imageId) => _pictures.remove(imageId);
}

/// The size a picture takes in the chat: at most 220 wide and 280 tall,
/// keeping its shape.
Size supportPictureBubbleSize(int width, int height) {
  const maxWidth = 220.0, maxHeight = 280.0;
  final scale = math.min(maxWidth / width, maxHeight / height);
  return Size(math.max(48, width * scale), math.max(48, height * scale));
}

/// A picture in the chat. It loads when shown, opens full screen on tap,
/// and after the retention period shows that it expired.
class SupportPictureView extends StatefulWidget {
  const SupportPictureView({super.key, required this.image, required this.cache});

  final SupportImageResult image;
  final SupportPictureCache cache;

  @override
  State<SupportPictureView> createState() => _SupportPictureViewState();
}

class _SupportPictureViewState extends State<SupportPictureView> {
  late Future<Uint8List> _picture = widget.cache.load(widget.image.id);

  void _retry() {
    widget.cache.forget(widget.image.id);
    setState(() => _picture = widget.cache.load(widget.image.id));
  }

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) => postDeeText(context, thai, english);
    final size = supportPictureBubbleSize(widget.image.width, widget.image.height);
    if (widget.image.expired) return SupportPictureNote(text('รูปหมดอายุแล้ว', 'Picture expired'));
    return FutureBuilder<Uint8List>(
      future: _picture,
      builder: (context, snapshot) {
        final error = snapshot.error;
        if (error is ApiException && error.code == 'SUPPORT_IMAGE_EXPIRED') {
          return SupportPictureNote(text('รูปหมดอายุแล้ว', 'Picture expired'));
        }
        if (error != null) {
          return PostDeePressFeedback(
            child: InkWell(
              key: const ValueKey('support-picture-retry'),
              onTap: _retry,
              child: SupportPictureNote(
                  text('โหลดรูปไม่สำเร็จ แตะเพื่อลองใหม่', 'Could not load the picture. Tap to retry.')),
            ),
          );
        }
        final bytes = snapshot.data;
        if (bytes == null) {
          return Semantics(
            label: text('กำลังโหลดรูป', 'Loading picture'),
            child: SizedBox.fromSize(
              size: size,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppTheme.borderSoft,
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                ),
              ),
            ),
          );
        }
        return SupportPictureThumbnail(bytes: bytes, size: size);
      },
    );
  }
}

/// A picture's bytes in the chat, opening full screen on tap.
class SupportPictureThumbnail extends StatelessWidget {
  const SupportPictureThumbnail({super.key, required this.bytes, this.size});

  final Uint8List bytes;
  final Size? size;

  @override
  Widget build(BuildContext context) {
    final label = postDeeText(context, 'รูปภาพ', 'Picture');
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      child: Image.memory(
        bytes,
        width: size?.width,
        height: size?.height,
        fit: size == null ? BoxFit.contain : BoxFit.cover,
        semanticLabel: label,
        gaplessPlayback: true,
        // Keeps a 1600-pixel picture from taking full-size memory in the list.
        cacheWidth: 660,
      ),
    );
    return PostDeePressFeedback(
      child: InkWell(
        key: const ValueKey('support-picture'),
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => SupportPictureViewer(bytes: bytes, label: label),
        )),
        child: size == null
            ? ConstrainedBox(constraints: const BoxConstraints(maxWidth: 220, maxHeight: 280), child: image)
            : image,
      ),
    );
  }
}

/// A short grey line in place of a picture that cannot be shown.
class SupportPictureNote extends StatelessWidget {
  const SupportPictureNote(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => PostDeeBalancedWrap(child: Text(
        message,
        key: const ValueKey('support-picture-note'),
        style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textMuted, fontStyle: FontStyle.italic),
      ));
}

/// A picture full screen, with pinch to zoom.
class SupportPictureViewer extends StatelessWidget {
  const SupportPictureViewer({super.key, required this.bytes, required this.label});

  final Uint8List bytes;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        leading: IconButton(
          tooltip: postDeeText(context, 'ปิด', 'Close'),
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: InteractiveViewer(
          maxScale: 5,
          child: Center(child: Image.memory(bytes, semanticLabel: label, fit: BoxFit.contain)),
        ),
      ),
    );
  }
}

/// Tells the team the member is typing, at most once per [interval] while
/// the text keeps changing. Failures are ignored: the dots are a courtesy.
class SupportTypingSignal {
  SupportTypingSignal(this._send,
      {this.interval = const Duration(seconds: 4), DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final Future<void> Function() _send;
  final Duration interval;
  final DateTime Function() _now;
  DateTime? _lastSent;
  var _lastText = '';

  void textChanged(String text) {
    final changed = text != _lastText;
    _lastText = text;
    if (!changed || text.trim().isEmpty) return;
    final now = _now();
    final last = _lastSent;
    if (last != null && now.difference(last) < interval) return;
    _lastSent = now;
    unawaited(Future.sync(_send).catchError((Object _) {}));
  }

  /// A sent message clears the member's signal on the server; start over.
  void messageSent() {
    _lastSent = null;
    _lastText = '';
  }
}
