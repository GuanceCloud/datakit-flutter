import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ft_mobile_agent_flutter/const.dart';
import 'package:ft_mobile_agent_flutter/ft_http_override_config.dart';
import 'package:ft_mobile_agent_flutter/ft_mobile_agent_flutter.dart';
import 'package:http/io_client.dart';

/// flutter test --coverage
/// genhtml coverage/lcov.info -o coverage/html
///
/// report: coverage/html/lib/index.html
const initRouteName = "/";
const nextRouteName = "next_route";

const requestUrl = "https://docs.truewatch.com/";
const fakeToken = "fakeToken";

void main() {
  const MethodChannel channel = MethodChannel('ft_mobile_agent_flutter');

  TestWidgetsFlutterBinding.ensureInitialized();

  const List<String> list = [
    methodConfig,
    methodSetDatakitUrl,
    methodSetDatawayUrl,
    methodUpdateRemoteConfig,
    methodUpdateRemoteConfigWithMiniUpdateInterval,
    methodBindUser,
    methodUnbindUser,
    methodLogConfig,
    methodLogging,
    methodLoggingWithStatusString,
    methodRumConfig,
    methodRumStartAction,
    methodRumAddAction,
    methodRumCreateView,
    methodRumStartView,
    methodRumStopView,
    methodRumAddError,
    methodRumAddLongTask,
    methodRumStartResource,
    methodRumStopResource,
    methodRumAddResource,
    methodTraceConfig,
    methodGetTraceGetHeader,
  ];
  Map<String, bool> callResult = {};
  List<MethodCall> calls = [];

  setUp(() async {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
      calls.add(methodCall);
      switch (methodCall.method) {
        case methodConfig:
        case methodSetDatakitUrl:
        case methodSetDatawayUrl:
        case methodBindUser:
        case methodUnbindUser:
        case methodLogConfig:
        case methodLogging:
        case methodLoggingWithStatusString:
        case methodRumConfig:
        case methodRumStartAction:
        case methodRumAddAction:
        case methodRumCreateView:
        case methodRumStopView:
        case methodRumAddError:
        case methodRumAddLongTask:
        case methodRumStartResource:
        case methodRumStopResource:
        case methodRumAddResource:
        case methodTraceConfig:
        case methodGetTraceGetHeader:
          callResult[methodCall.method] = true;
          return null;
        case methodRumStartView:
          callResult[methodCall.method] = true;
          return (methodCall.arguments as Map)['isAutomatic'] == true
              ? 'native-view-${calls.length}'
              : null;
        case methodUpdateRemoteConfig:
        case methodUpdateRemoteConfigWithMiniUpdateInterval:
          callResult[methodCall.method] = true;
          return <String, dynamic>{
            'triggerType': 'manual',
            'success': true,
            'platform': 'android',
            'timestamp': 1,
          };
        default:
          return null;
      }
    });
  });

  test('Invoke All Channel ', () async {
    await FTMobileFlutter.sdkConfig(datakitUrl: requestUrl);
    await FTMobileFlutter.sdkConfig(
        datawayUrl: requestUrl, cliToken: fakeToken);
    await FTMobileFlutter.setDatakitURL(requestUrl);
    await FTMobileFlutter.setDatawayURL(requestUrl, fakeToken);
    await FTMobileFlutter.updateRemoteConfig();
    await FTMobileFlutter.updateRemoteConfigWithMiniUpdateInterval(0);
    await FTMobileFlutter.bindRUMUserData("userid");
    await FTMobileFlutter.unbindRUMUserData();

    await FTLogger().logConfig();
    await FTLogger().logging("content", FTLogStatus.info);
    await FTLogger().loggingWithStatusString("content", "custom");

    await FTRUMManager().setConfig();
    await FTRUMManager().startAction("click action", "click");
    await FTRUMManager().addAction("click action", "click");
    await FTRUMManager().createView("viewName", 1000);
    await FTRUMManager().starView("viewName");
    await FTRUMManager().stopView();
    await FTRUMManager().addCustomError("stack", "message");
    await FTRUMManager().addLongTask("stack", 1000000);
    await FTRUMManager().startResource("key");
    await FTRUMManager().stopResource("key");
    await FTRUMManager().addResource(
        key: "key",
        url: requestUrl,
        httpMethod: "post",
        requestHeader: {},
        metrics: const FTRUMResourceMetrics(duration: 10));

    await FTTracer().setConfig();
    await FTTracer().getTraceHeader(requestUrl, key: "key");

    for (final element in list) {
      expect(callResult[element], true);
    }
  });

  test('sdkConfig passes DataFilter options', () async {
    final dataFilters = <String, List<String>>{
      'logging': <String>[
        "{ source in ['custom_log'] and message in ['drop'] }",
      ],
      'rum': <String>[
        "{ source in ['view'] and view_name in ['drop'] }",
      ],
    };

    await FTMobileFlutter.sdkConfig(
      datakitUrl: requestUrl,
      enableDataFilter: false,
      dataFilters: dataFilters,
    );

    final call = calls.singleWhere(
      (call) => call.method == methodConfig,
    );
    expect(call.arguments['enableDataFilter'], false);
    expect(call.arguments['dataFilters'], dataFilters);
  });

  test('sdkConfig passes Android CacheSize and FileStore options', () async {
    await FTMobileFlutter.sdkConfig(
      datakitUrl: requestUrl,
      enableLimitWithCacheSize: true,
      cacheLimit: 60 * 1024 * 1024,
      cacheDiscard: FTCacheDiscard.discardOldest,
      enableFileDataStore: true,
      needTransformOldCache: true,
      fileDataStoreShadow: false,
    );

    final call = calls.singleWhere(
      (call) => call.method == methodConfig,
    );
    expect(call.arguments['enableLimitWithCacheSize'], true);
    expect(call.arguments['cacheLimit'], 60 * 1024 * 1024);
    expect(call.arguments['cacheDiscard'], FTCacheDiscard.discardOldest.index);
    expect(call.arguments['enableFileDataStore'], true);
    expect(call.arguments['needTransformOldCache'], true);
    expect(call.arguments['fileDataStoreShadow'], false);
  });

  test('rumConfig passes iOS native SwiftUI view option', () async {
    await FTRUMManager().setConfig(
      iOSAppId: 'ios-app-id',
      enableNativeUserView: true,
      enableNativeSwiftUIUserView: true,
    );

    final call = calls.singleWhere(
      (call) => call.method == methodRumConfig,
    );
    expect(call.arguments['enableUserView'], true);
    expect(call.arguments['enableNativeSwiftUIUserView'], true);
  });

  test('addResource passes resource metadata options', () async {
    await FTRUMManager().addResource(
      key: 'resource-key',
      url: requestUrl,
      httpMethod: 'GET',
      requestHeader: {'content-length': '12'},
      responseHeader: {'content-type': 'application/javascript'},
      resourceStatus: 200,
      resourceSize: 345,
      resourceType: 'js',
      metrics: const FTRUMResourceMetrics(
        requestSize: 123,
        resourceHttpProtocol: 'http/1.1',
        reusedConnection: true,
      ),
    );

    final call = calls.singleWhere(
      (call) => call.method == methodRumAddResource,
    );
    expect(call.arguments['resourceType'], 'js');
    expect(call.arguments['resourceSize'], 345);
    expect(call.arguments['metrics']['requestSize'], 123);
    expect(call.arguments['metrics']['resourceHttpProtocol'], 'http/1.1');
    expect(call.arguments['metrics']['reusedConnection'], true);
    expect(call.arguments['metrics']['connectionReuse'], true);
  });

  test('addResource passes WebSocket handshake metadata', () async {
    await FTRUMManager().addResource(
      key: 'websocket-resource-key',
      url: 'https://example.com/socket',
      httpMethod: 'GET',
      requestHeader: const <String, Object?>{},
      responseHeader: const <String, Object?>{},
      responseBody: null,
      resourceStatus: 101,
      resourceSize: null,
      resourceType: 'websocket',
      webSocketHandshake: true,
      webSocketHandshakeState: 'failed',
      errorMessage: 'invalid handshake response',
      errorStack: 'protocol validation failed',
      forceNetworkError: true,
    );

    final call = calls.singleWhere(
      (call) => call.method == methodRumAddResource,
    );
    expect(call.arguments['resourceType'], 'websocket');
    expect(call.arguments['webSocketHandshake'], true);
    expect(call.arguments['webSocketHandshakeState'], 'failed');
    expect(call.arguments['errorMessage'], 'invalid handshake response');
    expect(call.arguments['errorStack'], 'protocol validation failed');
    expect(call.arguments['forceNetworkError'], true);
    expect(call.arguments, isNot(contains('responseBody')));
    expect(call.arguments, isNot(contains('resourceSize')));
  });

  test('Http auto resource collection passes metadata options', () async {
    const responseBody = 'console.log(1);';
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() async {
      await server.close(force: true);
      FTHttpOverrideConfig.global.traceResource = false;
    });
    server.listen((request) async {
      request.response.headers.contentType =
          ContentType('application', 'javascript');
      request.response.contentLength = responseBody.length;
      request.response.write(responseBody);
      await request.response.close();
    });

    await FTRUMManager().setConfig(enableUserResource: true);
    final httpClient = IOClient(FTHttpClient(_createRealHttpClient()));
    addTearDown(httpClient.close);

    final response = await httpClient.get(
      Uri.parse('http://127.0.0.1:${server.port}/script.js'),
    );
    expect(response.statusCode, 200);

    final call = calls.lastWhere(
      (call) => call.method == methodRumAddResource,
    );
    expect(call.arguments['resourceType'], 'js');
    expect(call.arguments['resourceSize'], responseBody.length);
    expect(call.arguments['metrics']['requestSize'], greaterThan(0));
    expect(call.arguments['metrics']['resourceHttpProtocol'], 'http/1.1');
    expect(call.arguments['metrics']['reusedConnection'], false);
    expect(call.arguments['metrics']['connectionReuse'], false);
  });

  test('Http auto resource collection marks reused connection', () async {
    const responseBody = 'reused connection';
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() async {
      await server.close(force: true);
      FTHttpOverrideConfig.global.traceResource = false;
    });
    server.listen((request) async {
      request.response.headers.contentType = ContentType.text;
      request.response.contentLength = responseBody.length;
      request.response.write(responseBody);
      await request.response.close();
    });

    await FTRUMManager().setConfig(enableUserResource: true);
    final innerClient = _createRealHttpClient()..maxConnectionsPerHost = 1;
    final httpClient = IOClient(FTHttpClient(innerClient));
    addTearDown(httpClient.close);

    final uri = Uri.parse('http://127.0.0.1:${server.port}/reused');
    final firstResponse = await httpClient.get(uri);
    final secondResponse = await httpClient.get(uri);

    expect(firstResponse.statusCode, 200);
    expect(secondResponse.statusCode, 200);

    final addResourceCalls = calls
        .where((call) => call.method == methodRumAddResource)
        .toList(growable: false);
    expect(addResourceCalls, hasLength(2));
    expect(
        addResourceCalls.first.arguments['metrics']['reusedConnection'], false);
    expect(
        addResourceCalls.last.arguments['metrics']['reusedConnection'], true);
    expect(addResourceCalls.last.arguments['metrics']['connectionReuse'], true);
  });

  test("Http Request Test", () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.write('ok');
      await request.response.close();
    });
    addTearDown(() async {
      await server.close(force: true);
      FTHttpOverrideConfig.global.traceResource = false;
      FTHttpOverrideConfig.global.traceHeader = false;
    });
    await FTRUMManager().setConfig(enableUserResource: true);
    await FTTracer().setConfig(enableAutoTrace: true);
    var httpClient = IOClient(FTHttpClient(_createRealHttpClient()));

    addTearDown(httpClient.close);
    final response =
        await httpClient.get(Uri.parse('http://127.0.0.1:${server.port}/test'));
    expect(response.statusCode, 200);

    expect(callResult[methodTraceConfig], true);
    expect(callResult[methodGetTraceGetHeader], true);
    expect(callResult[methodRumStartResource], true);
    expect(callResult[methodRumStopResource], true);
    expect(callResult[methodRumAddResource], true);
  });

  test('addLongTask passes duration in nanoseconds', () async {
    await FTRUMManager().addLongTask("flutter_manual_long_task", 123000000);

    final call = calls.singleWhere(
      (call) => call.method == methodRumAddLongTask,
    );
    expect(call.arguments['stack'], 'flutter_manual_long_task');
    expect(call.arguments['duration'], 123000000);
  });

  test("LifeCycle Test", () async {
    final monitor = FTLifeRecycleMonitor.instance;
    await monitor.resetForTesting();
    await monitor.showRoute('lifecycle-view');
    calls.clear();
    WidgetsBinding.instance
        .handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await monitor.pendingTransitions;
    expect(calls.last.method, methodRumStopView);
    WidgetsBinding.instance
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await monitor.pendingTransitions;
    expect(calls.last.method, methodRumStartView);
    expect(calls.last.arguments['viewName'], 'lifecycle-view');
    final count = calls.length;
    WidgetsBinding.instance
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await monitor.pendingTransitions;
    expect(calls.length, count);
    await monitor.resetForTesting();
  });

  testWidgets("Route Test", (widgetTester) async {
    await _buildRouteTestWidget(widgetTester);
    expect(callResult[methodRumStartView], true);
    expect(callResult[methodRumStopView], true);
  });

  testWidgets("Action Test", (widgetTester) async {
    await _buildActionTestWidget(widgetTester);
    expect(callResult[methodRumStartAction], true);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (null));
  });
}

