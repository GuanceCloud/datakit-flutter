import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ft_mobile_agent_flutter/const.dart';
import 'package:ft_mobile_agent_flutter/ft_http_override_config.dart';
import 'package:ft_mobile_agent_flutter/ft_mobile_agent_flutter.dart';

void main() {
  _NetworkTestWidgetsFlutterBinding();

  const rumChannel = MethodChannel('ft_mobile_agent_flutter');
  final config = FTHttpOverrideConfig.global;

  late List<MethodCall> calls;
  late HttpOverrides? previousOverrides;
  late HttpOverrides? previousCustomOverrides;
  late bool previousTraceHeader;
  late bool previousTraceResource;
  late bool previousWebSocketResource;
  late bool Function(String url)? previousUrlFilter;

  setUp(() {
    calls = <MethodCall>[];
    previousOverrides = HttpOverrides.current;
    previousCustomOverrides = config.customHttpOverrides;
    previousTraceHeader = config.traceHeader;
    previousTraceResource = config.traceResource;
    previousWebSocketResource = config.webSocketResource;
    previousUrlFilter = config.isInTakeUrl;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(rumChannel, (methodCall) async {
      calls.add(methodCall);
      return null;
    });
  });

  tearDown(() {
    config.traceHeader = false;
    config.traceResource = false;
    config.webSocketResource = false;
    config.isInTakeUrl = previousUrlFilter;
    config.customHttpOverrides = previousCustomOverrides;

    config.traceHeader = previousTraceHeader;
    config.traceResource = previousTraceResource;
    config.webSocketResource = previousWebSocketResource;
    HttpOverrides.global = previousOverrides;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(rumChannel, null);
  });

  test(
      'transparent WebSocket.connect reports success and preserves an existing HttpOverrides',
      () async {
    final server = await _EchoWebSocketServer.start();
    addTearDown(server.close);

    final existingOverrides = _CountingHttpOverrides();
    HttpOverrides.global = existingOverrides;
    await _enableWebSocketCollection();

    final trackingClient = HttpClient();
    addTearDown(trackingClient.close);
    expect(existingOverrides.createHttpClientCount, 1);
    expect(
      HttpClient.findProxyFromEnvironment(
        Uri.parse('http://127.0.0.1'),
        environment: const <String, String>{},
      ),
      'DIRECT',
    );
    expect(existingOverrides.findProxyCount, 1);

    final socket = await WebSocket.connect(
      server.webSocketUrl,
      customClient: trackingClient,
    );
    await socket.close();

    final resourceCalls = await _waitForMethodCalls(
      calls,
      methodRumAddResource,
      expectedCount: 1,
    );
    await _settleMethodCalls();

    expect(
      calls.where((call) => call.method == methodRumStartResource),
      hasLength(1),
    );
    expect(
      calls.where((call) => call.method == methodRumStopResource),
      hasLength(1),
    );
    expect(
      calls.where((call) => call.method == methodRumAddResource),
      hasLength(1),
    );
    _expectSuccessfulWebSocketPayload(_argumentsOf(resourceCalls.single));
  });

  test(
      'FTWebSocket.connect reports one success while automatic collection is enabled and remains usable',
      () async {
    final server = await _EchoWebSocketServer.start();
    addTearDown(server.close);
    await _enableWebSocketCollection();

    final socket = await FTWebSocket.connect(server.webSocketUrl);
    final echoedMessage = socket.first.timeout(const Duration(seconds: 2));
    socket.add('hello');

    expect(await echoedMessage, 'echo:hello');
    await socket.close();

    final resourceCalls = await _waitForMethodCalls(
      calls,
      methodRumAddResource,
      expectedCount: 1,
    );
    await _settleMethodCalls();

    expect(
      calls.where((call) => call.method == methodRumStartResource),
      hasLength(1),
    );
    expect(
      calls.where((call) => call.method == methodRumStopResource),
      hasLength(1),
    );
    expect(
      calls.where((call) => call.method == methodRumAddResource),
      hasLength(1),
    );
    _expectSuccessfulWebSocketPayload(_argumentsOf(resourceCalls.single));
  });

  test('transparent WebSocket.connect reports a 403 as rejected', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      request.response.statusCode = HttpStatus.forbidden;
      request.response.write('forbidden');
      await request.response.close();
    });
    await _enableWebSocketCollection();
    final trackingClient = HttpClient();
    addTearDown(trackingClient.close);

    await expectLater(
      WebSocket.connect(
        'ws://127.0.0.1:${server.port}/socket',
        customClient: trackingClient,
      ),
      throwsA(isA<WebSocketException>()),
    );

    final resourceCalls = await _waitForMethodCalls(
      calls,
      methodRumAddResource,
      expectedCount: 1,
    );
    await _settleMethodCalls();
    expect(
      calls.where((call) => call.method == methodRumAddResource),
      hasLength(1),
    );

    final payload = _argumentsOf(resourceCalls.single);
    expect(payload['resourceType'], 'websocket');
    expect(payload['webSocketHandshake'], isTrue);
    expect(payload['webSocketHandshakeState'], 'rejected');
    expect(payload['resourceStatus'], HttpStatus.forbidden);
    expect(Uri.parse(payload['url'] as String).scheme, 'http');
  });

  test('FTWebSocket.connect keeps a 403 classified as rejected', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
    });
    await _enableWebSocketCollection();

    await expectLater(
      FTWebSocket.connect('ws://127.0.0.1:${server.port}/socket'),
      throwsA(isA<WebSocketException>()),
    );

    final resourceCalls = await _waitForMethodCalls(
      calls,
      methodRumAddResource,
      expectedCount: 1,
    );
    await _settleMethodCalls();
    expect(
      calls.where((call) => call.method == methodRumAddResource),
      hasLength(1),
    );

    final payload = _argumentsOf(resourceCalls.single);
    expect(payload['webSocketHandshakeState'], 'rejected');
    expect(payload['resourceStatus'], HttpStatus.forbidden);
    expect(payload.containsKey('forceNetworkError'), isFalse);
  });

  test('automatic WebSocket.connect reports an invalid 101 as failed',
      () async {
    final server = await _InvalidAcceptWebSocketServer.start();
    addTearDown(server.close);
    await _enableWebSocketCollection();
    final trackingClient = HttpClient();
    addTearDown(trackingClient.close);

    await expectLater(
      WebSocket.connect(
        server.webSocketUrl,
        customClient: trackingClient,
      ).timeout(const Duration(seconds: 2)),
      throwsA(isA<WebSocketException>()),
    );

    final resourceCalls = await _waitForMethodCalls(
      calls,
      methodRumAddResource,
      expectedCount: 1,
    );
    await _settleMethodCalls();
    expect(
      calls.where((call) => call.method == methodRumAddResource),
      hasLength(1),
    );

    final payload = _argumentsOf(resourceCalls.single);
    expect(payload['resourceType'], 'websocket');
    expect(payload['webSocketHandshake'], isTrue);
    expect(payload['webSocketHandshakeState'], 'failed');
    expect(payload['resourceStatus'], HttpStatus.switchingProtocols);
    expect(payload['forceNetworkError'], isTrue);
    expect(payload.containsKey('responseBody'), isFalse);
    expect(payload.containsKey('resourceSize'), isFalse);
  });

  test('FTWebSocket.connect reports a closed custom client as failed',
      () async {
    await _enableWebSocketCollection();
    final customClient = HttpClient();
    customClient.close(force: true);

    await expectLater(
      FTWebSocket.connect(
        'ws://127.0.0.1:1/socket',
        customClient: customClient,
      ),
      throwsA(anything),
    );

    final resourceCalls = await _waitForMethodCalls(
      calls,
      methodRumAddResource,
      expectedCount: 1,
    );
    await _settleMethodCalls();
    expect(
      calls.where((call) => call.method == methodRumAddResource),
      hasLength(1),
    );

    final payload = _argumentsOf(resourceCalls.single);
    expect(payload['resourceType'], 'websocket');
    expect(payload['webSocketHandshake'], isTrue);
    expect(payload['webSocketHandshakeState'], 'failed');
    expect(payload['forceNetworkError'], isTrue);
    expect(payload['errorMessage'], isNotEmpty);
    expect(Uri.parse(payload['url'] as String).scheme, 'http');
  });
}

