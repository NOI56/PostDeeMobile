import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:postdee_mobile/core/platform/system_photo_picker.dart';

void main() {
  test('Android opens its own photo picker, not a gallery app', () {
    final android = ImagePickerAndroid();
    // The plugin default lets the phone choose an app such as Google Photos.
    expect(android.useAndroidPhotoPicker, isFalse);

    useSystemPhotoPicker(android);

    expect(android.useAndroidPhotoPicker, isTrue);
  });

  test('uses the registered image picker when none is given', () {
    final previous = ImagePickerPlatform.instance;
    addTearDown(() => ImagePickerPlatform.instance = previous);
    final android = ImagePickerAndroid();
    ImagePickerPlatform.instance = android;

    useSystemPhotoPicker();

    expect(android.useAndroidPhotoPicker, isTrue);
  });

  test('leaves other platforms unchanged', () {
    expect(() => useSystemPhotoPicker(_OtherImagePicker()), returnsNormally);
  });
}

class _OtherImagePicker extends ImagePickerPlatform {}
