import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../link_in_bio/link_in_bio_image_picker.dart';
import '../link_in_bio/link_in_bio_logo_crop.dart';

/// Picks a profile picture and returns it as a PNG, or null when the member
/// backs out. Throws [FormatException] with a Thai message for a picture
/// that cannot be used.
typedef ProfilePhotoPicker = Future<Uint8List?> Function(BuildContext context);

/// The phone's photo picker, then the same circle crop the store link uses
/// for its logo, worded for a profile picture.
Future<Uint8List?> pickProfilePhoto(BuildContext context) async {
  final picked = await pickLinkInBioImage();
  if (picked == null || !context.mounted) return null;
  return showDialog<Uint8List>(
    context: context,
    builder: (_) =>
        LinkInBioLogoCropDialog(bytes: picked, profilePicture: true),
  );
}
