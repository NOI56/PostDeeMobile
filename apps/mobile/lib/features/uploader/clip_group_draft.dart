import 'clip_group_caption_context.dart';
import 'clip_part_openings.dart';

const _keepClipGroupValue = Object();
final _clipGroupIdPattern = RegExp(r'^[A-Za-z0-9_-]{1,80}$');

bool isValidClipGroupId(String? value) =>
    value != null && _clipGroupIdPattern.hasMatch(value);

enum ClipGroupDeliveryMode { immediate, scheduled }

class ClipGroupItem {
  ClipGroupItem({
    required this.draftId,
    required this.index,
    required this.sourceStartSeconds,
    required this.sourceEndSeconds,
    required Set<String> platformApiValues,
    this.usesSharedCaption = true,
    this.scheduledAt,
    this.acceptedPostId,
    this.acceptedPostStatus,
    this.acceptedScheduledAt,
  }) : platformApiValues = Set.unmodifiable(platformApiValues);

  final String draftId;
  final int index;
  final double sourceStartSeconds;
  final double sourceEndSeconds;

  /// Immutable split destinations. Member editing may change their settings,
  /// but not silently change the planned set of channels or source interval.
  final Set<String> platformApiValues;
  final bool usesSharedCaption;

  /// Remembered independent choice, retained when the group switches to Now.
  final DateTime? scheduledAt;

  /// Durable acknowledgement, written before a submitted child is deleted.
  final String? acceptedPostId;
  final String? acceptedPostStatus;
  final DateTime? acceptedScheduledAt;
  bool get isAccepted => acceptedPostId != null;
  double get durationSeconds => sourceEndSeconds - sourceStartSeconds;

  ClipGroupItem copyWith({
    bool? usesSharedCaption,
    Object? scheduledAt = _keepClipGroupValue,
    Object? acceptedPostId = _keepClipGroupValue,
    Object? acceptedPostStatus = _keepClipGroupValue,
    Object? acceptedScheduledAt = _keepClipGroupValue,
  }) =>
      ClipGroupItem(
        draftId: draftId,
        index: index,
        sourceStartSeconds: sourceStartSeconds,
        sourceEndSeconds: sourceEndSeconds,
        platformApiValues: platformApiValues,
        usesSharedCaption: usesSharedCaption ?? this.usesSharedCaption,
        scheduledAt: identical(scheduledAt, _keepClipGroupValue)
            ? this.scheduledAt
            : scheduledAt as DateTime?,
        acceptedPostId: identical(acceptedPostId, _keepClipGroupValue)
            ? this.acceptedPostId
            : acceptedPostId as String?,
        acceptedPostStatus: identical(acceptedPostStatus, _keepClipGroupValue)
            ? this.acceptedPostStatus
            : acceptedPostStatus as String?,
        acceptedScheduledAt: identical(acceptedScheduledAt, _keepClipGroupValue)
            ? this.acceptedScheduledAt
            : acceptedScheduledAt as DateTime?,
      );

  Map<String, Object?> toJson() => {
        'draftId': draftId,
        'index': index,
        'sourceStartSeconds': sourceStartSeconds,
        'sourceEndSeconds': sourceEndSeconds,
        'platformApiValues': platformApiValues.toList()..sort(),
        'usesSharedCaption': usesSharedCaption,
        'scheduledAt': scheduledAt?.toUtc().toIso8601String(),
        'acceptedPostId': acceptedPostId,
        'acceptedPostStatus': acceptedPostStatus,
        'acceptedScheduledAt': acceptedScheduledAt?.toUtc().toIso8601String(),
      };

