import 'dart:io';

import 'package:agent_example/websocket_resource_sample.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ft_mobile_agent_flutter/const.dart';
import 'package:ft_mobile_agent_flutter/ft_http_override_config.dart';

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

  test('sample completes a real echo and emits WebSocket Resource data',
      () async {
    final result = await runWebSocketResourceSample();

    expect(result.echoMessage, 'echo:${result.sampleId}');
    expect(result.resourceUrl, contains('sample_id=${result.sampleId}'));

    final resourceCalls = methodCalls
        .where((call) => call.method == methodRumAddResource)
        .toList(growable: false);
    expect(
      methodCalls.where((call) => call.method == methodRumStartResource),
      hasLength(1),
    );
    expect(
      methodCalls.where((call) => call.method == methodRumStopResource),
      hasLength(1),
    );
    expect(resourceCalls, hasLength(1));

    final arguments =
        Map<String, dynamic>.from(resourceCalls.single.arguments as Map);
    final reportedUri = Uri.parse(arguments['url'] as String);
    expect(reportedUri.scheme, 'http');
    expect(reportedUri.queryParameters['sample_id'], result.sampleId);
    expect(arguments['resourceType'], 'websocket');
    expect(arguments['webSocketHandshake'], isTrue);
    expect(arguments['webSocketHandshakeState'], 'success');
    expect(arguments['resourceStatus'], HttpStatus.switchingProtocols);
    expect(arguments.containsKey('responseBody'), isFalse);
    expect(arguments.containsKey('resourceSize'), isFalse);
  });
}

class _NetworkTestWidgetsFlutterBinding
    extends AutomatedTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}
