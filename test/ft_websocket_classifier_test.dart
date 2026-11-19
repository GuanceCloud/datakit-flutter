import 'package:flutter_test/flutter_test.dart';
import 'package:ft_mobile_agent_flutter/src/network/ft_request_observation.dart';
import 'package:ft_mobile_agent_flutter/src/network/ft_websocket_classifier.dart';

void main() {
  group('WebSocket handshake request recognition', () {
    test('is case-insensitive and token-aware', () {
      final headers = <String, String>{
        'CoNnEcTiOn': 'keep-alive, UpGrAdE',
        'UPGRADE': ' WebSocket ',
        'SEC-WEBSOCKET-KEY': 'request-key',
      };

      expect(isWebSocketHandshakeRequest('get', headers), isTrue);
      expect(
        isWebSocketHandshakeRequest('GET', <String, String>{
          ...headers,
          'CoNnEcTiOn': 'keep-alive, websocket-upgrade',
        }),
        isFalse,
      );
    });

    test('does not classify an ordinary GET with a 101 response as WebSocket',
        () {
      final observation = FTRequestObservation(
        resourceKey: 'resource-key',
        transportUri: Uri.parse('http://example.com/upgrade'),
        method: 'GET',
      );
      const requestHeaders = <String, String>{'accept': '*/*'};

      observation.recordRequest(
        headers: requestHeaders,
        size: 0,
        reusedConnection: false,
      );
      observation.recordResponse(
        status: 101,
        headers: const <String, String>{
          'connection': 'upgrade',
          'upgrade': 'custom-protocol',
        },
        httpProtocol: 'http/1.1',
        reusedConnection: false,
      );
      if (isWebSocketHandshakeRequest(observation.method, requestHeaders)) {
        observation.markWebSocket(FTWebSocketIntentSource.automatic);
      } else {
        observation.markHttp();
      }

      expect(observation.responseStatus, 101);
      expect(observation.kind, FTRequestKind.http);
      expect(observation.isWebSocket, isFalse);
    });
  });

  group('WebSocket handshake response classification', () {
    const requestHeaders = <String, String>{
      'Sec-WebSocket-Key': 'dGhlIHNhbXBsZSBub25jZQ==',
    };

    test('accepts the RFC WebSocket handshake example', () {
      final result = classifyWebSocketHandshake(
        statusCode: 101,
        requestHeaders: requestHeaders,
        responseHeaders: const <String, String>{
          'Connection': 'keep-alive, Upgrade',
          'Upgrade': 'websocket',
          'Sec-WebSocket-Accept': 's3pPLMBiTxaQ9kYGzzhZRbK+xOo=',
        },
      );

      expect(result.state, FTWebSocketHandshakeState.success);
      expect(result.failureReason, isNull);
    });

    test('classifies a non-101 response as rejected', () {
      final result = classifyWebSocketHandshake(
        statusCode: 403,
        requestHeaders: requestHeaders,
        responseHeaders: const <String, String>{},
      );

      expect(result.state, FTWebSocketHandshakeState.rejected);
      expect(result.failureReason, isNull);
    });

    test('classifies a missing Sec-WebSocket-Accept as failed', () {
      final result = classifyWebSocketHandshake(
        statusCode: 101,
        requestHeaders: requestHeaders,
        responseHeaders: const <String, String>{
          'Connection': 'Upgrade',
          'Upgrade': 'websocket',
        },
      );

      expect(result.state, FTWebSocketHandshakeState.failed);
      expect(result.failureReason, contains('Sec-WebSocket-Accept'));
    });

    test('classifies an incorrect Sec-WebSocket-Accept as failed', () {
      final result = classifyWebSocketHandshake(
        statusCode: 101,
        requestHeaders: requestHeaders,
        responseHeaders: const <String, String>{
          'Connection': 'Upgrade',
          'Upgrade': 'websocket',
          'Sec-WebSocket-Accept': 'incorrect-accept-value',
        },
      );

      expect(result.state, FTWebSocketHandshakeState.failed);
      expect(result.failureReason, contains('Sec-WebSocket-Accept'));
    });
  });

  test('request observation completes only once', () async {
    final observation = FTRequestObservation(
      resourceKey: 'resource-key',
      transportUri: Uri.parse('https://example.com/socket'),
      method: 'GET',
    );
    var completionCount = 0;

    expect(observation.completeOnce(() => completionCount++), isTrue);
    expect(observation.completeOnce(() => completionCount++), isFalse);
    expect(observation.completeOnce(() => completionCount++), isFalse);

    await observation.completedFuture;
    expect(observation.completed, isTrue);
    expect(completionCount, 1);
  });
}
