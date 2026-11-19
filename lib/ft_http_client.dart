import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ft_mobile_agent_flutter/ft_tracing.dart';
import 'package:uuid/uuid.dart';

import 'ft_http_override_config.dart';
import 'src/network/ft_request_observation.dart';
import 'src/network/ft_resource_reporter.dart';
import 'src/network/ft_websocket_classifier.dart';

enum _RequestMethod { get, post, delete, head, patch, put }

const responseReadLimit = 33554432; //32 MB data

extension _RequestMethodExt on _RequestMethod {
  String get value {
    return this.name;
  }
}

typedef _ConnectionReuseTracker = bool Function(
    Uri uri, bool persistentConnection);

int _headersByteSize(Map<String, Object?>? headers) {
  if (headers == null || headers.isEmpty) {
    return 0;
  }

  var size = 2; // Final CRLF after the header block.
  headers.forEach((name, value) {
    final headerValue = value is Iterable
        ? value.map((item) => item.toString()).join(',')
        : value?.toString() ?? '';
    size += utf8.encode(name).length;
    size += 2; // ": "
    size += utf8.encode(headerValue).length;
    size += 2; // CRLF
  });
  return size;
}

String _connectionKey(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  final defaultPort = scheme == 'https'
      ? 443
      : scheme == 'http'
          ? 80
          : 0;
  final port = uri.hasPort ? uri.port : defaultPort;
  return '$scheme://${uri.host.toLowerCase()}:$port';
}

String? _resourceHttpProtocol(String url) {
  final scheme = Uri.tryParse(url)?.scheme.toLowerCase();
  if (scheme == 'http' || scheme == 'https') {
    return 'http/1.1';
  }
  return null;
}

Map<String, String> _collectHeaders(HttpHeaders headers) {
  final map = <String, String>{};
  headers.forEach((name, values) {
    map[name] = values.join(',');
  });
  return map;
}

class FTHttpOverrides extends HttpOverrides {
  FTHttpOverrides([this.delegate]);

  final HttpOverrides? delegate;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final innerClient =
        delegate?.createHttpClient(context) ?? super.createHttpClient(context);
    if (FTHttpOverrideConfig.global.traceHeader ||
        FTHttpOverrideConfig.global.traceResource) {
      return innerClient is FTHttpClient
          ? innerClient
          : FTHttpClient(innerClient);
    }
    return innerClient;
  }

  @override
  String findProxyFromEnvironment(Uri url, Map<String, String>? environment) {
    return delegate?.findProxyFromEnvironment(url, environment) ??
        super.findProxyFromEnvironment(url, environment);
  }
}

class FTHttpClient implements HttpClient {
  final Uuid _uuid = const Uuid();
  final HttpClient _httpClient;
  final Set<String> _seenConnectionKeys;
  final FTWebSocketIntent? _webSocketIntent;
  bool _webSocketIntentConsumed = false;

  FTHttpClient(HttpClient httpClient)
      : _httpClient = httpClient,
        _seenConnectionKeys = <String>{},
        _webSocketIntent = null;

  FTHttpClient._(
      this._httpClient, this._seenConnectionKeys, this._webSocketIntent);

  factory FTHttpClient.withWebSocketIntent(
      HttpClient httpClient, FTWebSocketIntent intent) {
    var innerClient = httpClient;
    var seenConnectionKeys = <String>{};
    while (innerClient is FTHttpClient) {
      seenConnectionKeys = innerClient._seenConnectionKeys;
      innerClient = innerClient._httpClient;
    }
    return FTHttpClient._(innerClient, seenConnectionKeys, intent);
  }

  FTWebSocketIntent? _takeWebSocketIntent() {
    if (_webSocketIntentConsumed) {
      return null;
    }
    _webSocketIntentConsumed = true;
    return _webSocketIntent;
  }

  bool _markConnectionReuse(Uri uri, bool persistentConnection) {
    if (!persistentConnection) {
      return false;
    }
    final key = _connectionKey(uri);
    final reused = _seenConnectionKeys.contains(key);
    _seenConnectionKeys.add(key);
    return reused;
  }

  @override
  Future<HttpClientRequest> open(
      String method, String host, int port, String path) {
    Uri uri = Uri(scheme: 'http', host: host, port: port, path: path);
    return _openUrl(method, uri);
  }

