import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

/// Makes Android open its own photo picker for clips and pictures.
///
/// By default the image_picker plugin asks the phone for "any app that picks a
/// video", so each phone chooses for itself: Google Photos on a Pixel, the
/// maker's gallery on Samsung or Xiaomi, sometimes an app chooser. Google
/// Photos mixes clips on the phone with clips kept only online, which must
/// download in full before the app gets them. The system photo picker looks
/// the same on every phone, opens on the phone's own photos and clips, and
/// needs no photo permission. On Android 10 and older, Google Play services
/// supplies the same picker (see the ModuleDependencies entry in
/// AndroidManifest.xml); without it the phone shows its file browser. iOS
/// already uses its system picker.
void useSystemPhotoPicker([ImagePickerPlatform? platform]) {
  final implementation = platform ?? ImagePickerPlatform.instance;
  if (implementation is ImagePickerAndroid) {
    implementation.useAndroidPhotoPicker = true;
  }
}
