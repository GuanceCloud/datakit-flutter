import 'package:ft_mobile_agent_flutter/ft_rum.dart';

import 'ft_request_observation.dart';
import 'ft_websocket_classifier.dart';

const FTResourceReporter ftResourceReporter = FTResourceReporter();

class FTResourceReporter {
  const FTResourceReporter();

  void start(FTRequestObservation observation) {
    final key = observation.resourceKey;
    if (key != null) {
      FTRUMManager().startResource(key);
    }
  }

  void completeHttpResponse(
    FTRequestObservation observation, {
    String? responseBody,
    Object? error,
    StackTrace? stackTrace,
    int? resourceSize,
  }) {
    observation.completeOnce(() {
      final key = observation.resourceKey;
      if (key == null) {
        return;
      }
      FTRUMManager().stopResource(key);
      FTRUMManager().addResource(
        key: key,
        url: observation.transportUri.toString(),
        httpMethod: observation.method,
        requestHeader: observation.requestHeaders,
        responseHeader: observation.responseHeaders,
        responseBody: error?.toString() ?? responseBody,
        resourceStatus: observation.responseStatus,
        resourceSize: resourceSize,
        resourceType: _resourceTypeForHttp(
            observation.method, observation.responseHeaders),
        errorMessage: error?.toString(),
        errorStack: error == null
            ? null
            : (stackTrace?.toString().isNotEmpty == true
                ? stackTrace.toString()
                : error.toString()),
        metrics: _metrics(observation),
      );
    });
  }

  void completeHttpFailure(
      FTRequestObservation observation, Object error, StackTrace? stackTrace) {
    observation.markHttp();
    completeHttpResponse(
      observation,
      error: error,
      stackTrace: stackTrace,
    );
  }

  void completeWebSocketResponse(
    FTRequestObservation observation,
    FTWebSocketHandshakeResult result,
  ) {
    _completeWebSocket(
      observation,
      state: result.state,
      errorMessage: result.failureReason,
      errorStack: result.failureReason,
    );
  }

  void completeWebSocketFailure(
      FTRequestObservation observation, Object error, StackTrace? stackTrace) {
    _completeWebSocket(
      observation,
      state: FTWebSocketHandshakeState.failed,
      errorMessage: error.toString(),
      errorStack: stackTrace?.toString().isNotEmpty == true
          ? stackTrace.toString()
          : error.toString(),
    );
  }

  void _completeWebSocket(
    FTRequestObservation observation, {
    required FTWebSocketHandshakeState state,
    String? errorMessage,
    String? errorStack,
  }) {
    observation.completeOnce(() {
      final key = observation.resourceKey;
      if (key == null) {
        return;
      }
      FTRUMManager().stopResource(key);
      FTRUMManager().addResource(
        key: key,
        url: observation.transportUri.toString(),
        httpMethod: observation.method,
        requestHeader: observation.requestHeaders,
        responseHeader: observation.responseHeaders,
        responseBody: null,
        resourceStatus: observation.responseStatus,
        resourceSize: null,
        resourceType: 'websocket',
        webSocketHandshake: true,
        webSocketHandshakeState: state.value,
        errorMessage: state == FTWebSocketHandshakeState.failed
            ? errorMessage ?? 'WebSocket handshake failed'
            : null,
        errorStack: state == FTWebSocketHandshakeState.failed
            ? errorStack ?? errorMessage ?? 'WebSocket handshake failed'
            : null,
        forceNetworkError: state == FTWebSocketHandshakeState.failed,
        metrics: _metrics(observation),
      );
    });
  }

  FTRUMResourceMetrics _metrics(FTRequestObservation observation) {
    return FTRUMResourceMetrics(
      requestSize: observation.requestSize,
      resourceHttpProtocol: observation.resourceHttpProtocol,
      reusedConnection: observation.reusedConnection,
    );
  }
}

String _resourceTypeForHttp(String method, Map<String, String>? headers) {
  final upperMethod = method.toUpperCase();
  if (upperMethod == 'POST' ||
      upperMethod == 'PUT' ||
      upperMethod == 'DELETE') {
    return 'native';
  }

  final contentType =
      ftHeaderValue(headers ?? const <String, String>{}, 'content-type')
          ?.split(';')
          .first
          .trim()
          .toLowerCase();
  if (contentType == null || contentType.isEmpty) {
    return 'native';
  }
  if (contentType.startsWith('image/')) {
    return 'image';
  }
  if (contentType.startsWith('video/') || contentType.startsWith('audio/')) {
    return 'media';
  }
  if (contentType.startsWith('font/')) {
    return 'font';
  }
  if (contentType == 'text/css') {
    return 'css';
  }
  if (contentType == 'text/javascript' ||
      contentType == 'text/ecmascript' ||
      contentType == 'application/javascript' ||
      contentType == 'application/ecmascript' ||
      contentType == 'application/x-javascript') {
    return 'js';
  }
  return 'native';
}