  Future<HttpClientRequest> _openUrl(String method, Uri url) async {
    final intent = _takeWebSocketIntent();
    final urlString = url.toString();

    final isUrlInTake =
        FTHttpOverrideConfig.global.isInTakeUrl?.call(urlString) ?? false;
    final uniqueKey = !isUrlInTake && FTHttpOverrideConfig.global.traceResource
        ? _uuid.v4()
        : null;
    final observation = FTRequestObservation(
      resourceKey: uniqueKey,
      transportUri: url,
      originalWebSocketUri: intent?.originalWebSocketUri,
      method: method,
      webSocketSource: intent == null ? null : FTWebSocketIntentSource.explicit,
    );
    intent?.bind(observation);
    ftResourceReporter.start(observation);

    try {
      final traceHeaders = FTHttpOverrideConfig.global.traceHeader
          ? await FTTracer().getTraceHeader(urlString, key: uniqueKey)
          : {};
      final request = await _httpClient.openUrl(method, url);
      traceHeaders.forEach((key, value) {
        request.headers.add(key, value);
      });
      return _GCHttpRequest(
        request,
        observation,
        _markConnectionReuse,
        FTHttpOverrideConfig.global.webSocketCollectionEnabled,
      );
    } catch (error, stackTrace) {
      if (observation.isWebSocket) {
        ftResourceReporter.completeWebSocketFailure(
            observation, error, stackTrace);
      } else {
        ftResourceReporter.completeHttpFailure(observation, error, stackTrace);
      }
      rethrow;
    }
  }

  @override
  set connectionFactory(
          Future<ConnectionTask<Socket>> Function(
                  Uri url, String? proxyHost, int? proxyPort)?
              f) =>
      _httpClient.connectionFactory = f;

  @override
  set keyLog(Function(String line)? callback) => _httpClient.keyLog = callback;

  @override
  bool get autoUncompress => _httpClient.autoUncompress;

  @override
  set autoUncompress(bool value) => _httpClient.autoUncompress = value;

  @override
  Duration? get connectionTimeout => _httpClient.connectionTimeout;

  @override
  set connectionTimeout(Duration? value) =>
      _httpClient.connectionTimeout = value;

  @override
  Duration get idleTimeout => _httpClient.idleTimeout;

  @override
  set idleTimeout(Duration value) => _httpClient.idleTimeout = value;

  @override
  int? get maxConnectionsPerHost => _httpClient.maxConnectionsPerHost;

  @override
  set maxConnectionsPerHost(int? value) =>
      _httpClient.maxConnectionsPerHost = value;

  @override
  String? get userAgent => _httpClient.userAgent;

  @override
  set userAgent(String? value) => _httpClient.userAgent = value;

  @override
  void addCredentials(
      Uri url, String realm, HttpClientCredentials credentials) {
    _httpClient.addCredentials(url, realm, credentials);
  }

  @override
  void addProxyCredentials(
      String host, int port, String realm, HttpClientCredentials credentials) {
    _httpClient.addProxyCredentials(host, port, realm, credentials);
  }

  @override
  set authenticate(
          Future<bool> Function(Uri url, String scheme, String? realm)? f) =>
      _httpClient.authenticate = f;

  @override
  set authenticateProxy(
          Future<bool> Function(
                  String host, int port, String scheme, String? realm)?
              f) =>
      _httpClient.authenticateProxy = f;

  @override
  set badCertificateCallback(
          bool Function(X509Certificate cert, String host, int port)?
              callback) =>
      _httpClient.badCertificateCallback = callback;

  @override
  void close({bool force = false}) {
    _httpClient.close(force: force);
  }

  @override
  Future<HttpClientRequest> delete(String host, int port, String path) {
    return _openUrl(_RequestMethod.delete.value,
        Uri(scheme: 'http', host: host, port: port, path: path));
  }

  @override
  Future<HttpClientRequest> deleteUrl(Uri url) =>
      _openUrl(_RequestMethod.delete.value, url);

  @override
  set findProxy(String Function(Uri url)? f) => _httpClient.findProxy = f;

  @override
  Future<HttpClientRequest> get(String host, int port, String path) {
    return _openUrl(_RequestMethod.get.value,
        Uri(scheme: 'http', host: host, port: port, path: path));
  }

  @override
  Future<HttpClientRequest> getUrl(Uri url) =>
      _openUrl(_RequestMethod.get.value, url);

  @override
  Future<HttpClientRequest> head(String host, int port, String path) {
    return _openUrl(_RequestMethod.head.value,
        Uri(scheme: 'http', host: host, port: port, path: path));
  }

  @override
  Future<HttpClientRequest> headUrl(Uri url) =>
      _openUrl(_RequestMethod.head.value, url);

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) =>
      _openUrl(method, url);

  @override
  Future<HttpClientRequest> patch(String host, int port, String path) {
    return _openUrl(_RequestMethod.patch.value,
        Uri(scheme: 'http', host: host, port: port, path: path));
  }

  @override
  Future<HttpClientRequest> patchUrl(Uri url) =>
      _openUrl(_RequestMethod.patch.value, url);

  @override
  Future<HttpClientRequest> post(String host, int port, String path) {
    return _openUrl(_RequestMethod.post.value,
        Uri(scheme: 'http', host: host, port: port, path: path));
  }

  @override
  Future<HttpClientRequest> postUrl(Uri url) =>
      _openUrl(_RequestMethod.post.value, url);

  @override
  Future<HttpClientRequest> put(String host, int port, String path) {
    return _openUrl(_RequestMethod.put.value,
        Uri(scheme: 'http', host: host, port: port, path: path));
  }

  @override
  Future<HttpClientRequest> putUrl(Uri url) =>
      _openUrl(_RequestMethod.put.value, url);
}

