import 'dart:convert';

import 'package:crypto/crypto.dart';

const String _webSocketGuid = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';

enum FTWebSocketHandshakeState { success, rejected, failed }

extension FTWebSocketHandshakeStateValue on FTWebSocketHandshakeState {
  String get value => name;
}

class FTWebSocketHandshakeResult {
  const FTWebSocketHandshakeResult(this.state, {this.failureReason});

  final FTWebSocketHandshakeState state;
  final String? failureReason;
}

String? ftHeaderValue(Map<String, String> headers, String name) {
  final lowerName = name.toLowerCase();
  for (final entry in headers.entries) {
    if (entry.key.toLowerCase() == lowerName) {
      return entry.value;
    }
  }
  return null;
}

bool ftHeaderContainsToken(
    Map<String, String> headers, String name, String token) {
  final value = ftHeaderValue(headers, name);
  if (value == null) {
    return false;
  }
  final lowerToken = token.toLowerCase();
  return value
      .split(',')
      .any((part) => part.trim().toLowerCase() == lowerToken);
}

bool isWebSocketHandshakeRequest(String method, Map<String, String> headers) {
  if (method.toUpperCase() != 'GET') {
    return false;
  }
  if (!ftHeaderContainsToken(headers, 'connection', 'upgrade')) {
    return false;
  }
  if (ftHeaderValue(headers, 'upgrade')?.trim().toLowerCase() != 'websocket') {
    return false;
  }
  return ftHeaderValue(headers, 'sec-websocket-key')?.trim().isNotEmpty == true;
}

FTWebSocketHandshakeResult classifyWebSocketHandshake({
  required int statusCode,
  required Map<String, String> requestHeaders,
  required Map<String, String> responseHeaders,
}) {
  if (statusCode != 101) {
    return const FTWebSocketHandshakeResult(FTWebSocketHandshakeState.rejected);
  }

  if (!ftHeaderContainsToken(responseHeaders, 'connection', 'upgrade')) {
    return const FTWebSocketHandshakeResult(
      FTWebSocketHandshakeState.failed,
      failureReason:
          'WebSocket handshake response is missing Connection: upgrade',
    );
  }
  if (ftHeaderValue(responseHeaders, 'upgrade')?.trim().toLowerCase() !=
      'websocket') {
    return const FTWebSocketHandshakeResult(
      FTWebSocketHandshakeState.failed,
      failureReason:
          'WebSocket handshake response is missing Upgrade: websocket',
    );
  }

  final key = ftHeaderValue(requestHeaders, 'sec-websocket-key')?.trim();
  if (key == null || key.isEmpty) {
    return const FTWebSocketHandshakeResult(
      FTWebSocketHandshakeState.failed,
      failureReason: 'WebSocket handshake request is missing Sec-WebSocket-Key',
    );
  }

  final actualAccept =
      ftHeaderValue(responseHeaders, 'sec-websocket-accept')?.trim();
  final expectedAccept =
      base64Encode(sha1.convert(utf8.encode('$key$_webSocketGuid')).bytes);
  if (actualAccept != expectedAccept) {
    return const FTWebSocketHandshakeResult(
      FTWebSocketHandshakeState.failed,
      failureReason: 'WebSocket handshake response has an invalid '
          'Sec-WebSocket-Accept value',
    );
  }

  return const FTWebSocketHandshakeResult(FTWebSocketHandshakeState.success);
}