  factory ClipGroupItem.fromJson(Map<String, dynamic> json) {
    final platforms = json['platformApiValues'];
    if (json['draftId'] is! String ||
        json['index'] is! int ||
        json['sourceStartSeconds'] is! num ||
        json['sourceEndSeconds'] is! num ||
        platforms is! List ||
        platforms.any((value) => value is! String) ||
        json['usesSharedCaption'] is! bool ||
        (json['acceptedPostId'] != null && json['acceptedPostId'] is! String) ||
        (json['acceptedPostStatus'] != null &&
            json['acceptedPostStatus'] is! String)) {
      throw const FormatException('Invalid clip group item');
    }
    return ClipGroupItem(
      draftId: json['draftId'] as String,
      index: json['index'] as int,
      sourceStartSeconds: (json['sourceStartSeconds'] as num).toDouble(),
      sourceEndSeconds: (json['sourceEndSeconds'] as num).toDouble(),
      platformApiValues: platforms.cast<String>().toSet(),
      usesSharedCaption: json['usesSharedCaption'] as bool,
      scheduledAt: _optionalDate(json['scheduledAt']),
      acceptedPostId: json['acceptedPostId'] as String?,
      acceptedPostStatus: json['acceptedPostStatus'] as String?,
      acceptedScheduledAt: _optionalDate(json['acceptedScheduledAt']),
    );
  }
}

class ClipGroupDraft {
  ClipGroupDraft({
    required this.id,
    required this.ownerUserId,
    required this.sourceDraftId,
    required this.title,
    required this.sharedCaption,
    required this.deliveryMode,
    required List<ClipGroupItem> items,
    required this.createdAt,
    required this.updatedAt,
    this.revision = 0,
    this.captionContext,
    Set<String>? selectedPlatformApiValues,
    this.accountSet,
    this.numberPartsInCaptions = true,
    Map<String, ClipPartOpening> partOpenings = const {},
  })  : items = List.unmodifiable(items),
        partOpenings = Map.unmodifiable(partOpenings),
        _selectedPlatformApiValues = selectedPlatformApiValues == null
            ? null
            : Set.unmodifiable(selectedPlatformApiValues);

  final String id;
  final String ownerUserId;
  final String sourceDraftId;
  final String title;
  final String sharedCaption;
  final ClipGroupDeliveryMode deliveryMode;
  final List<ClipGroupItem> items;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int revision;
  final ClipGroupCaptionContext? captionContext;
  final Set<String>? _selectedPlatformApiValues;

  /// The account set ("บัญชี N") every part goes to. Null on sets saved
  /// before it was remembered, which post through the composer's choice.
  /// Android does not install an older build over this one without wiping
  /// local drafts, so the version stays unchanged.
  final int? accountSet;

  /// Whether a part may have been sent with its part number, such as
  /// "(ตอน 1/3)", which builds from 2026-12-10 to 2026-12-11 added at send
  /// (see `clip_group_part_numbers.dart`). Sets saved before it existed
  /// read as on. This build adds no numbers and saves it off, unless a part
  /// may already have been sent; the receipt lookup reads it to find a part
  /// such a build sent.
  final bool numberPartsInCaptions;

  /// Each part's opening line by its draft id, written by AI with the set's
  /// caption (see `clip_part_openings.dart`). With separate captions a
  /// part's own text starts with "EP 2" and its line. Sets saved before it
  /// existed have none; an older build ignores the saved lines.
  final Map<String, ClipPartOpening> partOpenings;

  /// [item]'s opening line, or null when it has none or the line was
  /// written for another time range.
  String? partOpeningFor(ClipGroupItem item) {
    final opening = partOpenings[item.draftId];
    if (opening == null || !opening.fits(item)) return null;
    final text = normalizeClipPartOpening(opening.text);
    return text.isEmpty ? null : text;
  }

  /// Media destinations prepared by the split plan never change. The user's
  /// current selection is a subset, so deselecting a channel preserves files.
  Set<String> get preparedPlatformApiValues =>
      Set.unmodifiable(items.expand((item) => item.platformApiValues));
  Set<String> get selectedPlatformApiValues =>
      _selectedPlatformApiValues ?? preparedPlatformApiValues;
  Set<String> get selectedPlatforms => selectedPlatformApiValues;
  Set<String> effectivePlatformApiValues(ClipGroupItem item) =>
      Set.unmodifiable(item.platformApiValues.intersection(selectedPlatforms));
  Set<String> platformsFor(ClipGroupItem item) =>
      effectivePlatformApiValues(item);
  List<ClipGroupItem> get activeItems =>
      List.unmodifiable(items.where((item) => platformsFor(item).isNotEmpty));
  int get remainingPostUnits =>
      activeItems.where((item) => !item.isAccepted).fold(
          0, (total, item) => total + effectivePlatformApiValues(item).length);
  bool get isComplete =>
      activeItems.isNotEmpty && activeItems.every((item) => item.isAccepted);
  bool get _hasRestrictedSelection =>
      selectedPlatforms.length != preparedPlatformApiValues.length ||
      !selectedPlatforms.containsAll(preparedPlatformApiValues);