class _GCHttpRequest implements HttpClientRequest {
  _GCHttpRequest(
    this._request,
    this._observation,
    this._connectionReuseTracker,
    this._automaticWebSocketCollectionEnabled,
  );

  final HttpClientRequest _request;
  final FTRequestObservation _observation;
  final _ConnectionReuseTracker _connectionReuseTracker;
  final bool _automaticWebSocketCollectionEnabled;
  int _requestBodyBytes = 0;
  bool? _connectionReusedCache;

  @override
  Future<HttpClientResponse> get done {
    _prepareForSend();
    return _wrapResponse(_request.done);
  }

  @override
  Future<HttpClientResponse> close() {
    _prepareForSend();
    return _wrapResponse(_request.close());
  }

  Future<HttpClientResponse> _wrapResponse(
      Future<HttpClientResponse> responseFuture) {
    return responseFuture.then((response) {
      final responseHeaders = _collectHeaders(response.headers);
      _observation.recordResponse(
        status: response.statusCode,
        headers: responseHeaders,
        httpProtocol:
            _resourceHttpProtocol(_observation.transportUri.toString()),
        reusedConnection: _connectionReused() && response.persistentConnection,
      );
      return _FTHttpResponse(response, _observation);
    }, onError: (Object error, StackTrace stackTrace) {
      _completeFailure(error, stackTrace);
      Error.throwWithStackTrace(error, stackTrace);
    });
  }

  void _prepareForSend() {
    final requestHeaders = _collectHeaders(_request.headers);
    _observation.recordRequest(
      headers: requestHeaders,
      size: _requestSize(requestHeaders),
      reusedConnection: _connectionReused(),
    );
    if (_observation.webSocketSource == FTWebSocketIntentSource.explicit) {
      _observation.markWebSocket(FTWebSocketIntentSource.explicit);
    } else if (_automaticWebSocketCollectionEnabled &&
        isWebSocketHandshakeRequest(method, requestHeaders)) {
      _observation.markWebSocket(FTWebSocketIntentSource.automatic);
    } else {
      _observation.markHttp();
    }
  }

  void _completeFailure(Object error, StackTrace? stackTrace) {
    if (_observation.isWebSocket) {
      ftResourceReporter.completeWebSocketFailure(
          _observation, error, stackTrace);
    } else {
      ftResourceReporter.completeHttpFailure(_observation, error, stackTrace);
    }
  }

  int _requestSize(Map<String, String> requestHeaders) {
    final bodySize = _requestBodyBytes > 0
        ? _requestBodyBytes
        : _request.contentLength > 0
            ? _request.contentLength
            : 0;
    return _headersByteSize(requestHeaders) + bodySize;
  }

  bool _connectionReused() {
    return _connectionReusedCache ??= _connectionReuseTracker(
        _observation.transportUri, _request.persistentConnection);
  }

  void _addRequestBodyBytes(int bytes) {
    if (bytes > 0) {
      _requestBodyBytes += bytes;
    }
  }

  @override
  bool get bufferOutput => _request.bufferOutput;

  @override
  set bufferOutput(bool value) => _request.bufferOutput = value;

  @override
  int get contentLength => _request.contentLength;

  @override
  set contentLength(int value) => _request.contentLength = value;

  @override
  Encoding get encoding => _request.encoding;

  @override
  set encoding(Encoding value) => _request.encoding = value;

  @override
  bool get followRedirects => _request.followRedirects;

  @override
  set followRedirects(bool value) => _request.followRedirects = value;

  @override
  int get maxRedirects => _request.maxRedirects;

  @override
  set maxRedirects(int value) => _request.maxRedirects = value;

  @override
  bool get persistentConnection => _request.persistentConnection;

  @override
  set persistentConnection(bool value) => _request.persistentConnection = value;

  @override
  void abort([Object? exception, StackTrace? stackTrace]) {
    try {
      if (!_observation.completed) {
        _prepareForSend();
        _completeFailure(
          exception ??
              HttpException('HTTP request aborted',
                  uri: _observation.transportUri),
          stackTrace ?? StackTrace.current,
        );
      }
    } catch (_) {
      // Instrumentation must not alter request abort behavior.
    }
    _request.abort(exception, stackTrace);
  }

