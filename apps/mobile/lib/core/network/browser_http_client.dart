import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// A `dart:io` [HttpClient] backed by a `package:http` [http.Client].
///
/// In a browser `dart:io` only has stubs, so `HttpClient()` throws; this lets
/// `PostDeeApiClient` keep its `dart:io` request code and send through the
/// browser's fetch instead. Only the members that client uses are real; any
/// other member throws [UnsupportedError].
///
/// A browser sends the whole request body at once, so bodies are buffered
/// until [HttpClientRequest.close]. Cookies and other credentials are never
/// added: the API is authenticated by the Bearer header the caller sets.
class BrowserHttpClient implements HttpClient {
  BrowserHttpClient(this._client);

  final http.Client _client;
  final Set<_BrowserHttpClientRequest> _active = {};
  bool _closing = false;
  bool _innerClosed = false;

  // Accepted for HttpClient compatibility; the browser owns connections,
  // compression, redirects and the user agent. connectionTimeout is not used
  // as a deadline: on dart:io it bounds only the TCP connect, and callers keep
  // their own per-request deadline (an AI request may wait far longer than
  // the connect timeout for its answer).
  @override
  Duration? connectionTimeout;
  @override
  Duration idleTimeout = const Duration(seconds: 15);
  @override
  int? maxConnectionsPerHost;
  @override
  bool autoUncompress = true;
  @override
  String? userAgent;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) {
    if (_closing) throw StateError('Client is closed');
    final request = _BrowserHttpClientRequest(this, method.toUpperCase(), url);
    _active.add(request);
    return Future.value(request);
  }

  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);

  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);

  @override
  Future<HttpClientRequest> putUrl(Uri url) => openUrl('PUT', url);

  @override
  Future<HttpClientRequest> patchUrl(Uri url) => openUrl('PATCH', url);

  @override
  Future<HttpClientRequest> deleteUrl(Uri url) => openUrl('DELETE', url);

  @override
  Future<HttpClientRequest> headUrl(Uri url) => openUrl('HEAD', url);

  @override
  void close({bool force = false}) {
    _closing = true;
    if (force) {
      for (final request in _active.toList()) {
        request.abort(HttpException('Client is closed', uri: request.uri));
      }
      _closeInner();
    } else if (_active.isEmpty) {
      _closeInner();
    }
  }

  void _finished(_BrowserHttpClientRequest request) {
    _active.remove(request);
    if (_closing && _active.isEmpty) _closeInner();
  }

  void _closeInner() {
    if (_innerClosed) return;
    _innerClosed = true;
    _client.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError(
      'BrowserHttpClient does not support ${invocation.memberName}');
}

// Header names a browser refuses to let a page set
// (https://fetch.spec.whatwg.org/#forbidden-request-header). They are dropped
// silently so code written for dart:io keeps working unchanged.
const _forbiddenRequestHeaders = {
  'accept-charset',
  'accept-encoding',
  'access-control-request-headers',
  'access-control-request-method',
  'connection',
  'content-length',
  'cookie',
  'cookie2',
  'date',
  'dnt',
  'expect',
  'host',
  'keep-alive',
  'origin',
  'referer',
  'set-cookie',
  'te',
  'trailer',
  'transfer-encoding',
  'upgrade',
  'user-agent',
  'via',
};

bool _isForbiddenRequestHeader(String name) =>
    _forbiddenRequestHeaders.contains(name) ||
    name.startsWith('proxy-') ||
    name.startsWith('sec-');

class _BrowserHttpClientRequest implements HttpClientRequest {
  _BrowserHttpClientRequest(this._owner, this.method, this.uri)
      : headers = _BrowserHttpHeaders() {
    // Mirrors dart:io, where an aborted request that nobody awaits does not
    // surface as an uncaught error.
    _response.future.ignore();
  }

  final BrowserHttpClient _owner;
  @override
  final String method;
  @override
  final Uri uri;
  @override
  final _BrowserHttpHeaders headers;

