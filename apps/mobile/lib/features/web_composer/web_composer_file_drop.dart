// Only web builds compile the browser listener; Android and iOS get the
// stub, which listens to nothing.
export 'web_composer_file_drop_stub.dart'
    if (dart.library.js_interop) 'web_composer_file_drop_web.dart';
export 'web_composer_file_drop_types.dart';
