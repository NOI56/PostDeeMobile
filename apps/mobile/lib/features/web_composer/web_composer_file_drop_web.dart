import 'dart:async';
import 'dart:js_interop';

import 'package:cross_file/cross_file.dart';

import 'web_composer_file_drop_types.dart';

/// Listens on the browser window for files dragged onto the page.
///
/// Flutter draws the page on a canvas, so the HTML drag events of the window
/// are the only way to see a file from the computer. A drag with files is
/// always swallowed while this listens (the browser would otherwise leave the
/// app to open the file and lose the form); [accepts] only decides whether
/// the drop is used. The files become [XFile]s exactly as the file chooser
/// makes them: a `blob:` URL plus the name, type, size and date, so the bytes
/// stay in the browser until an upload reads them.
WebComposerFileDropSubscription listenForWebComposerFileDrops({
  required bool Function() accepts,
  required void Function(bool dragging) onDragging,
  required void Function(List<XFile> files) onDrop,
}) =>
    _WindowFileDrops(accepts: accepts, onDragging: onDragging, onDrop: onDrop)
      .._listen();

class _WindowFileDrops implements WebComposerFileDropSubscription {
  _WindowFileDrops({
    required this.accepts,
    required this.onDragging,
    required this.onDrop,
  });

  final bool Function() accepts;
  final void Function(bool dragging) onDragging;
  final void Function(List<XFile> files) onDrop;

  late final JSFunction _over = _handleOver.toJS;
  late final JSFunction _leave = _handleLeave.toJS;
  late final JSFunction _drop = _handleDrop.toJS;
  final _window = globalContext as _EventTarget;
  Timer? _leaveTimer;
  bool _dragging = false;
  bool _cancelled = false;

  void _listen() {
    _window
      ..addEventListener('dragenter', _over)
      ..addEventListener('dragover', _over)
      ..addEventListener('dragleave', _leave)
      ..addEventListener('drop', _drop);
  }

  @override
  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _leaveTimer?.cancel();
    _window
      ..removeEventListener('dragenter', _over)
      ..removeEventListener('dragover', _over)
      ..removeEventListener('dragleave', _leave)
      ..removeEventListener('drop', _drop);
  }

  void _setDragging(bool value) {
    if (_cancelled || value == _dragging) return;
    _dragging = value;
    onDragging(value);
  }

  void _handleOver(JSObject raw) {
    final event = raw as _DragEvent;
    final transfer = event.dataTransfer;
    if (transfer == null || !_carriesFiles(transfer)) return;
    event.preventDefault();
    final accepted = accepts();
    transfer.dropEffect = accepted ? 'copy' : 'none';
    // dragleave fires between the page's own elements too; the next
    // dragover cancels the pending clear, so only leaving the window or
    // cancelling the drag clears it.
    _leaveTimer?.cancel();
    _setDragging(accepted);
  }

  void _handleLeave(JSObject raw) {
    _leaveTimer?.cancel();
    _leaveTimer =
        Timer(const Duration(milliseconds: 150), () => _setDragging(false));
  }

  void _handleDrop(JSObject raw) {
    final event = raw as _DragEvent;
    final transfer = event.dataTransfer;
    if (transfer == null || !_carriesFiles(transfer)) return;
    event.preventDefault();
    _leaveTimer?.cancel();
    _setDragging(false);
    if (!accepts()) return;
    final list = transfer.files;
    final files = <XFile>[];
    for (var i = 0; i < list.length; i++) {
      final file = list.item(i);
      if (file == null) continue;
      final type = file.type.trim();
      files.add(XFile(
        _Url.createObjectURL(file),
        name: file.name,
        mimeType: type.isEmpty ? null : type,
        length: file.size.toInt(),
        lastModified:
            DateTime.fromMillisecondsSinceEpoch(file.lastModified.toInt()),
      ));
    }
    if (files.isNotEmpty) onDrop(files);
  }

  /// A drag from the computer lists "Files" among its types; dragged text
  /// or links do not.
  static bool _carriesFiles(_DataTransfer transfer) =>
      transfer.types.includes('Files');
}

extension type _EventTarget._(JSObject _) implements JSObject {
  external void addEventListener(String type, JSFunction listener);
  external void removeEventListener(String type, JSFunction listener);
}

extension type _DragEvent._(JSObject _) implements JSObject {
  external void preventDefault();
  external _DataTransfer? get dataTransfer;
}

extension type _DataTransfer._(JSObject _) implements JSObject {
  external _TypeList get types;
  external set dropEffect(String value);
  external _FileList get files;
}

/// The frozen array of type names every current browser returns.
extension type _TypeList._(JSObject _) implements JSObject {
  external bool includes(String value);
}

extension type _FileList._(JSObject _) implements JSObject {
  external int get length;
  external _File? item(int index);
}

extension type _File._(JSObject _) implements JSObject {
  external String get name;
  external String get type;
  external double get size;
  external double get lastModified;
}

@JS('URL')
extension type _Url._(JSObject _) implements JSObject {
  external static String createObjectURL(_File file);
}