  @override
  void add(List<int> data) {
    _addRequestBodyBytes(data.length);
    _request.add(data);
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _request.addError(error, stackTrace);

  @override
  Future addStream(Stream<List<int>> stream) {
    return _request.addStream(stream.map((event) {
      _addRequestBodyBytes(event.length);
      return event;
    }));
  }

  @override
  HttpConnectionInfo? get connectionInfo => _request.connectionInfo;

  @override
  List<Cookie> get cookies => _request.cookies;

  @override
  Future flush() => _request.flush();

  @override
  HttpHeaders get headers => _request.headers;

  @override
  String get method => _request.method;

  @override
  Uri get uri => _request.uri;

  @override
  void write(Object? object) {
    _addRequestBodyBytes(encoding.encode(object.toString()).length);
    _request.write(object);
  }

  @override
  void writeAll(Iterable objects, [String separator = '']) {
    _addRequestBodyBytes(encoding.encode(objects.join(separator)).length);
    _request.writeAll(objects, separator);
  }

  @override
  void writeCharCode(int charCode) {
    _addRequestBodyBytes(encoding.encode(String.fromCharCode(charCode)).length);
    _request.writeCharCode(charCode);
  }

  @override
  void writeln([Object? object = '']) {
    _addRequestBodyBytes(encoding.encode('${object.toString()}\n').length);
    _request.writeln(object);
  }
}

class _FTHttpResponse extends Stream<List<int>> implements HttpClientResponse {
  _FTHttpResponse(this.response, this._observation);

  final HttpClientResponse response;
  final FTRequestObservation _observation;
  Object? _lastError;
  StackTrace? _lastStackTrace;

  @override
  StreamSubscription<List<int>> listen(void Function(List<int> event)? onData,
      {Function? onError, void Function()? onDone, bool? cancelOnError}) {
    final bodyBytes = <int>[];
    return response.listen(
      (event) {
        if (bodyBytes.length <= responseReadLimit) {
          bodyBytes.addAll(event);
        }
        onData?.call(event);
      },
      cancelOnError: cancelOnError,
      onError: (Object error, StackTrace stackTrace) {
        _lastError = error;
        _lastStackTrace = stackTrace;
        if (_observation.isWebSocket) {
          ftResourceReporter.completeWebSocketFailure(
              _observation, error, stackTrace);
        } else if (cancelOnError == true) {
          _completeHttp(null);
        }
        if (onError is void Function(Object, StackTrace)) {
          onError(error, stackTrace);
        } else if (onError is void Function(Object)) {
          onError(error);
        }
      },
      onDone: () {
        if (!_observation.isWebSocket) {
          _completeHttp(utf8.decode(bodyBytes, allowMalformed: true));
        }
        bodyBytes.clear();
        onDone?.call();
      },
    );
  }

  void _completeHttp(String? body) {
    ftResourceReporter.completeHttpResponse(
      _observation,
      responseBody: body,
      error: _lastError,
      stackTrace: _lastStackTrace,
      resourceSize: contentLength >= 0 ? contentLength : null,
    );
  }

  @override
  Future<Socket> detachSocket() async {
    _observation.detachStarted = true;
    try {
      final socket = await response.detachSocket();
      if (_observation.isWebSocket) {
        final result = classifyWebSocketHandshake(
          statusCode: _observation.responseStatus ?? response.statusCode,
          requestHeaders: _observation.requestHeaders,
          responseHeaders: _observation.responseHeaders,
        );
        ftResourceReporter.completeWebSocketResponse(_observation, result);
      } else {
        _completeHttp(null);
      }
      return socket;
    } catch (error, stackTrace) {
      if (_observation.isWebSocket) {
        ftResourceReporter.completeWebSocketFailure(
            _observation, error, stackTrace);
      } else {
        ftResourceReporter.completeHttpResponse(
          _observation,
          error: error,
          stackTrace: stackTrace,
        );
      }
      rethrow;
    }
  }

  @override
  X509Certificate? get certificate => response.certificate;

  @override
  HttpClientResponseCompressionState get compressionState =>
      response.compressionState;

  @override
  HttpConnectionInfo? get connectionInfo => response.connectionInfo;

  @override
  int get contentLength => response.contentLength;

  @override
  List<Cookie> get cookies => response.cookies;

  @override
  HttpHeaders get headers => response.headers;

  @override
  bool get isRedirect => response.isRedirect;

  @override
  bool get persistentConnection => response.persistentConnection;

  @override
  String get reasonPhrase => response.reasonPhrase;

  @override
  Future<HttpClientResponse> redirect(
      [String? method, Uri? url, bool? followLoops]) {
    return response.redirect(method, url, followLoops);
  }

  @override
  List<RedirectInfo> get redirects => response.redirects;

  @override
  int get statusCode => response.statusCode;
}
