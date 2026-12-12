import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/motion/postdee_press_feedback.dart';
import '../../../core/theme/app_theme.dart';
import '../../shared/postdee_line_breaks.dart';
import '../../shared/postdee_sheet.dart';
import '../../shared/postdee_skeleton.dart';
import '../uploader_localizations.dart';
import 'clip_gallery_source.dart';

/// PostDee's own clip picker on Android (owner request 2026-12-13): a grid of
/// the videos on the phone, newest first, with an album menu, in the app's
/// look. It lists only videos stored on the phone, so a clip never has to be
/// downloaded from online storage first. The phone's own picker stays one tap
/// away, and is the way in when the member does not allow access.
class ClipGalleryScreen extends StatefulWidget {
  const ClipGalleryScreen({
    super.key,
    this.source = const MethodChannelClipGallerySource(),
    this.pageSize = 120,
  });

  final ClipGallerySource source;
  final int pageSize;

  /// Opens the gallery full screen and answers what the member chose, or
  /// null when it was closed.
  static Future<ClipGalleryResult?> open(
    BuildContext context, {
    ClipGallerySource source = const MethodChannelClipGallerySource(),
  }) =>
      Navigator.of(context).push<ClipGalleryResult>(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ClipGalleryScreen(source: source),
      ));

  @override
  State<ClipGalleryScreen> createState() => _ClipGalleryScreenState();
}