HttpClient _createRealHttpClient() {
  return _RealHttpOverrides().createHttpClient(null);
}

class _RealHttpOverrides extends HttpOverrides {}

Future<void> _buildRouteTestWidget(
  WidgetTester tester,
) async {
  await tester.pumpWidget(MaterialApp(
    navigatorObservers: [
      FTRouteObserver(),
    ],
    initialRoute: initRouteName,
    routes: {
      initRouteName: (context) => const MainPage(),
      nextRouteName: (context) => Container(),
    },
  ));
  var button = find.text('Navigate');

  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> _buildActionTestWidget(WidgetTester tester) async {
  await tester.pumpWidget(MaterialApp(
    initialRoute: initRouteName,
    routes: {
      initRouteName: (context) => const MainPage(),
    },
  ));
  var button = find.text('Click');

  await tester.tap(button);
  await tester.pumpAndSettle();
}

class MainPage extends StatelessWidget {
  const MainPage({
    Key? key,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Material(
      child: Column(
        children: [
          TextButton(
              onPressed: () {
                FTRUMManager().startAction("Action Name", "action_type");
              },
              child: const Text("Click")),
          TextButton(
            onPressed: () => Navigator.of(context).pushNamed(nextRouteName),
            child: const Text('Navigate'),
          )
        ],
      ),
    );
  }
}
