import 'dart:io';

/// A browser-backed [HttpClient]; only web builds have one. Native builds use
/// `dart:io`'s own client, so reaching this is a programming error.
HttpClient createBrowserHttpClient() =>
    throw UnsupportedError('A browser HTTP client exists only on the web');
