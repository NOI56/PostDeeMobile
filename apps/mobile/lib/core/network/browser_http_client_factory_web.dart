import 'dart:io';

import 'package:http/browser_client.dart';

import 'browser_http_client.dart';

/// A browser-backed [HttpClient], because `dart:io` cannot open connections
/// in a browser. Requests go through fetch without cookies.
HttpClient createBrowserHttpClient() => BrowserHttpClient(BrowserClient());
