import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
// The view type belongs to the platform interface video_player uses.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../../core/monitoring/postdee_handled_problems.dart';

/// When the preview gave up on a clip.
enum PreviewProblemStage {
  /// The clip never opened, after the screen's own second try.
  open,

  /// The clip opened, then the player stopped with an error.
  playing,
}

/// Whether other video work on the phone had to stop before the clip opened.
enum PreviewVideoEngine {
  /// Nothing else was using the phone's video engine.
  none,

  /// Other work was stopped first and had finished stopping.
  free,

  /// Other work was still stopping when the clip opened anyway.
  busy,
}

/// The error report for a clip the preview could not show (owner report
/// 2026-12-18: an older Samsung showed "ยังเปิดคลิปไม่ได้" where a POCO
/// played the same clip). Only fixed technical labels: the phone's model and
/// Android version come with every crash report; the clip's path, name,
/// caption and the player's free text never do.
PostDeeHandledProblem previewOpenProblem({
  required PreviewProblemStage stage,
  required int attempts,
  required Object? error,
  required VideoViewType? view,
  required bool? hdr,
  required PreviewVideoEngine videoEngine,
  bool shownAsCopy = false,
}) =>
    PostDeeHandledProblem('preview_open_failed', {
      // The member still saw the clip, through a small copy of it.
      if (shownAsCopy) 'shown_as_copy': 'yes',
      'stage': stage.name,
      'attempts': '$attempts',
      'timed_out': error is TimeoutException ? 'yes' : 'no',
      'view': switch (view) {
        VideoViewType.textureView => 'texture',
        VideoViewType.platformView => 'platform',
        null => 'unknown',
      },
      'hdr': hdr == null ? 'unknown' : (hdr ? 'yes' : 'no'),
      'video_engine': videoEngine.name,
      ...previewPlayerErrorLabels(error),
    });

/// Whether the phone's player says the clip is beyond this phone: trying the
/// same clip again cannot help.
bool previewPlayerRefusesClip(Object? error) =>
    previewPlayerErrorLabels(error)['supported']?.startsWith('NO') ?? false;

/// The phone player's video codecs PostDee meets, by their short name.
const _videoCodecs = {
  'avc': 'h264',
  'hevc': 'hevc',
  'dolby-vision': 'dolby_vision',
  'av01': 'av1',
  'x-vnd.on2.vp9': 'vp9',
  'x-vnd.on2.vp8': 'vp8',
  'mp4v-es': 'mpeg4',
  '3gpp': 'h263',
};

/// What the phone says about the clip's picture ("format_supported").
const _supportAnswers = {
  'YES',
  'NO_EXCEEDS_CAPABILITIES',
  'NO_UNSUPPORTED_DRM',
  'NO_UNSUPPORTED_TYPE',
  'NO',
};

final _code = RegExp(r'^[A-Za-z0-9_\-]{1,40}$');
final _failedPart = RegExp(r'ExoPlaybackException: ([A-Za-z]{1,40}) ');
final _support = RegExp(r'format_supported=([A-Z_]{1,30})');
final _mime = RegExp(r'video/([a-z0-9.\-]{1,20})');
final _picture = RegExp(r'\[(\d{1,5}), (\d{1,5}), (-?\d{1,4}(?:\.\d+)?)');
final _bitDepth = RegExp(r'(\d{1,2})bit Luma');

/// Fixed labels read from the phone player's own description of [error]:
/// what failed (`error`, `part`), whether the phone says it supports the
/// clip's picture (`supported`), and the picture's codec, size, frame rate
/// and bit depth. Nothing else from that description is kept, and only
/// known values are: never a path, a file name or a track's language.
/// Other errors give only their kind, by a fixed name because store builds
/// obfuscate type names.
Map<String, String> previewPlayerErrorLabels(Object? error) {
  switch (error) {
    case null:
      return const {'error': 'unknown'};
    case TimeoutException():
      return const {'error': 'timeout'};
    case FileSystemException():
      return const {'error': 'file_system'};
    case StateError():
      return const {'error': 'state_error'};
    case PlatformException(:final code, :final message?):
      return {
        'error': _code.hasMatch(code) ? code : 'platform',
        ..._playerLabels(message),
      };
    case PlatformException(:final code):
      return {'error': _code.hasMatch(code) ? code : 'platform'};
    case String():
      return {'error': 'player', ..._playerLabels(error)};
    default:
      return const {'error': 'other'};
  }
}

Map<String, String> _playerLabels(String message) {
  final labels = <String, String>{};
  final part = _failedPart.firstMatch(message)?.group(1);
  if (part != null) labels['part'] = part;
  final support = _support.firstMatch(message)?.group(1);
  if (support != null && _supportAnswers.contains(support)) {
    labels['supported'] = support;
  }
  for (final match in _mime.allMatches(message)) {
    final codec = _videoCodecs[match.group(1)];
    if (codec != null) {
      labels['codec'] = codec;
      break;
    }
  }
  final picture = _picture.firstMatch(message);
  if (picture != null) {
    labels['size'] = '${picture.group(1)}x${picture.group(2)}';
    final fps = double.tryParse(picture.group(3)!);
    if (fps != null && fps > 0) labels['fps'] = '${fps.round()}';
  }
  final bits = _bitDepth.firstMatch(message)?.group(1);
  if (bits != null) labels['bit_depth'] = bits;
  return labels;
}