  final _body = BytesBuilder(copy: false);
  final _response = Completer<HttpClientResponse>();
  final _abortTrigger = Completer<void>();
  bool _closed = false;
  bool _addingStream = false;
  bool _receivedHeaders = false;

  @override
  bool bufferOutput = true;
  @override
  bool followRedirects = true;
  @override
  int maxRedirects = 5;
  @override
  bool persistentConnection = true;

  @override
  int get contentLength => headers.contentLength;
  @override
  set contentLength(int value) => headers.contentLength = value;

  // Like dart:io: the charset of the content type, else ISO-8859-1.
  @override
  Encoding get encoding {
    final charset = headers.contentType?.charset;
    return (charset == null ? null : Encoding.getByName(charset)) ?? latin1;
  }

  @override
  set encoding(Encoding value) =>
      throw StateError('IOSink encoding is not mutable');

  void _checkWritable() {
    if (_closed) throw StateError('StreamSink is closed');
    if (_addingStream) throw StateError('StreamSink is bound to a stream');
  }

  @override
  void add(List<int> data) {
    _checkWritable();
    _body.add(data);
  }

  @override
  void write(Object? object) {
    final text = '$object';
    if (text.isEmpty) return;
    add(encoding.encode(text));
  }

  @override
  void writeln([Object? object = '']) {
    write(object);
    write('\n');
  }

  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) {
    var first = true;
    for (final object in objects) {
      if (!first) write(separator);
      first = false;
      write(object);
    }
  }

  @override
  void writeCharCode(int charCode) => write(String.fromCharCode(charCode));

  @override
  void addError(Object error, [StackTrace? stackTrace]) {
    if (_closed) return;
    abort(error, stackTrace);
  }

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    _checkWritable();
    _addingStream = true;
    try {
      await for (final chunk in stream) {
        if (_response.isCompleted) break;
        _body.add(chunk);
      }
    } finally {
      _addingStream = false;
    }
  }

  @override
  Future<void> flush() async {}

  @override
  Future<HttpClientResponse> get done => _response.future;

  @override
  Future<HttpClientResponse> close() {
    if (!_closed) {
      _closed = true;
      headers._mutable = false;
      if (!_response.isCompleted) unawaited(_send());
    }
    return _response.future;
  }

  @override
  void abort([Object? exception, StackTrace? stackTrace]) {
    // As on dart:io, aborting after the response headers arrived does
    // nothing; the caller cancels the body subscription instead.
    if (_receivedHeaders || _response.isCompleted) return;
    if (!_abortTrigger.isCompleted) _abortTrigger.complete();
    _response.completeError(
        exception ?? HttpException('Request has been aborted', uri: uri),
        stackTrace);
    _owner._finished(this);
  }

  Future<void> _send() async {
    final request = http.AbortableRequest(method, uri,
        abortTrigger: _abortTrigger.future)
      ..followRedirects = followRedirects
      ..maxRedirects = maxRedirects
      ..persistentConnection = persistentConnection
      ..bodyBytes = _body.takeBytes();
    headers.forEach((name, values) {
      if (!_isForbiddenRequestHeader(name)) {
        request.headers[name] = values.join(', ');
      }
    });
    http.StreamedResponse streamed;
    try {
      streamed = await _owner._client.send(request);
    } catch (error, stackTrace) {
      if (_response.isCompleted) return;
      _response.completeError(_toIoException(error, isBody: false), stackTrace);
      _owner._finished(this);
      return;
    }
    if (_response.isCompleted) {
      // Aborted while waiting: release the late body without reading it.
      unawaited(streamed.stream.listen(null).cancel().catchError((_) {}));
      return;
    }
    _receivedHeaders = true;
    // Only requests still waiting for headers are tracked: a body the caller
    // cancels part-way never reports done, and fetch cannot abort it anyway.
    _owner._finished(this);
    _response.complete(_BrowserHttpClientResponse(streamed));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError(
      'BrowserHttpClient requests do not support ${invocation.memberName}');
}

