import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../home/home_draft_thumbnail.dart';
import '../shared/post_thumbnail_store.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_motion.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_spring_motion.dart';
import '../shared/postdee_toast.dart';
import 'clip_group_draft_list.dart';
import 'draft_storage_disclosure.dart';
import 'publish_draft_label.dart';
import 'uploader_localizations.dart';

/// What a batch delete did: how many entries went, how many could not be
/// deleted, and the drafts that are left.
class PublishDraftsDeleteResult {
  const PublishDraftsDeleteResult({
    required this.deleted,
    required this.failed,
    required this.entries,
  });

  final int deleted;
  final int failed;
  final List<ClipGroupDraftListEntry> entries;
}

/// Deletes [entries] without asking again (the screen already asked once).
/// Returns null when the delete was called off, for example because a
/// running AI caption would be lost and the seller kept it.
typedef PublishDraftsDelete = Future<PublishDraftsDeleteResult?> Function(
    List<ClipGroupDraftListEntry> entries);

typedef PublishDraftThumbnailBuilder = Widget Function(
    BuildContext context, ClipGroupDraftListEntry entry);

/// The seller's local drafts as a grid of 9:16 covers, like a phone gallery.
///
/// Tap a draft to keep editing it. "Select" (or a long press) turns on
/// selection, and one confirmation deletes every selected draft. Drafts are
/// never deleted automatically; the header shows roughly how much space they
/// use so the seller can decide when to clean up.
class PublishDraftsScreen extends StatefulWidget {
  const PublishDraftsScreen({
    super.key,
    required this.entries,
    required this.now,
    required this.onOpen,
    required this.onDelete,
    this.thumbnailBuilder,
  });

  final List<ClipGroupDraftListEntry> entries;
  final DateTime Function() now;

  /// Called after this screen has closed itself.
  final void Function(ClipGroupDraftListEntry entry) onOpen;
  final PublishDraftsDelete onDelete;
  final PublishDraftThumbnailBuilder? thumbnailBuilder;

  @override
  State<PublishDraftsScreen> createState() => _PublishDraftsScreenState();
}

String _entryId(ClipGroupDraftListEntry entry) => entry.primaryDraft.id;

/// Roughly how much app storage the drafts' videos and covers take.
int publishDraftsStorageBytes(Iterable<ClipGroupDraftListEntry> entries) {
  var total = 0;
  for (final entry in entries) {
    for (final draft in entry.members) {
      total += draft.videoSizeBytes;
      total += draft.cover?.sizeBytes ?? 0;
    }
  }
  return total;
}

String formatDraftStorage(int bytes) {
  const mb = 1024 * 1024;
  const gb = 1024 * mb;
  if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(1)} GB';
  if (bytes >= mb) return '${(bytes / mb).round()} MB';
  return '< 1 MB';
}

/// The grid's cross-axis count and spacing, shared with the tile motion.
const _gridColumns = 3;
const _gridSpacing = 4.0;

