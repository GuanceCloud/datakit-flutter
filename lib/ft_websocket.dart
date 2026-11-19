import 'dart:io';

import 'ft_http_client.dart';
import 'ft_http_override_config.dart';
import 'src/network/ft_request_observation.dart';
import 'src/network/ft_resource_reporter.dart';

class FTWebSocket {
  /// Opens a WebSocket and, when WebSocket Resource collection is enabled,
  /// tracks only its opening handshake as a RUM Resource.
  static Future<WebSocket> connect(
    String url, {
    Iterable<String>? protocols,
    Map<String, dynamic>? headers,
    CompressionOptions compression = CompressionOptions.compressionDefault,
    HttpClient? customClient,
  }) {
    if (!FTHttpOverrideConfig.global.webSocketCollectionEnabled) {
      return WebSocket.connect(
        url,
        protocols: protocols,
        headers: headers,
        compression: compression,
        customClient: customClient,
      );
    }
    return _connectTracked(
      url,
      protocols: protocols,
      headers: headers,
      compression: compression,
      customClient: customClient,
    );
  }

  static Future<WebSocket> _connectTracked(
    String url, {
    Iterable<String>? protocols,
    Map<String, dynamic>? headers,
    required CompressionOptions compression,
    HttpClient? customClient,
  }) async {
    final originalUri = Uri.parse(url);
    if (!originalUri.isScheme('ws') && !originalUri.isScheme('wss')) {
      return WebSocket.connect(
        url,
        protocols: protocols,
        headers: headers,
        compression: compression,
        customClient: customClient,
      );
    }

    final intent = FTWebSocketIntent(originalUri);
    final ownsClient = customClient == null;
    final baseClient = customClient ?? HttpClient();
    final trackingClient = FTHttpClient.withWebSocketIntent(baseClient, intent);

    try {
      return await WebSocket.connect(
        url,
        protocols: protocols,
        headers: headers,
        compression: compression,
        customClient: trackingClient,
      );
    } catch (error, stackTrace) {
      final observation = intent.observation;
      if (observation != null &&
          !observation.completed &&
          !observation.detachStarted) {
        ftResourceReporter.completeWebSocketFailure(
            observation, error, stackTrace);
      }
      rethrow;
    } finally {
      if (ownsClient) {
        trackingClient.close();
      }
    }
  }
}