Future<void> _enableWebSocketCollection() {
  return FTRUMManager().setConfig(
    enableUserResource: true,
    enableWebSocketResource: true,
  );
}

Map<String, dynamic> _argumentsOf(MethodCall call) {
  return Map<String, dynamic>.from(call.arguments as Map);
}

void _expectSuccessfulWebSocketPayload(Map<String, dynamic> payload) {
  expect(Uri.parse(payload['url'] as String).scheme, 'http');
  expect(payload['resourceType'], 'websocket');
  expect(payload['webSocketHandshake'], isTrue);
  expect(payload['webSocketHandshakeState'], 'success');
  expect(payload['resourceStatus'], HttpStatus.switchingProtocols);
  expect(payload.containsKey('responseBody'), isFalse);
  expect(payload.containsKey('resourceSize'), isFalse);
}

Future<List<MethodCall>> _waitForMethodCalls(
  List<MethodCall> calls,
  String method, {
  required int expectedCount,
}) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    final matchingCalls =
        calls.where((call) => call.method == method).toList(growable: false);
    if (matchingCalls.length >= expectedCount) {
      return matchingCalls;
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  throw TestFailure(
    'Timed out waiting for $expectedCount $method call(s). Calls: '
    '${calls.map((call) => call.method).toList()}',
  );
}