class _PublishDraftsScreenState extends State<PublishDraftsScreen>
    with TickerProviderStateMixin {
  late List<ClipGroupDraftListEntry> _entries = List.of(widget.entries);
  bool _selecting = false;
  final _selected = <String>{};
  bool _deleting = false;

  /// While deleted drafts fade out, the grid still draws them in their old
  /// cells; [_entries] already holds only the drafts that are left.
  List<ClipGroupDraftListEntry>? _leavingGrid;
  Set<String> _leavingIds = const {};

  /// The cell each remaining draft slides from once the deleted ones left.
  Map<String, int> _slideFrom = const {};
  late final AnimationController _leave;
  late final AnimationController _slide;

  List<ClipGroupDraftListEntry> get _grid => _leavingGrid ?? _entries;

  @override
  void initState() {
    super.initState();
    _leave = AnimationController(
        vsync: this, duration: PostDeeMotion.stateChange);
    _slide = AnimationController(
        vsync: this, duration: PostDeeMotion.stateChange);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!postDeeMotionAllowed(context)) _settleGridMotion();
  }

  @override
  void dispose() {
    _leave.dispose();
    _slide.dispose();
    super.dispose();
  }

  /// Ends any running tile motion at once, showing the grid as it is.
  void _settleGridMotion() {
    _leave
      ..stop()
      ..value = 0;
    _slide
      ..stop()
      ..value = 0;
    _leavingGrid = null;
    _leavingIds = const {};
    _slideFrom = const {};
  }

  /// Fades the drafts that were just deleted out of their cells, then
  /// slides the ones left into their new places. The deletion itself has
  /// already happened; this only eases the drawing.
  void _animateRemoval(
      List<ClipGroupDraftListEntry> before, Set<String> gone) {
    if (gone.isEmpty || !postDeeMotionAllowed(context)) return;
    final now = {for (final entry in _entries) _entryId(entry): entry};
    final known = before.map(_entryId).toSet();
    _leavingIds = gone;
    _leavingGrid = [
      for (final entry in before)
        if (gone.contains(_entryId(entry)))
          entry
        else if (now[_entryId(entry)] case final current?)
          current,
      for (final entry in _entries)
        if (!known.contains(_entryId(entry))) entry,
    ];
    _leave.forward(from: 0).whenCompleteOrCancel(() {
      final shown = _leavingGrid;
      if (!mounted || _leave.value < 1 || shown == null) return;
      final from = <String, int>{};
      for (var index = 0; index < shown.length; index++) {
        final id = _entryId(shown[index]);
        if (_leavingIds.contains(id)) continue;
        final to = _entries.indexWhere((entry) => _entryId(entry) == id);
        if (to >= 0 && to != index) from[id] = index;
      }
      setState(() {
        _leave.value = 0;
        _leavingGrid = null;
        _leavingIds = const {};
        _slideFrom = from;
      });
      if (from.isEmpty) return;
      _slide.forward(from: 0).whenCompleteOrCancel(() {
        if (!mounted || _slide.value < 1) return;
        setState(() {
          _slide.value = 0;
          _slideFrom = const {};
        });
      });
    });
  }

  bool get _allSelected =>
      _entries.isNotEmpty && _selected.length == _entries.length;

  void _startSelecting([ClipGroupDraftListEntry? first]) {
    if (_deleting) return;
    setState(() {
      _selecting = true;
      if (first != null) _selected.add(_entryId(first));
    });
  }

  void _stopSelecting() {
    setState(() {
      _selecting = false;
      _selected.clear();
    });
  }

  void _toggle(ClipGroupDraftListEntry entry) {
    if (_deleting) return;
    final id = _entryId(entry);
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  void _toggleAll() {
    if (_deleting) return;
    setState(() {
      if (_allSelected) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(_entries.map(_entryId));
      }
    });
  }

  void _open(ClipGroupDraftListEntry entry) {
    Navigator.of(context).pop();
    widget.onOpen(entry);
  }

  Future<void> _deleteSelected() async {
    final chosen =
        _entries.where((entry) => _selected.contains(_entryId(entry))).toList();
    if (chosen.isEmpty || _deleting) return;
    final hasClipSet = chosen.any((entry) => entry.isGroup);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const ValueKey('publish-drafts-delete-dialog'),
        scrollable: true,
        title: Text(chosen.length == 1
            ? uploaderText(dialogContext, 'ลบฉบับร่างนี้?', 'Delete this draft?')
            : uploaderText(dialogContext, 'ลบ ${chosen.length} ฉบับร่าง?',
                'Delete ${chosen.length} drafts?')),
        content: Text([
          uploaderText(
              dialogContext,
              'ร่างที่เลือกจะถูกลบ รวมถึงสำเนาวิดีโอและหน้าปกที่ PostDee เก็บไว้ กู้คืนไม่ได้ · คลิปในแกลเลอรีของคุณยังอยู่',
              'The selected drafts will be deleted, with the video copies and covers PostDee keeps for them. This cannot be undone. The clips in your gallery stay.'),
          if (hasClipSet)
            uploaderText(
                dialogContext,
                'ชุดคลิปจะถูกลบทั้งชุด โพสต์ที่ส่งแล้วจะยังอยู่',
                'Clip sets are deleted as a whole. Submitted posts remain.'),
        ].join('\n\n')),
        actions: [
          TextButton(
            key: const ValueKey('publish-drafts-delete-cancel'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(uploaderText(dialogContext, 'ยกเลิก', 'Cancel')),
          ),
          PostDeePressFeedback(
            child: FilledButton(
              key: const ValueKey('publish-drafts-delete-confirm'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: AppTheme.danger,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(uploaderText(dialogContext, 'ลบ', 'Delete')),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleting = true);
    PublishDraftsDeleteResult? result;
    try {
      result = await widget.onDelete(chosen);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
    if (!mounted || result == null) return;
    final done = result;
    setState(() {
      final before = List.of(_entries);
      _settleGridMotion();
      _entries = List.of(done.entries);
      final kept = _entries.map(_entryId).toSet();
      _animateRemoval(before, {
        for (final entry in before)
          if (!kept.contains(_entryId(entry))) _entryId(entry),
      });
      final left = _entries.map(_entryId).toSet();
      _selected.removeWhere((id) => !left.contains(id));
      if (done.failed == 0) {
        _selecting = false;
        _selected.clear();
      }
    });
    final total = done.deleted + done.failed;
    final message = done.failed == 0
        ? (done.deleted == 1
            ? uploaderText(context, 'ลบฉบับร่างแล้ว', 'Draft deleted')
            : uploaderText(context, 'ลบแล้ว ${done.deleted} ฉบับร่าง',
                'Deleted ${done.deleted} drafts'))
        : uploaderText(
            context,
            'ลบได้ ${done.deleted} จาก $total ฉบับร่าง ลองลบที่เหลืออีกครั้ง',
            'Deleted ${done.deleted} of $total drafts. Try again for the rest.');
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(postDeeToast(
        key: const ValueKey('publish-drafts-delete-result'),
        Text(message),
        tone: done.failed == 0
            ? PostDeeToastTone.success
            : PostDeeToastTone.error,
      ));
  }

  @override
  Widget build(BuildContext context) {
    final thai = uploaderUsesThai(context);
    final languageCode = postDeeLanguageCode(context);
    final storage = formatDraftStorage(publishDraftsStorageBytes(_entries));
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selecting) _stopSelecting();
      },
      child: Scaffold(
        key: const ValueKey('publish-drafts-screen'),
        appBar: AppBar(
          leading: IconButton(
            key: const ValueKey('publish-drafts-close'),
            tooltip: _selecting
                ? uploaderText(context, 'เลิกเลือก', 'Cancel selection')
                : uploaderText(context, 'ปิด', 'Close'),
            icon: const Icon(Icons.close),
            onPressed: _selecting
                ? _stopSelecting
                : () => Navigator.of(context).maybePop(),
          ),
          title: Text(
            _selecting
                ? (_selected.isEmpty
                    ? uploaderText(context, 'เลือกฉบับร่าง', 'Select drafts')
                    : uploaderText(context, 'เลือกแล้ว ${_selected.length}',
                        'Selected drafts: ${_selected.length}'))
                : localizeUploaderMessage(context, 'ฉบับร่างในเครื่อง'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            if (_entries.isNotEmpty)
              TextButton(
                key: ValueKey(_selecting
                    ? 'publish-drafts-select-all'
                    : 'publish-drafts-select'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: _deleting
                    ? null
                    : (_selecting ? _toggleAll : () => _startSelecting()),
                // Large text shrinks the label instead of pushing the
                // title off a narrow app bar.
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 132),
                  child: PostDeeOneLine(
                    child: Text(_selecting
                        ? (_allSelected
                            ? uploaderText(context, 'ล้างที่เลือก', 'Select none')
                            : uploaderText(
                                context, 'เลือกทั้งหมด', 'Select all'))
                        : uploaderText(context, 'เลือก', 'Select')),
                  ),
                ),
              ),
            const SizedBox(width: AppTheme.spaceXs),
          ],
        ),
        body: SafeArea(
          top: false,
          child: CustomScrollView(
            key: const ValueKey('publish-drafts-scroll'),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    _entries.isEmpty
                        ? uploaderText(
                            context,
                            'เก็บในเครื่องนี้เท่านั้น · ยังไม่ใช้เครดิตโพสต์',
                            'Kept on this phone only · No post credits used')
                        : uploaderText(
                            context,
                            'เก็บในเครื่องนี้เท่านั้น · ยังไม่ใช้เครดิตโพสต์ · ใช้พื้นที่ประมาณ $storage',
                            'Kept on this phone only · No post credits used · About $storage of storage'),
                    key: const ValueKey('publish-drafts-storage'),
                    style: AppTheme.labelText
                        .copyWith(color: AppTheme.textSecondary),
                  ),
                ),
              ),
              if (_grid.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    key: const ValueKey('publish-drafts-empty'),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 48),
                    child: Column(
                      children: [
                        Icon(Icons.video_library_outlined,
                            size: 40, color: AppTheme.textMuted),
                        const SizedBox(height: AppTheme.spaceMd),
                        const UploaderText('ยังไม่มีฉบับร่าง',
                            textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  sliver: SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: _gridColumns,
                      mainAxisSpacing: _gridSpacing,
                      crossAxisSpacing: _gridSpacing,
                      childAspectRatio: 9 / 16,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final entry = _grid[index];
                        final id = _entryId(entry);
                        final leaving = _leavingIds.contains(id);
                        // Keyed by draft, so a tile keeps its cover while
                        // it moves to another cell.
                        return _DraftTileMotion(
                          key: ValueKey('publish-draft-motion-$id'),
                          leave: _leave,
                          leaving: leaving,
                          slide: _slide,
                          slideFrom: _slideFrom[id],
                          index: index,
                          child: _DraftTile(
                            entry: entry,
                            // A leaving tile keeps the look it was deleted in.
                            selecting: leaving || _selecting,
                            selected: leaving || _selected.contains(id),
                            savedLabel: draftSavedAtLabel(entry.updatedAt,
                                now: widget.now(),
                                thai: thai,
                                languageCode: languageCode),
                            thumbnail: (widget.thumbnailBuilder ??
                                _defaultThumbnail)(context, entry),
                            onTap: () =>
                                _selecting ? _toggle(entry) : _open(entry),
                            onLongPress: () => _selecting
                                ? _toggle(entry)
                                : _startSelecting(entry),
                          ),
                        );
                      },
                      childCount: _grid.length,
                      findChildIndexCallback: (key) {
                        if (key is! ValueKey<String>) return null;
                        const prefix = 'publish-draft-motion-';
                        if (!key.value.startsWith(prefix)) return null;
                        final id = key.value.substring(prefix.length);
                        final index =
                            _grid.indexWhere((entry) => _entryId(entry) == id);
                        return index < 0 ? null : index;
                      },
                    ),
                  ),
                ),
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
                sliver: SliverToBoxAdapter(child: DraftStorageDisclosure()),
              ),
            ],
          ),
        ),
        bottomNavigationBar: _selecting
            ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: PostDeePressFeedback(
                    child: TextButton.icon(
                      key: const ValueKey('publish-drafts-delete-selected'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        foregroundColor: AppTheme.danger,
                        textStyle: AppTheme.uiFont(
                            fontSize: AppTheme.fontBody,
                            fontWeight: FontWeight.w600),
                      ),
                      onPressed: _selected.isEmpty || _deleting
                          ? null
                          : _deleteSelected,
                      icon: _deleting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.delete_outline),
                      label: Text(uploaderText(context,
                          'ลบ (${_selected.length})', 'Delete (${_selected.length})')),
                    ),
                  ),
                ),
              )
            : null,
      ),
    );
  }

  Widget _defaultThumbnail(
      BuildContext context, ClipGroupDraftListEntry entry) {
    final draft = entry.primaryDraft;
    final coverPath = draft.cover?.imagePath ?? '';
    final placeholder = _DraftPlaceholder(isGroup: entry.isGroup);
    if (coverPath.isNotEmpty) {
      return Image.file(
        File(coverPath),
        key: ValueKey('publish-draft-cover-${draft.id}'),
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => placeholder,
      );
    }
    // Without a cover, the clip's still kept on the phone stands in. When
    // stills are off (tests, or before the app enables them) show the icon
    // instead of opening a video player for every tile.
    if (draft.videoPath.isEmpty || !PostThumbnailStore.instance.isEnabled) {
      return placeholder;
    }
    return HomeDraftThumbnail(
      key: ValueKey('publish-draft-still-${draft.id}/${draft.videoPath}'),
      videoPath: draft.videoPath,
    );
  }
}

