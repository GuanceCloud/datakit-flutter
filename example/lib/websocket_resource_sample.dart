import 'dart:async';
import 'dart:io';

import 'package:ft_mobile_agent_flutter/ft_mobile_agent_flutter.dart';

const ftWebSocketTestSuccessUrl = String.fromEnvironment(
  'FT_WEBSOCKET_TEST_SUCCESS_URL',
  defaultValue: 'ws://10.100.64.166:8000/ws/echo',
);
const ftWebSocketTestRejectUrl = String.fromEnvironment(
  'FT_WEBSOCKET_TEST_REJECT_URL',
  defaultValue: 'ws://10.100.64.166:8000/ws/reject',
);
const ftWebSocketTestInvalidUpgradeUrl = String.fromEnvironment(
  'FT_WEBSOCKET_TEST_INVALID_UPGRADE_URL',
  defaultValue: 'ws://10.100.64.166:8000/ws/invalid-upgrade',
);
const ftWebSocketTestTcpFailureUrl = String.fromEnvironment(
  'FT_WEBSOCKET_TEST_TCP_FAILURE_URL',
  defaultValue: 'ws://10.100.64.166:8001/ws/echo',
);

enum WebSocketResourceSampleScenario {
  success,
  rejected,
  invalidUpgrade,
  tcpFailure,
}

extension WebSocketResourceSampleScenarioValue
    on WebSocketResourceSampleScenario {
  String get label {
    switch (this) {
      case WebSocketResourceSampleScenario.success:
        return 'Success';
      case WebSocketResourceSampleScenario.rejected:
        return 'Rejected';
      case WebSocketResourceSampleScenario.invalidUpgrade:
        return 'Invalid Upgrade';
      case WebSocketResourceSampleScenario.tcpFailure:
        return 'TCP Failure';
    }
  }

  String get configuredUrl {
    switch (this) {
      case WebSocketResourceSampleScenario.success:
        return ftWebSocketTestSuccessUrl;
      case WebSocketResourceSampleScenario.rejected:
        return ftWebSocketTestRejectUrl;
      case WebSocketResourceSampleScenario.invalidUpgrade:
        return ftWebSocketTestInvalidUpgradeUrl;
      case WebSocketResourceSampleScenario.tcpFailure:
        return ftWebSocketTestTcpFailureUrl;
    }
  }

  String get expectedHandshakeState {
    switch (this) {
      case WebSocketResourceSampleScenario.success:
        return 'success';
      case WebSocketResourceSampleScenario.rejected:
        return 'rejected';
      case WebSocketResourceSampleScenario.invalidUpgrade:
      case WebSocketResourceSampleScenario.tcpFailure:
        return 'failed';
    }
  }
}

class WebSocketResourceSampleResult {
  const WebSocketResourceSampleResult({
    required this.sampleId,
    required this.resourceUrl,
    required this.echoMessage,
    this.scenario,
    this.outcome,
  });

  final String sampleId;
  final String resourceUrl;
  final String echoMessage;
  final WebSocketResourceSampleScenario? scenario;
  final String? outcome;
}

Future<List<WebSocketResourceSampleResult>>
    runRemoteWebSocketResourceSamples() async {
  final results = <WebSocketResourceSampleResult>[];
  for (final scenario in WebSocketResourceSampleScenario.values) {
    results.add(await runRemoteWebSocketResourceSample(scenario));
  }
  return results;
}

Future<WebSocketResourceSampleResult> runRemoteWebSocketResourceSample(
  WebSocketResourceSampleScenario scenario,
) async {
  final sampleId =
      'flutter-ws-${DateTime.now().toUtc().microsecondsSinceEpoch}';
  final configuredUri = Uri.parse(scenario.configuredUrl);
  final resourceUri = configuredUri.replace(
    queryParameters: <String, String>{
      ...configuredUri.queryParameters,
      'sample_id': sampleId,
    },
  );
  final message = 'echo:$sampleId';
  WebSocket? socket;

  try {
    try {
      socket = await FTWebSocket.connect(resourceUri.toString())
          .timeout(const Duration(seconds: 10));
    } catch (error) {
      if (scenario == WebSocketResourceSampleScenario.success) {
        rethrow;
      }
      return WebSocketResourceSampleResult(
        sampleId: sampleId,
        resourceUrl: resourceUri.toString(),
        echoMessage: '',
        scenario: scenario,
        outcome: 'Expected opening error: ${error.runtimeType}',
      );
    }

    if (scenario != WebSocketResourceSampleScenario.success) {
      throw StateError(
        '${scenario.label} unexpectedly established a WebSocket connection',
      );
    }

    final echo = socket.first.timeout(const Duration(seconds: 10));
    socket.add(message);
    final echoMessage = await echo;
    if (echoMessage != message) {
      throw StateError('Unexpected WebSocket echo: $echoMessage');
    }
    return WebSocketResourceSampleResult(
      sampleId: sampleId,
      resourceUrl: resourceUri.toString(),
      echoMessage: echoMessage as String,
      scenario: scenario,
      outcome: 'Connected and echoed a real message',
    );
  } finally {
    await socket?.close();
  }
}

/// Opens a real WebSocket against an in-app echo server.
///
/// A unique [sampleId] is included in both the Resource URL and the echoed
/// message so the handshake can be located in the RUM Resource Explorer.
Future<WebSocketResourceSampleResult> runWebSocketResourceSample() async {
  final sampleId =
      'flutter-ws-${DateTime.now().toUtc().microsecondsSinceEpoch}';
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final serverSubscription = server.listen((request) async {
    if (request.uri.path != '/websocket-resource-sample') {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    final socket = await WebSocketTransformer.upgrade(request);
    socket.listen(socket.add);
  });

  final resourceUri = Uri(
    scheme: 'ws',
    host: InternetAddress.loopbackIPv4.address,
    port: server.port,
    path: '/websocket-resource-sample',
    queryParameters: <String, String>{'sample_id': sampleId},
  );
  final message = 'echo:$sampleId';
  WebSocket? socket;

  try {
    socket = await FTWebSocket.connect(resourceUri.toString())
        .timeout(const Duration(seconds: 10));
    final echo = socket.first.timeout(const Duration(seconds: 10));
    socket.add(message);
    final echoMessage = await echo;
    if (echoMessage != message) {
      throw StateError('Unexpected WebSocket echo: $echoMessage');
    }

    return WebSocketResourceSampleResult(
      sampleId: sampleId,
      resourceUrl: resourceUri.toString(),
      echoMessage: echoMessage as String,
    );
  } finally {
    await socket?.close();
    await serverSubscription.cancel();
    await server.close(force: true);
  }
}
