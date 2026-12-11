import '../platforms/social_platform.dart';
import 'clip_group_draft.dart';
import 'clip_group_part_numbers.dart';

/// The order a split set's parts are listed in (owner request 2026-12-11).
///
/// A set saves its parts in source order (by start, then end), so the
/// channels' parts used to interleave on the review: TikTok 1/3, Instagram
/// 1/2, TikTok 2/3 and so on, with the whole clip somewhere in between. Lists
/// now show:
///
/// 1. clips a channel gets whole ("คลิปเต็ม") first, by channel;
/// 2. then each channel's parts together, part 1 first, channels in the
///    app's order: TikTok 1/3, 2/3, 3/3, then Instagram 1/2, 2/2.
///
/// A part several channels share is listed once, with the first of them.
/// Only lists change: the saved set keeps its order and parts are still sent
/// in source order, so every channel still gets part 1 before part 2.
List<ClipGroupItem> clipGroupDisplayOrder(
    ClipGroupDraft group, Iterable<ClipGroupItem> items) {
  final keyed = [
    for (final (position, item) in items.indexed)
      (_ClipGroupDisplayKey.of(group, item, position), item),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final entry in keyed) entry.$2];
}

class _ClipGroupDisplayKey implements Comparable<_ClipGroupDisplayKey> {
  _ClipGroupDisplayKey(
      this.whole, this.channel, this.start, this.end, this.position);

  factory _ClipGroupDisplayKey.of(
      ClipGroupDraft group, ClipGroupItem item, int position) {
    // The channels the part is still posted to; a part whose channels were
    // all turned off sorts by the channels it was made for.
    final effective = group.effectivePlatformApiValues(item);
    final channels = effective.isEmpty ? item.platformApiValues : effective;
    final numbered = channels
        .where((channel) => clipGroupPartNumber(group, item, channel) != null)
        .toList();
    final whole = numbered.isEmpty;
    return _ClipGroupDisplayKey(
        whole,
        _firstChannel(whole ? channels : numbered),
        item.sourceStartSeconds,
        item.sourceEndSeconds,
        position);
  }

  final bool whole;
  final int channel;
  final double start;
  final double end;
  final int position;

  static int _firstChannel(Iterable<String> apiValues) {
    var first = SocialPlatform.values.length;
    for (final apiValue in apiValues) {
      final rank = SocialPlatform.values
          .indexWhere((platform) => platform.apiValue == apiValue);
      if (rank >= 0 && rank < first) first = rank;
    }
    return first;
  }

  @override
  int compareTo(_ClipGroupDisplayKey other) {
    if (whole != other.whole) return whole ? -1 : 1;
    for (final order in [
      channel.compareTo(other.channel),
      start.compareTo(other.start),
      end.compareTo(other.end),
    ]) {
      if (order != 0) return order;
    }
    return position.compareTo(other.position);
  }
}