/// Paints one grid tile leaving or moving. A [leaving] tile fades and
/// shrinks a little with [leave] and takes no taps; a tile with [slideFrom]
/// starts drawn over that cell and slides into its own [index] with
/// [slide]. Only the painting moves, never the grid's layout, and at rest
/// it adds no layer.
class _DraftTileMotion extends StatelessWidget {
  const _DraftTileMotion({
    super.key,
    required this.leave,
    required this.leaving,
    required this.slide,
    required this.slideFrom,
    required this.index,
    required this.child,
  });

  final Animation<double> leave;
  final bool leaving;
  final Animation<double> slide;
  final int? slideFrom;
  final int index;
  final Widget child;

  static const _shrink = .08;

  Offset _cellOffset(int from, Size size, TextDirection direction) {
    final columns = (from % _gridColumns) - (index % _gridColumns);
    final rows = (from ~/ _gridColumns) - (index ~/ _gridColumns);
    final dx = columns * (size.width + _gridSpacing);
    return Offset(direction == TextDirection.rtl ? -dx : dx,
        rows * (size.height + _gridSpacing));
  }

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        animation: Listenable.merge([leave, slide]),
        child: IgnorePointer(
          ignoring: leaving,
          child: ExcludeSemantics(excluding: leaving, child: child),
        ),
        builder: (context, child) {
          final out =
              leaving ? PostDeeMotion.exit.transform(leave.value) : 0.0;
          final from = slideFrom;
          final offset = from == null
              ? Offset.zero
              : _cellOffset(from, constraints.biggest, direction) *
                  (1 - PostDeeMotion.enter.transform(slide.value));
          return Transform.translate(
            offset: offset,
            child: Transform.scale(
              scale: 1 - _shrink * out,
              child: PostDeeFade(opacity: 1 - out, child: child),
            ),
          );
        },
      ),
    );
  }
}

