// Only web builds import package:http's browser client; Android and iOS get
// the stub, which is never called there.
export 'browser_http_client_factory_stub.dart'
    if (dart.library.js_interop) 'browser_http_client_factory_web.dart';
