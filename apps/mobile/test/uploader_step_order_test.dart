import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/uploader_step_order.dart';

void main() {
  test('the step identities never change', () {
    // Keys and tests name steps by these numbers.
    expect(UploaderStep.clip, 0);
    expect(UploaderStep.caption, 1);
    expect(UploaderStep.channels, 2);
    expect(UploaderStep.review, 3);
  });

  test('the seller walks channels, clip, caption, review', () {
    expect(UploaderStepOrder.order, [
      UploaderStep.channels,
      UploaderStep.clip,
      UploaderStep.caption,
      UploaderStep.review,
    ]);
    expect(UploaderStepOrder.first, UploaderStep.channels);
    expect(UploaderStepOrder.order.toSet(), {0, 1, 2, 3});
  });

  test('position is the place in the order', () {
    expect(UploaderStepOrder.position(UploaderStep.channels), 0);
    expect(UploaderStepOrder.position(UploaderStep.clip), 1);
    expect(UploaderStepOrder.position(UploaderStep.caption), 2);
    expect(UploaderStepOrder.position(UploaderStep.review), 3);
    expect(() => UploaderStepOrder.position(4), throwsArgumentError);
    expect(() => UploaderStepOrder.position(-1), throwsArgumentError);
  });

  test('next and previous follow the order and stop at its ends', () {
    expect(UploaderStepOrder.next(UploaderStep.channels), UploaderStep.clip);
    expect(UploaderStepOrder.next(UploaderStep.clip), UploaderStep.caption);
    expect(UploaderStepOrder.next(UploaderStep.caption), UploaderStep.review);
    expect(UploaderStepOrder.next(UploaderStep.review), isNull);

    expect(UploaderStepOrder.previous(UploaderStep.channels), isNull);
    expect(UploaderStepOrder.previous(UploaderStep.clip),
        UploaderStep.channels);
    expect(UploaderStepOrder.previous(UploaderStep.caption), UploaderStep.clip);
    expect(
        UploaderStepOrder.previous(UploaderStep.review), UploaderStep.caption);
  });

  test('before and after compare places, not numbers', () {
    expect(UploaderStepOrder.isBefore(UploaderStep.channels, UploaderStep.clip),
        isTrue);
    expect(UploaderStepOrder.isBefore(UploaderStep.clip, UploaderStep.caption),
        isTrue);
    expect(
        UploaderStepOrder.isBefore(UploaderStep.caption, UploaderStep.review),
        isTrue);
    expect(UploaderStepOrder.isBefore(UploaderStep.clip, UploaderStep.channels),
        isFalse);
    expect(UploaderStepOrder.isBefore(UploaderStep.clip, UploaderStep.clip),
        isFalse);

    expect(
        UploaderStepOrder.isAfter(UploaderStep.caption, UploaderStep.channels),
        isTrue);
    expect(UploaderStepOrder.isAfter(UploaderStep.review, UploaderStep.caption),
        isTrue);
    expect(
        UploaderStepOrder.isAfter(UploaderStep.channels, UploaderStep.caption),
        isFalse);
    expect(UploaderStepOrder.isAfter(UploaderStep.review, UploaderStep.review),
        isFalse);
  });
}
