import 'dart:io';

import 'package:agent_example/websocket_resource_sample.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ft_mobile_agent_flutter/const.dart';
import 'package:ft_mobile_agent_flutter/ft_http_override_config.dart';

const runRemoteWebSocketTests =
    bool.fromEnvironment('FT_RUN_REMOTE_WEBSOCKET_TESTS');

void main() {
  _NetworkTestWidgetsFlutterBinding();

  const channel = MethodChannel('ft_mobile_agent_flutter');
  final methodCalls = <MethodCall>[];

  setUp(() {
    methodCalls.clear();
    FTHttpOverrideConfig.global.traceResource = true;
    FTHttpOverrideConfig.global.webSocketResource = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      methodCalls.add(call);
      return null;
    });
  });

  tearDown(() {
    FTHttpOverrideConfig.global.traceResource = false;
    FTHttpOverrideConfig.global.webSocketResource = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'remote endpoints produce the expected WebSocket Resource states',
    () async {
      final results = await runRemoteWebSocketResourceSamples();

      expect(results, hasLength(WebSocketResourceSampleScenario.values.length));
      expect(
        methodCalls.where((call) => call.method == methodRumStartResource),
        hasLength(results.length),
      );
      expect(
        methodCalls.where((call) => call.method == methodRumStopResource),
        hasLength(results.length),
      );

      final resourceCalls = methodCalls
          .where((call) => call.method == methodRumAddResource)
          .toList(growable: false);
      expect(resourceCalls, hasLength(results.length));

      for (final result in results) {
        final call = resourceCalls.singleWhere((call) {
          final arguments = Map<String, dynamic>.from(call.arguments as Map);
          final uri = Uri.parse(arguments['url'] as String);
          return uri.queryParameters['sample_id'] == result.sampleId;
        });
        final arguments = Map<String, dynamic>.from(call.arguments as Map);
        final scenario = result.scenario!;

        expect(arguments['resourceType'], 'websocket');
        expect(arguments['webSocketHandshake'], isTrue);
        expect(
          arguments['webSocketHandshakeState'],
          scenario.expectedHandshakeState,
        );
        expect(arguments.containsKey('responseBody'), isFalse);
        expect(arguments.containsKey('resourceSize'), isFalse);

        switch (scenario) {
          case WebSocketResourceSampleScenario.success:
            expect(arguments['resourceStatus'], HttpStatus.switchingProtocols);
            expect(result.echoMessage, 'echo:${result.sampleId}');
            break;
          case WebSocketResourceSampleScenario.rejected:
            expect(arguments['resourceStatus'], HttpStatus.forbidden);
            expect(arguments.containsKey('forceNetworkError'), isFalse);
            break;
          case WebSocketResourceSampleScenario.invalidUpgrade:
            expect(arguments['resourceStatus'], HttpStatus.switchingProtocols);
            expect(arguments['forceNetworkError'], isTrue);
            break;
          case WebSocketResourceSampleScenario.tcpFailure:
            expect(arguments['resourceStatus'], isNull);
            expect(arguments['forceNetworkError'], isTrue);
            break;
        }
      }
    },
    skip: runRemoteWebSocketTests
        ? false
        : 'Set FT_RUN_REMOTE_WEBSOCKET_TESTS=true with --dart-define.',
  );
}

class _NetworkTestWidgetsFlutterBinding
    extends AutomatedTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}
