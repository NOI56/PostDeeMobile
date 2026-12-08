import '../../core/network/postdee_api_client.dart';
import '../shared/post_send_groups.dart';

/// Calendar posts as the rows the seller sees: posts that one send created
/// as one post per channel and that go at the same time share one row, as on
/// Home and All posts (`post_send_groups.dart`).
class CalendarSendRows {
  CalendarSendRows(Iterable<CalendarPostResult> posts)
      : rows = groupPostsBySend(posts);

  final List<PostSendGroup<CalendarPostResult>> rows;

  /// One post per row, in order: the post itself, or one post that carries
  /// every channel of the posts sent together. Only for drawing and counting.
  late final List<CalendarPostResult> shown = [
    for (final row in rows) _shownPost(row),
  ];

  late final Map<String, PostSendGroup<CalendarPostResult>> _byShownId = {
    for (final row in rows) row.lead.id: row,
  };

  /// The row a [shown] post stands for; a post the rows do not know stands
  /// for itself.
  PostSendGroup<CalendarPostResult> rowOf(CalendarPostResult shown) =>
      _byShownId[shown.id] ?? PostSendGroup<CalendarPostResult>([shown]);

  static CalendarPostResult _shownPost(PostSendGroup<CalendarPostResult> row) {
    final display = row.display;
    return display is CalendarPostResult ? display : row.lead;
  }
}