Future<void> _settleMethodCalls() {
  return Future<void>.delayed(const Duration(milliseconds: 20));
}

class _EchoWebSocketServer {
  _EchoWebSocketServer._();

  late final HttpServer _server;
  final Set<WebSocket> _sockets = <WebSocket>{};

  String get webSocketUrl => 'ws://127.0.0.1:${_server.port}/socket';

  static Future<_EchoWebSocketServer> start() async {
    final value = _EchoWebSocketServer._();
    value._server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    value._server.listen(value._handleRequest);
    return value;
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final socket = await WebSocketTransformer.upgrade(request);
    _sockets.add(socket);
    socket.listen(
      (message) => socket.add('echo:$message'),
      onDone: () => _sockets.remove(socket),
      onError: (_) => _sockets.remove(socket),
    );
  }

  Future<void> close() async {
    for (final socket in _sockets.toList(growable: false)) {
      await socket.close();
    }
    _sockets.clear();
    await _server.close(force: true);
  }
}

class _CountingHttpOverrides extends HttpOverrides {
  int createHttpClientCount = 0;
  int findProxyCount = 0;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    createHttpClientCount++;
    return super.createHttpClient(context);
  }

  @override
  String findProxyFromEnvironment(
    Uri url,
    Map<String, String>? environment,
  ) {
    findProxyCount++;
    return 'DIRECT';
  }
}

class _InvalidAcceptWebSocketServer {
  _InvalidAcceptWebSocketServer._();

  late final ServerSocket _server;
  final Set<Socket> _sockets = <Socket>{};

  String get webSocketUrl => 'ws://127.0.0.1:${_server.port}/socket';

  static Future<_InvalidAcceptWebSocketServer> start() async {
    final value = _InvalidAcceptWebSocketServer._();
    value._server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    value._server.listen(value._handleSocket);
    return value;
  }

  void _handleSocket(Socket socket) {
    _sockets.add(socket);
    final request = StringBuffer();
    var responded = false;
    socket.listen(
      (bytes) {
        request.write(latin1.decode(bytes, allowInvalid: true));
        if (!responded && request.toString().contains('\r\n\r\n')) {
          responded = true;
          socket.write(
            'HTTP/1.1 101 Switching Protocols\r\n'
            'Connection: Upgrade\r\n'
            'Upgrade: websocket\r\n'
            'Sec-WebSocket-Accept: AAAAAAAAAAAAAAAAAAAAAAAAAAA=\r\n'
            '\r\n',
          );
        }
      },
      onDone: () => _sockets.remove(socket),
      onError: (_) => _sockets.remove(socket),
    );
  }

  Future<void> close() async {
    for (final socket in _sockets.toList(growable: false)) {
      socket.destroy();
    }
    _sockets.clear();
    await _server.close();
  }
}

class _NetworkTestWidgetsFlutterBinding
    extends AutomatedTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}
