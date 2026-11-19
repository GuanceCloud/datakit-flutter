import 'dart:async';

enum FTRequestKind { unknown, http, webSocket }

enum FTWebSocketIntentSource { automatic, explicit }

class FTWebSocketIntent {
  FTWebSocketIntent(this.originalWebSocketUri);

  final Uri originalWebSocketUri;
  FTRequestObservation? _observation;

  FTRequestObservation? get observation => _observation;

  void bind(FTRequestObservation observation) {
    _observation ??= observation;
  }
}

class FTRequestObservation {
  FTRequestObservation({
    required this.resourceKey,
    required this.transportUri,
    required this.method,
    this.originalWebSocketUri,
    this.webSocketSource,
  }) : kind = webSocketSource == FTWebSocketIntentSource.explicit
            ? FTRequestKind.webSocket
            : FTRequestKind.unknown;

  final String? resourceKey;
  final Uri transportUri;
  final Uri? originalWebSocketUri;
  final String method;

  FTRequestKind kind;
  FTWebSocketIntentSource? webSocketSource;
  Map<String, String> requestHeaders = const <String, String>{};
  Map<String, String> responseHeaders = const <String, String>{};
  int? requestSize;
  int? responseStatus;
  String? resourceHttpProtocol;
  bool? reusedConnection;
  bool responseReceived = false;
  bool detachStarted = false;
  bool completed = false;

  final Completer<void> _completion = Completer<void>();

  Future<void> get completedFuture => _completion.future;

  bool get isWebSocket => kind == FTRequestKind.webSocket;

  void recordRequest({
    required Map<String, String> headers,
    required int size,
    required bool reusedConnection,
  }) {
    requestHeaders = Map<String, String>.unmodifiable(headers);
    requestSize = size;
    this.reusedConnection = reusedConnection;
  }

  void recordResponse({
    required int status,
    required Map<String, String> headers,
    required String? httpProtocol,
    required bool reusedConnection,
  }) {
    responseReceived = true;
    responseStatus = status;
    responseHeaders = Map<String, String>.unmodifiable(headers);
    resourceHttpProtocol = httpProtocol;
    this.reusedConnection = reusedConnection;
  }

  void markHttp() {
    if (kind == FTRequestKind.unknown) {
      kind = FTRequestKind.http;
    }
  }

  void markWebSocket(FTWebSocketIntentSource source) {
    kind = FTRequestKind.webSocket;
    webSocketSource = source;
  }

  bool completeOnce(void Function() completion) {
    if (completed) {
      return false;
    }
    completed = true;
    try {
      completion();
    } finally {
      if (!_completion.isCompleted) {
        _completion.complete();
      }
    }
    return true;
  }
}