  /// The `updatedAt` a save made at [now] records, in UTC: never before this
  /// set's own [updatedAt]. A phone clock set back would otherwise put it
  /// before [createdAt], which [validateClipGroupDraft] refuses, and move
  /// the set down the newest-first lists.
  DateTime savedAt(DateTime now) {
    final utc = now.toUtc();
    return utc.isBefore(updatedAt) ? updatedAt.toUtc() : utc;
  }

  ClipGroupDraft copyWith({
    String? title,
    String? sharedCaption,
    ClipGroupDeliveryMode? deliveryMode,
    List<ClipGroupItem>? items,
    DateTime? updatedAt,
    int? revision,
    Object? captionContext = _keepClipGroupValue,
    Set<String>? selectedPlatformApiValues,
    Object? accountSet = _keepClipGroupValue,
    bool? numberPartsInCaptions,
    Map<String, ClipPartOpening>? partOpenings,
  }) =>
      ClipGroupDraft(
        id: id,
        ownerUserId: ownerUserId,
        sourceDraftId: sourceDraftId,
        title: title ?? this.title,
        sharedCaption: sharedCaption ?? this.sharedCaption,
        deliveryMode: deliveryMode ?? this.deliveryMode,
        items: items ?? this.items,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        revision: revision ?? this.revision,
        captionContext: identical(captionContext, _keepClipGroupValue)
            ? this.captionContext
            : captionContext as ClipGroupCaptionContext?,
        selectedPlatformApiValues:
            selectedPlatformApiValues ?? _selectedPlatformApiValues,
        accountSet: identical(accountSet, _keepClipGroupValue)
            ? this.accountSet
            : accountSet as int?,
        numberPartsInCaptions:
            numberPartsInCaptions ?? this.numberPartsInCaptions,
        partOpenings: partOpenings ?? this.partOpenings,
      );

  Map<String, Object?> toJson() => {
        // Older builds must not silently ignore a restricted selection and
        // submit every prepared destination. Version one remains readable.
        'version': _hasRestrictedSelection ? 2 : 1,
        'id': id,
        'ownerUserId': ownerUserId,
        'sourceDraftId': sourceDraftId,
        'title': title,
        'sharedCaption': sharedCaption,
        if (captionContext != null) 'captionContext': captionContext!.toJson(),
        if (_hasRestrictedSelection)
          'selectedPlatformApiValues': selectedPlatformApiValues.toList()
            ..sort(),
        'deliveryMode': deliveryMode.name,
        if (accountSet != null) 'accountSet': accountSet,
        if (!numberPartsInCaptions) 'numberPartsInCaptions': false,
        if (partOpenings.isNotEmpty)
          'partOpenings': {
            for (final entry in partOpenings.entries)
              entry.key: entry.value.toJson()
          },
        'items': items.map((item) => item.toJson()).toList(),
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'revision': revision,
      };