class _ClipGalleryScreenState extends State<ClipGalleryScreen>
    with WidgetsBindingObserver {
  ClipGalleryAccess? _access;
  List<ClipGalleryAlbum> _albums = const [];
  ClipGalleryAlbum? _album;
  final _items = <ClipGalleryItem>[];
  final _thumbnails = <String, Future<String?>>{};
  bool _loading = true;
  bool _loadingMore = false;
  bool _reachedEnd = false;
  bool _failed = false;
  ClipGalleryItem? _selected;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start(ask: true));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from the phone's settings, the member may have allowed access.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        (_access == ClipGalleryAccess.blocked ||
            _access == ClipGalleryAccess.notGranted)) {
      unawaited(_start(ask: false));
    }
  }

  Future<void> _start({required bool ask}) async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      var access = await widget.source.access();
      if (ask && access == ClipGalleryAccess.notGranted) {
        access = await widget.source.requestAccess();
      }
      if (!mounted || generation != _generation) return;
      _access = access;
      if (access == ClipGalleryAccess.notGranted ||
          access == ClipGalleryAccess.blocked) {
        setState(() => _loading = false);
        return;
      }
      await _reload(generation);
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _reload(int generation) async {
    final albums = await widget.source.albums();
    final page = await widget.source
        .videos(albumId: _album?.id, offset: 0, limit: widget.pageSize);
    if (!mounted || generation != _generation) return;
    setState(() {
      _albums = albums;
      if (_album != null && !albums.any((album) => album.id == _album!.id)) {
        _album = null;
      }
      _items
        ..clear()
        ..addAll(page);
      _reachedEnd = page.length < widget.pageSize;
      if (_selected != null &&
          !_items.any((item) => item.uri == _selected!.uri)) {
        _selected = null;
      }
      _loading = false;
    });
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _reachedEnd || _loading) return;
    final generation = _generation;
    _loadingMore = true;
    try {
      final page = await widget.source.videos(
          albumId: _album?.id, offset: _items.length, limit: widget.pageSize);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items.addAll(page);
        _reachedEnd = page.length < widget.pageSize;
      });
    } catch (_) {
      // The next scroll tries again.
    } finally {
      _loadingMore = false;
    }
  }

  Future<void> _chooseAlbum() async {
    final chosen = await showPostDeeSheet<_AlbumChoice>(
      context: context,
      builder: (context) => _AlbumSheet(albums: _albums, selected: _album),
    );
    if (chosen == null || !mounted || chosen.album?.id == _album?.id) return;
    setState(() {
      _album = chosen.album;
      _selected = null;
    });
    final generation = ++_generation;
    setState(() => _loading = true);
    try {
      await _reload(generation);
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _allowMore() async {
    final access = await widget.source.requestAccess();
    if (!mounted) return;
    _access = access;
    await _start(ask: false);
  }

  void _useSystemPicker() =>
      Navigator.of(context).pop(const ClipGalleryUseSystemPicker());

  // A still that could not be made is asked for again when its tile
  // comes back into view.
  Future<String?> _thumbnailOf(ClipGalleryItem item) =>
      _thumbnails.putIfAbsent(item.uri, () {
        final future = widget.source.thumbnail(item);
        future.then<void>((path) {
          if (path == null) _thumbnails.remove(item.uri);
        }, onError: (Object _) => _thumbnails.remove(item.uri));
        return future;
      });

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return Scaffold(
      body: DecoratedBox(
        decoration: AppTheme.screenBackground,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(context),
              if (_access == ClipGalleryAccess.limited) _limitedNotice(context),
              Expanded(child: _body(context)),
              if (_items.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg,
                      AppTheme.spaceSm, AppTheme.spaceLg, AppTheme.spaceMd),
                  child: PostDeePressFeedback(
                    child: FilledButton(
                      key: const ValueKey('clip-gallery-next'),
                      onPressed: selected == null
                          ? null
                          : () => Navigator.of(context)
                              .pop(ClipGalleryPicked(selected)),
                      child: PostDeeOneLine(
                          child: Text(uploaderText(context, 'ถัดไป', 'Next'))),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final showsAlbums = _items.isNotEmpty || _album != null;
    final title =
        _album?.name ?? uploaderText(context, 'วิดีโอทั้งหมด', 'All videos');
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceXs, vertical: AppTheme.spaceXs),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('clip-gallery-close'),
            tooltip: uploaderText(context, 'ปิด', 'Close'),
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close_rounded),
          ),
          Expanded(
            child: Center(
              child: showsAlbums
                  ? TextButton(
                      key: const ValueKey('clip-gallery-album'),
                      onPressed: _albums.isEmpty ? null : _chooseAlbum,
                      style: TextButton.styleFrom(
                          foregroundColor: AppTheme.textPrimary),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.sectionTitle),
                          ),
                          const Icon(Icons.keyboard_arrow_down_rounded),
                        ],
                      ),
                    )
                  : Text(uploaderText(context, 'เลือกคลิป', 'Choose a clip'),
                      style: AppTheme.sectionTitle),
            ),
          ),
          TextButton(
            key: const ValueKey('clip-gallery-system-picker'),
            onPressed: _useSystemPicker,
            child: PostDeeOneLine(
                child: Text(uploaderText(
                    context, 'เลือกจากที่อื่น', 'Pick from elsewhere'))),
          ),
        ],
      ),
    );
  }

  Widget _limitedNotice(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppTheme.spaceLg, 0, AppTheme.spaceSm, AppTheme.spaceXs),
      child: Row(
        children: [
          Expanded(
            child: PostDeeBalancedWrap(
              child: Text(
                uploaderText(context, 'PostDee เห็นเฉพาะคลิปที่คุณอนุญาต',
                    'PostDee sees only the clips you allowed'),
                style: AppTheme.captionText,
              ),
            ),
          ),
          TextButton(
            key: const ValueKey('clip-gallery-allow-more'),
            onPressed: _allowMore,
            child: PostDeeOneLine(
                child: Text(uploaderText(
                    context, 'เลือกคลิปเพิ่ม', 'Allow more clips'))),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (_loading) return _skeletonGrid(context);
    final access = _access;
    if (access == ClipGalleryAccess.notGranted ||
        access == ClipGalleryAccess.blocked) {
      return _message(
        context,
        key: const ValueKey('clip-gallery-no-access'),
        title: uploaderText(context, 'ให้ PostDee เห็นวิดีโอในเครื่อง',
            'Let PostDee see the videos on your phone'),
        body: uploaderText(
            context,
            'เพื่อเลือกคลิปจากเครื่องได้ทันที ไม่ต้องรอดาวน์โหลด',
            'So you can pick a clip from your phone right away, with no download wait'),
        action: access == ClipGalleryAccess.blocked
            ? (
                uploaderText(context, 'เปิดการตั้งค่า', 'Open settings'),
                widget.source.openSettings,
              )
            : (
                uploaderText(context, 'อนุญาต', 'Allow'),
                () => _start(ask: true),
              ),
      );
    }
    if (_failed) {
      return _message(
        context,
        key: const ValueKey('clip-gallery-failed'),
        title: uploaderText(context, 'โหลดวิดีโอในเครื่องไม่สำเร็จ',
            'Could not load the videos on your phone'),
        action: (
          uploaderText(context, 'ลองอีกครั้ง', 'Try again'),
          () => _start(ask: false),
        ),
      );
    }
    if (_items.isEmpty) {
      return _message(
        context,
        key: const ValueKey('clip-gallery-empty'),
        title: uploaderText(context, 'ยังไม่มีวิดีโอในเครื่อง',
            'There are no videos on your phone yet'),
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.extentAfter < 600) unawaited(_loadMore());
        return false;
      },
      child: GridView.builder(
        key: const ValueKey('clip-gallery-grid'),
        padding: const EdgeInsets.symmetric(horizontal: 2),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 4,
          mainAxisSpacing: 2,
          crossAxisSpacing: 2,
          childAspectRatio: 3 / 4,
        ),
        itemCount: _items.length,
        itemBuilder: (context, index) {
          final item = _items[index];
          return _ClipTile(
            key: ValueKey('clip-gallery-item-$index'),
            item: item,
            thumbnail: _thumbnailOf(item),
            selected: _selected?.uri == item.uri,
            onTap: () => setState(
                () => _selected = _selected?.uri == item.uri ? null : item),
          );
        },
      ),
    );
  }

  Widget _skeletonGrid(BuildContext context) {
    return PostDeeSkeletonRegion(
      label: uploaderText(context, 'กำลังโหลดวิดีโอ', 'Loading videos'),
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 2),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 4,
          mainAxisSpacing: 2,
          crossAxisSpacing: 2,
          childAspectRatio: 3 / 4,
        ),
        itemCount: 24,
        itemBuilder: (_, __) =>
            const PostDeeSkeleton(height: double.infinity, radius: 0),
      ),
    );
  }

  Widget _message(
    BuildContext context, {
    required Key key,
    required String title,
    String? body,
    (String, Future<void> Function())? action,
  }) {
    return Center(
      key: key,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTheme.spaceXl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PostDeeBalancedWrap(
              child: Text(title,
                  textAlign: TextAlign.center, style: AppTheme.sectionTitle),
            ),
            if (body != null) ...[
              const SizedBox(height: AppTheme.spaceSm),
              PostDeeBalancedWrap(
                child: Text(body,
                    textAlign: TextAlign.center, style: AppTheme.labelText),
              ),
            ],
            const SizedBox(height: AppTheme.spaceLg),
            if (action case (final label, final onPressed))
              PostDeePressFeedback(
                child: FilledButton(
                  key: const ValueKey('clip-gallery-action'),
                  onPressed: onPressed,
                  child: PostDeeOneLine(child: Text(label)),
                ),
              ),
            TextButton(
              key: const ValueKey('clip-gallery-message-system-picker'),
              onPressed: _useSystemPicker,
              child: PostDeeOneLine(
                  child: Text(uploaderText(
                      context, 'เลือกจากที่อื่น', 'Pick from elsewhere'))),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClipTile extends StatelessWidget {
  const _ClipTile({
    super.key,
    required this.item,
    required this.thumbnail,
    required this.selected,
    required this.onTap,
  });

  final ClipGalleryItem item;
  final Future<String?> thumbnail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final duration = item.durationMs;
    return Semantics(
      selected: selected,
      button: true,
      label: [
        if (item.name.isNotEmpty) item.name,
        if (duration != null) clipGalleryDuration(duration),
      ].join(', '),
      excludeSemantics: true,
      child: PostDeePressFeedback(
        child: GestureDetector(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: AppTheme.border),
              FutureBuilder<String?>(
                future: thumbnail,
                builder: (context, snapshot) {
                  final path = snapshot.data;
                  if (path == null) return const SizedBox.shrink();
                  return Image.file(File(path),
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink());
                },
              ),
              if (selected)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    border: Border.all(color: AppTheme.accent, width: 3),
                  ),
                ),
              Positioned(
                top: AppTheme.spaceXs + 2,
                right: AppTheme.spaceXs + 2,
                child: _SelectionMark(selected: selected),
              ),
              if (duration != null)
                Positioned(
                  right: AppTheme.spaceXs + 2,
                  bottom: AppTheme.spaceXs,
                  child: Text(
                    clipGalleryDuration(duration),
                    style: const TextStyle(
                      fontSize: AppTheme.fontMicro,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      shadows: [
                        Shadow(color: Color(0xB3000000), blurRadius: 4)
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectionMark extends StatelessWidget {
  const _SelectionMark({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected
            ? AppTheme.actionBackground
            : Colors.black.withValues(alpha: 0.2),
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: selected
          ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
          : null,
    );
  }
}

/// "0:22", "12:05" or "1:02:03".
String clipGalleryDuration(int milliseconds) {
  final total = (milliseconds / 1000).round();
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = (total % 60).toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${minutes.toString().padLeft(2, '0')}:$seconds'
      : '$minutes:$seconds';
}

class _AlbumChoice {
  const _AlbumChoice(this.album);

  /// Null for every video.
  final ClipGalleryAlbum? album;
}

class _AlbumSheet extends StatelessWidget {
  const _AlbumSheet({required this.albums, required this.selected});

  final List<ClipGalleryAlbum> albums;
  final ClipGalleryAlbum? selected;

  @override
  Widget build(BuildContext context) {
    final rows = <(ClipGalleryAlbum?, String, int?)>[
      (null, uploaderText(context, 'วิดีโอทั้งหมด', 'All videos'), null),
      for (final album in albums) (album, album.name, album.count),
    ];
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeSheetHeader(
              title: uploaderText(context, 'เลือกอัลบั้ม', 'Choose an album')),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                  AppTheme.spaceLg, 0, AppTheme.spaceLg, AppTheme.spaceLg),
              // A Material, not a DecoratedBox, so the rows' ink shows.
              child: Material(
                color: AppTheme.glass,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  side: BorderSide(color: AppTheme.border),
                  borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                ),
                child: Column(
                  children: [
                    for (final (index, (album, name, count))
                        in rows.indexed) ...[
                      if (index > 0) Divider(height: 1, color: AppTheme.border),
                      PostDeePressFeedback(
                          child: ListTile(
                        key: ValueKey(
                            'clip-gallery-album-${album?.id ?? 'all'}'),
                        title: Text(name,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: count == null
                            ? null
                            : Text(uploaderText(
                                context, '$count คลิป', '$count clips')),
                        trailing: album?.id == selected?.id
                            ? Icon(Icons.check_rounded,
                                color: AppTheme.accentCyanInk)
                            : null,
                        onTap: () =>
                            Navigator.of(context).pop(_AlbumChoice(album)),
                      )),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