class _DraftPlaceholder extends StatelessWidget {
  const _DraftPlaceholder({required this.isGroup});

  final bool isGroup;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: AppTheme.glassDeep,
        child: Center(
          child: Icon(
            isGroup ? Icons.video_library_outlined : Icons.video_file_outlined,
            size: 28,
            color: AppTheme.textMuted,
          ),
        ),
      );
}

class _DraftTile extends StatelessWidget {
  const _DraftTile({
    required this.entry,
    required this.selecting,
    required this.selected,
    required this.savedLabel,
    required this.thumbnail,
    required this.onTap,
    required this.onLongPress,
  });

  final ClipGroupDraftListEntry entry;
  final bool selecting;
  final bool selected;
  final String savedLabel;
  final Widget thumbnail;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final draft = entry.primaryDraft;
    final title = entry.hasCaptionTitle ? entry.displayTitle : savedLabel;
    final kind = entry.isGroup
        ? uploaderText(context, 'ชุดคลิป ${entry.clipCount} คลิป',
            'Clip set, ${entry.clipCount} clips')
        : uploaderText(context, 'ฉบับร่าง', 'Draft');
    const chipColor = Color(0x99000000);
    final chipStyle = AppTheme.uiFont(
        fontSize: AppTheme.fontMicro,
        fontWeight: FontWeight.w600,
        color: Colors.white);
    return Semantics(
      key: ValueKey('publish-draft-${draft.id}'),
      button: true,
      selected: selecting ? selected : null,
      label: '$title, $kind, $savedLabel',
      excludeSemantics: true,
      onTap: onTap,
      onLongPress: onLongPress,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          child: Stack(
            fit: StackFit.expand,
            children: [
              KeyedSubtree(
                key: ValueKey('publish-draft-tile-${draft.id}'),
                child: thumbnail,
              ),
              if (selecting && selected)
                ColoredBox(color: AppTheme.accent.withValues(alpha: 0.18)),
              Positioned(
                left: 6,
                bottom: 6,
                right: 6,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: chipColor,
                      borderRadius: BorderRadius.circular(AppTheme.pillRadius),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      child: Text(savedLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: chipStyle),
                    ),
                  ),
                ),
              ),
              if (entry.isGroup)
                Positioned(
                  left: 6,
                  top: 6,
                  child: DecoratedBox(
                    key: ValueKey('publish-draft-group-${draft.id}'),
                    decoration: BoxDecoration(
                      color: chipColor,
                      borderRadius: BorderRadius.circular(AppTheme.pillRadius),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.video_library_outlined,
                            size: 12, color: Colors.white),
                        const SizedBox(width: 3),
                        Text('${entry.clipCount}', style: chipStyle),
                      ]),
                    ),
                  ),
                ),
              if (selecting)
                Positioned(
                  right: 6,
                  top: 6,
                  child: _SelectMark(
                    key: ValueKey('publish-draft-check-${draft.id}'),
                    selected: selected,
                  ),
                ),
              if (selecting && selected)
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: AppTheme.accent, width: 3),
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectMark extends StatelessWidget {
  const _SelectMark({super.key, required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? AppTheme.accent : const Color(0x33000000),
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: selected
            ? const Icon(Icons.check, size: 16, color: Colors.white)
            : null,
      );
}