  factory ClipGroupDraft.fromJson(Map<String, dynamic> json) {
    final mode = ClipGroupDeliveryMode.values
        .where((mode) => mode.name == json['deliveryMode'])
        .firstOrNull;
    final items = json['items'];
    final captionContext = json['captionContext'];
    final selected = json['selectedPlatformApiValues'];
    final accountSet = json['accountSet'];
    final numberParts = json['numberPartsInCaptions'];
    final openings = json['partOpenings'];
    if (!const {1, 2}.contains(json['version']) ||
        (json['version'] == 1 && selected != null) ||
        (json['version'] == 2 &&
            (selected is! List ||
                selected.any((value) => value is! String) ||
                selected.length != selected.toSet().length)) ||
        json['id'] is! String ||
        json['ownerUserId'] is! String ||
        json['sourceDraftId'] is! String ||
        json['title'] is! String ||
        json['sharedCaption'] is! String ||
        json['revision'] is! int ||
        (accountSet != null && accountSet is! int) ||
        (numberParts != null && numberParts is! bool) ||
        (openings != null &&
            (openings is! Map<String, dynamic> || openings.length > 64)) ||
        (captionContext != null && captionContext is! Map<String, dynamic>) ||
        mode == null ||
        items is! List ||
        items.length > 64 ||
        items.any((item) => item is! Map<String, dynamic>)) {
      throw const FormatException('Invalid clip group');
    }
    final group = ClipGroupDraft(
      id: json['id'] as String,
      ownerUserId: json['ownerUserId'] as String,
      sourceDraftId: json['sourceDraftId'] as String,
      title: json['title'] as String,
      sharedCaption: json['sharedCaption'] as String,
      deliveryMode: mode,
      items: items
          .map((item) => ClipGroupItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      createdAt: _requiredDate(json['createdAt']),
      updatedAt: _requiredDate(json['updatedAt']),
      revision: json['revision'] as int,
      captionContext: captionContext == null
          ? null
          : ClipGroupCaptionContext.fromJson(
              captionContext as Map<String, dynamic>),
      selectedPlatformApiValues:
          selected == null ? null : (selected as List).cast<String>().toSet(),
      accountSet: accountSet as int?,
      numberPartsInCaptions: numberParts as bool? ?? true,
      partOpenings: {
        if (openings is Map<String, dynamic>)
          for (final entry in openings.entries)
            entry.key: ClipPartOpening.fromJson(entry.value),
      },
    );
    validateClipGroupDraft(group);
    return group;
  }
}

void validateClipGroupDraft(ClipGroupDraft group) {
  if (!isValidClipGroupId(group.id) ||
      !isValidClipGroupId(group.sourceDraftId) ||
      group.ownerUserId.trim().isEmpty ||
      group.ownerUserId.length > 256 ||
      group.title.trim().isEmpty ||
      group.title.length > 1024 ||
      group.sharedCaption.length > 100000 ||
      group.items.isEmpty ||
      group.items.length > 64 ||
      group.revision < 0 ||
      (group.accountSet != null && group.accountSet! < 1) ||
      !group.preparedPlatformApiValues
          .containsAll(group.selectedPlatformApiValues) ||
      group.createdAt.isAfter(group.updatedAt)) {
    throw const FormatException('Invalid clip group');
  }
  final ids = <String>{};
  if (group.captionContext != null) {
    validateClipGroupCaptionContext(group.captionContext!);
  }
  final posts = <String>{};
  const platforms = {
    'TIKTOK',
    'YOUTUBE_SHORTS',
    'INSTAGRAM_REELS',
    'FACEBOOK_REELS',
    'THREADS',
    // Reminder kinds (2026-12-17): a set may go to reminder channels only.
    'INSTAGRAM_PERSONAL',
    'FACEBOOK_PROFILE',
    'FACEBOOK_GROUP',
  };
  for (var i = 0; i < group.items.length; i++) {
    final item = group.items[i];
    if (!isValidClipGroupId(item.draftId) ||
        item.draftId == group.sourceDraftId ||
        !ids.add(item.draftId) ||
        item.index != i ||
        !item.sourceStartSeconds.isFinite ||
        !item.sourceEndSeconds.isFinite ||
        item.sourceStartSeconds < 0 ||
        item.sourceEndSeconds <= item.sourceStartSeconds ||
        item.platformApiValues.isEmpty ||
        !platforms.containsAll(item.platformApiValues) ||
        (item.isAccepted && group.platformsFor(item).isEmpty) ||
        (item.acceptedPostId != null &&
            (item.acceptedPostId!.trim().isEmpty ||
                item.acceptedPostId!.length > 256 ||
                !posts.add(item.acceptedPostId!))) ||
        (item.acceptedPostStatus != null &&
            !RegExp(r'^[A-Z_]{1,40}$').hasMatch(item.acceptedPostStatus!)) ||
        (item.acceptedPostId == null &&
            (item.acceptedPostStatus != null ||
                item.acceptedScheduledAt != null))) {
      throw const FormatException('Invalid clip group item');
    }
  }
}

DateTime _requiredDate(Object? value) {
  if (value is! String) throw const FormatException('Invalid clip group date');
  return DateTime.parse(value);
}

DateTime? _optionalDate(Object? value) =>
    value == null ? null : _requiredDate(value);