// Maps package:http failures onto the dart:io types the app already treats as
// "cannot reach the server", so the same messages and retries apply. The URL
// is left out because signed storage links must never reach logs.
Object _toIoException(Object error, {required bool isBody}) {
  if (error is! http.ClientException) return error;
  return isBody
      ? HttpException(error.message)
      : SocketException(error.message);
}

class _BrowserHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _BrowserHttpClientResponse(this._streamed)
      : headers = _BrowserHttpHeaders.fromResponse(_streamed.headers);

  final http.StreamedResponse _streamed;
  @override
  final _BrowserHttpHeaders headers;

  @override
  int get statusCode => _streamed.statusCode;

  @override
  String get reasonPhrase => _streamed.reasonPhrase ?? '';

  @override
  int get contentLength => _streamed.contentLength ?? -1;

  @override
  bool get isRedirect => false;

  @override
  bool get persistentConnection => _streamed.persistentConnection;

  @override
  List<RedirectInfo> get redirects => const [];

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(void Function(List<int> event)? onData,
      {Function? onError, void Function()? onDone, bool? cancelOnError}) {
    return _streamed.stream
        .transform(StreamTransformer<List<int>, List<int>>.fromHandlers(
          handleError: (error, stackTrace, sink) =>
              sink.addError(_toIoException(error, isBody: true), stackTrace),
        ))
        .listen(onData,
            onError: onError, onDone: onDone, cancelOnError: cancelOnError);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError(
      'BrowserHttpClient responses do not support ${invocation.memberName}');
}

class _BrowserHttpHeaders implements HttpHeaders {
  _BrowserHttpHeaders();

  // fetch already joins repeated response headers into one value.
  _BrowserHttpHeaders.fromResponse(Map<String, String> values) {
    values.forEach((name, value) => _values[name.toLowerCase()] = [value]);
    _mutable = false;
  }

  final Map<String, List<String>> _values = {};
  bool _mutable = true;

  void _checkMutable() {
    if (!_mutable) throw HttpException('HTTP headers are not mutable');
  }

  @override
  List<String>? operator [](String name) => _values[name.toLowerCase()];

  @override
  String? value(String name) {
    final values = _values[name.toLowerCase()];
    if (values == null) return null;
    if (values.length > 1) {
      throw HttpException('More than one value for header $name');
    }
    return values.single;
  }

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    _checkMutable();
    final values = _values.putIfAbsent(name.toLowerCase(), () => []);
    if (value is Iterable<Object?>) {
      values.addAll(value.map((item) => '$item'));
    } else {
      values.add('$value');
    }
  }

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _checkMutable();
    _values.remove(name.toLowerCase());
    add(name, value);
  }

  @override
  void remove(String name, Object value) {
    _checkMutable();
    final key = name.toLowerCase();
    final values = _values[key];
    if (values == null) return;
    values.remove('$value');
    if (values.isEmpty) _values.remove(key);
  }

  @override
  void removeAll(String name) {
    _checkMutable();
    _values.remove(name.toLowerCase());
  }

  @override
  void clear() {
    _checkMutable();
    _values.clear();
  }

  @override
  void forEach(void Function(String name, List<String> values) action) =>
      _values.forEach(action);

  @override
  void noFolding(String name) {}

  @override
  ContentType? get contentType {
    final raw = value(HttpHeaders.contentTypeHeader);
    return raw == null ? null : ContentType.parse(raw);
  }

  @override
  set contentType(ContentType? contentType) {
    if (contentType == null) {
      removeAll(HttpHeaders.contentTypeHeader);
    } else {
      set(HttpHeaders.contentTypeHeader, contentType.toString());
    }
  }

  @override
  int get contentLength =>
      int.tryParse(value(HttpHeaders.contentLengthHeader) ?? '') ?? -1;

  @override
  set contentLength(int contentLength) {
    if (contentLength < 0) {
      removeAll(HttpHeaders.contentLengthHeader);
    } else {
      set(HttpHeaders.contentLengthHeader, contentLength);
    }
  }

  @override
  bool persistentConnection = true;

  @override
  bool chunkedTransferEncoding = false;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError(
      'BrowserHttpClient headers do not support ${invocation.memberName}');
}
