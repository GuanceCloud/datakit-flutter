import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ft_mobile_agent_flutter/const.dart';
import 'package:ft_mobile_agent_flutter/ft_mobile_agent_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() async {
    await FTLifeRecycleMonitor.instance.resetForTesting();
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == methodRumStartView ? 'view-${calls.length}' : null;
    });
  });
  tearDown(() async {
    await FTLifeRecycleMonitor.instance.resetForTesting();
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('View timing rules do not expose Flutter configuration fields',
      () async {
    await FTRUMManager().setConfig();
    expect(
        (calls.last.arguments as Map)
            .containsKey('enableInteractionToNextViewTime'),
        false);
    expect(
        (calls.last.arguments as Map)
            .containsKey('networkSettledResourcePredicate'),
        false);
  });

  test(
      'loading duration preserves exact nanoseconds and rejects negative values',
      () async {
    await FTRUMManager().updateViewLoadingTime(123456789);
    expect(calls.single.method, methodRumUpdateViewLoadingTime);
    expect(calls.single.arguments['duration'], 123456789);
    await expectLater(
        FTRUMManager().updateViewLoadingTime(-1), throwsArgumentError);
    expect(calls, hasLength(1));
  });

  test(
      'route transitions serialize a delayed start and stop its exact identifier',
      () async {
    final started = Completer<String>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == methodRumStartView) {
        return call.arguments['viewName'] == 'A' ? started.future : 'view-B';
      }
      return null;
    });
    final first = FTLifeRecycleMonitor.instance.showRoute('A');
    await Future<void>.delayed(Duration.zero);
    final second = FTLifeRecycleMonitor.instance.showRoute('B');
    expect(calls, hasLength(1));
    started.complete('view-A');
    await Future.wait([first, second]);
    expect(calls.map((c) => c.method),
        [methodRumStartView, methodRumStopView, methodRumStartView]);
    expect(calls[1].arguments['viewId'], 'view-A');
    expect(calls[2].arguments['viewName'], 'B');
    expect(calls[2].arguments['isAutomatic'], true);
    FTLifeRecycleMonitor.instance
        .didChangeAppLifecycleState(AppLifecycleState.paused);
    await FTLifeRecycleMonitor.instance.pendingTransitions;
    expect(calls.last.arguments['viewId'], 'view-B');
    final count = calls.length;
    FTLifeRecycleMonitor.instance
        .didChangeAppLifecycleState(AppLifecycleState.paused);
    await FTLifeRecycleMonitor.instance.pendingTransitions;
    expect(calls, hasLength(count));
  });

  test('iOS retires a late start acknowledgement before restarting by ID',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final started = Completer<String>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == methodRumStartView) {
        return calls.length == 1 ? started.future : 'foreground-view';
      }
      return null;
    });
    final monitor = FTLifeRecycleMonitor.instance;
    final first = monitor.showRoute('A');
    await Future<void>.delayed(Duration.zero);
    monitor.didChangeAppLifecycleState(AppLifecycleState.paused);
    started.complete('initial-view');
    await first;
    await monitor.pendingTransitions;
    expect(calls.map((c) => c.method), [methodRumStartView, methodRumStopView]);
    expect(calls.last.arguments['viewId'], 'initial-view');
    monitor.didChangeAppLifecycleState(AppLifecycleState.paused);
    await monitor.showRoute('B');
    expect(calls, hasLength(2));
    monitor.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await monitor.pendingTransitions;
    expect(calls.last.arguments['viewName'], 'B');
    expect(calls, hasLength(3));
    await monitor.showRoute(null);
    expect(calls.last.method, methodRumStopView);
    expect(calls.last.arguments['viewId'], 'foreground-view');
  });

  test('a missing native View ID never stops an unrelated current View',
      () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    final monitor = FTLifeRecycleMonitor.instance;
    await monitor.showRoute('unstarted');
    await monitor.showRoute(null);
    expect(calls.map((c) => c.method), [methodRumStartView]);
  });
}
