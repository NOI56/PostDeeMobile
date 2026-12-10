/// The create-post wizard's four steps.
///
/// A step's number is its identity, not its place: keys, tests and the code
/// that names one step (`uploader-progress-2` is always the channels step)
/// keep the same number whatever order the steps are walked in.
abstract final class UploaderStep {
  static const clip = 0;
  static const caption = 1;
  static const channels = 2;
  static const review = 3;
}

/// The order the seller walks the steps. Channels come first so the clip
/// step can speak about exactly the channels chosen (owner decision
/// 2026-12-06). Every "next", "back", "earlier" and "later" in the wizard
/// comes from here, never from arithmetic on a step's number.
abstract final class UploaderStepOrder {
  static const order = [
    UploaderStep.channels,
    UploaderStep.clip,
    UploaderStep.caption,
    UploaderStep.review,
  ];

  static int get first => order.first;

  /// [step]'s place in the order, from 0. The header shows it plus one.
  static int position(int step) {
    final index = order.indexOf(step);
    if (index < 0) {
      throw ArgumentError.value(step, 'step', 'Not a create-post step');
    }
    return index;
  }

  /// The step after [step], or null after the last one.
  static int? next(int step) {
    final index = position(step) + 1;
    return index < order.length ? order[index] : null;
  }

  /// The step before [step], or null on the first one.
  static int? previous(int step) {
    final index = position(step) - 1;
    return index >= 0 ? order[index] : null;
  }

  /// Whether [step] comes before [other] in the order.
  static bool isBefore(int step, int other) =>
      position(step) < position(other);

  /// Whether [step] comes after [other] in the order.
  static bool isAfter(int step, int other) => position(step) > position(other);

  /// Whether leaving the channels step for a later one, through the header
  /// as well as Next, must pass the channels step's check (owner decision
  /// 2026-12-10: the channels cannot be skipped).
  static bool get channelsCannotBeSkipped {
    var skippable = false;
    assert(() {
      skippable = debugUploaderChannelsSkippable;
      return true;
    }());
    return !skippable;
  }
}

/// Test-only: lets the header leave the channels step without its check, as
/// before 2026-12-10, so tests about the later steps need not choose a
/// channel first. Release builds ignore it.
bool debugUploaderChannelsSkippable = false;
