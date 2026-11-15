import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ft_mobile_agent_flutter/const.dart';
import 'package:ft_mobile_agent_flutter/ft_mobile_agent_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final monitor = FTLifeRecycleMonitor.instance;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  var starts = 0;

  Future<Object?> handle(MethodCall call) {
    calls.add(call);
    if (call.method == methodRumStartView) {
      return SynchronousFuture('${call.arguments['viewName']}-${++starts}');
    }
    return SynchronousFuture(null);
  }

  setUp(() async {
    await monitor.resetForTesting();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    starts = 0;
    calls.clear();
    messenger.setMockMethodCallHandler(channel, handle);
  });

  tearDown(() async {
    await monitor.resetForTesting();
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('navigation before RUM readiness has no unhandled error and can recover',
      () async {
    final errors = <Object>[];
    var ready = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == methodRumStartView) {
        if (!ready) throw PlatformException(code: 'RUM_NOT_READY');
        return 'ready-view';
      }
      return null;
    });
    final observer = FTRouteObserver();
    final first = PageRouteBuilder<void>(
        settings: const RouteSettings(name: 'early'),
        pageBuilder: (_, __, ___) => const SizedBox());
    runZonedGuarded(() => observer.didPush(first, null),
        (error, stack) => errors.add(error));
    await monitor.pendingTransitions;
    await Future<void>.delayed(Duration.zero);
    expect(errors, isEmpty);
    ready = true;
    await observer.sendScreenView(
        PageRouteBuilder<void>(
            settings: const RouteSettings(name: 'ready'),
            pageBuilder: (_, __, ___) => const SizedBox()),
        first);
    expect(
        calls.map((c) => c.method), [methodRumStartView, methodRumStartView]);
    await monitor.showRoute(null);
    expect(calls.last.arguments['viewId'], 'ready-view');
  });

  test('automatic stop tolerates RUM shutdown and later starts a new View',
      () async {
    await monitor.showRoute('A');
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == methodRumStopView) {
        calls.add(call);
        throw PlatformException(code: 'RUM_NOT_READY');
      }
      return handle(call);
    });
    await monitor.showRoute('B');
    expect(calls.map((c) => c.method),
        [methodRumStartView, methodRumStopView, methodRumStartView]);
    expect(calls.last.arguments['viewName'], 'B');
    messenger.setMockMethodCallHandler(channel, handle);
    await monitor.showRoute(null);
    expect(calls.last.arguments['viewId'], 'B-2');
  });

  test('unexpected native errors remain visible and do not block later routes',
      () async {
    final reports = <FlutterErrorDetails>[];
    final previousHandler = FlutterError.onError;
    FlutterError.onError = reports.add;
    try {
      messenger.setMockMethodCallHandler(channel, (_) async {
        throw PlatformException(code: 'UNEXPECTED_FAILURE');
      });
      await expectLater(
          monitor.showRoute('A'),
          throwsA(isA<PlatformException>()
              .having((error) => error.code, 'code', 'UNEXPECTED_FAILURE')));
      await monitor.pendingTransitions;
      expect(reports, hasLength(1));
      expect((reports.single.exception as PlatformException).code,
          'UNEXPECTED_FAILURE');
      messenger.setMockMethodCallHandler(channel, handle);
      await monitor.showRoute('B');
      expect(calls.single.arguments['viewName'], 'B');
    } finally {
      FlutterError.onError = previousHandler;
    }
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('$platform suppresses a queued route after pause and retires late IDs',
        () async {
      debugDefaultTargetPlatformOverride = platform;
      final firstAck = Completer<String>();
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == methodRumStartView &&
            call.arguments['viewName'] == 'A') {
          calls.add(call);
          return firstAck.future;
        }
        return handle(call);
      });
      final a = monitor.showRoute('A');
      await Future<void>.delayed(Duration.zero);
      final b = monitor.showRoute('B');
      monitor.didChangeAppLifecycleState(AppLifecycleState.paused);
      firstAck.complete('late-A');
      await Future.wait([a, b]);
      await monitor.pendingTransitions;

      expect(
          calls.map((c) => c.method), [methodRumStartView, methodRumStopView]);
      expect(calls.last.arguments['viewId'], 'late-A');
      monitor.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await monitor.pendingTransitions;
      expect(calls.last.method, methodRumStartView);
      expect(calls.last.arguments['viewName'], 'B');
      expect(calls, hasLength(3));
    });

    test('$platform rapid pause and resume start the final route only once',
        () async {
      debugDefaultTargetPlatformOverride = platform;
      final firstAck = Completer<String>();
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == methodRumStartView &&
            call.arguments['viewName'] == 'A') {
          calls.add(call);
          return firstAck.future;
        }
        return handle(call);
      });
      final a = monitor.showRoute('A');
      await Future<void>.delayed(Duration.zero);
      final b = monitor.showRoute('B');
      monitor.didChangeAppLifecycleState(AppLifecycleState.paused);
      monitor.didChangeAppLifecycleState(AppLifecycleState.resumed);
      firstAck.complete('old-A');
      await Future.wait([a, b]);
      await monitor.pendingTransitions;

      expect(calls.map((c) => c.method),
          [methodRumStartView, methodRumStopView, methodRumStartView]);
      expect(calls[1].arguments['viewId'], 'old-A');
      expect(calls.last.arguments['viewName'], 'B');
      await monitor.showRoute(null);
      expect(calls.last.arguments['viewId'], 'B-1');
    });

    test('$platform a delayed stop cannot start the next View in background',
        () async {
      debugDefaultTargetPlatformOverride = platform;
      await monitor.showRoute('A');
      final stopped = Completer<void>();
      messenger.setMockMethodCallHandler(channel, (call) async {
        final result = await handle(call);
        if (call.method == methodRumStopView) await stopped.future;
        return result;
      });
      final b = monitor.showRoute('B');
      await Future<void>.delayed(Duration.zero);
      monitor.didChangeAppLifecycleState(AppLifecycleState.paused);
      stopped.complete();
      await b;
      await monitor.pendingTransitions;

      expect(
          calls.map((c) => c.method), [methodRumStartView, methodRumStopView]);
      expect(calls.last.arguments['viewId'], 'A-1');
      monitor.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await monitor.pendingTransitions;
      expect(calls.last.arguments['viewName'], 'B');
    });
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('$platform acknowledged Views stop by ID once on pause and restart',
        () async {
      debugDefaultTargetPlatformOverride = platform;
      await monitor.showRoute('A');
      monitor.didChangeAppLifecycleState(AppLifecycleState.paused);
      monitor.didChangeAppLifecycleState(AppLifecycleState.paused);
      await monitor.pendingTransitions;
      expect(
          calls.map((c) => c.method), [methodRumStartView, methodRumStopView]);
      expect(calls.last.arguments['viewId'], 'A-1');
      expect(calls.last.arguments['isAutomatic'], true);
      monitor.didChangeAppLifecycleState(AppLifecycleState.resumed);
      monitor.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await monitor.pendingTransitions;
      expect(calls.map((c) => c.method),
          [methodRumStartView, methodRumStopView, methodRumStartView]);
      expect(calls.last.arguments['viewName'], 'A');
      await monitor.showRoute(null);
      expect(calls.last.method, methodRumStopView);
      expect(calls.last.arguments['viewId'], 'A-2');
    });
  }

  void navigationTest(String name, Future<void> Function(WidgetTester) body) {
    testWidgets(name, (tester) async {
      try {
        // Channel completions can originate outside the widget fake-async zone.
        await tester.runAsync(() => body(tester));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  PageRoute<void> page(String name) => PageRouteBuilder<void>(
        settings: RouteSettings(name: name),
        pageBuilder: (_, __, ___) => const SizedBox(),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      );

  Future<NavigatorState> mount(WidgetTester tester, FTRouteObserver observer,
      PageRoute<void> initial) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      navigatorObservers: [observer],
      onGenerateInitialRoutes: (_) => [initial],
      onGenerateRoute: (settings) => page(settings.name ?? 'unnamed'),
    ));
    await tester.pumpAndSettle();
    await monitor.pendingTransitions;
    return key.currentState!;
  }

  navigationTest(
      'removing the current route stops its ID and restarts the revealed route',
      (tester) async {
    final a = page('A');
    final b = page('B');
    final navigator = await mount(tester, FTRouteObserver(), a);
    navigator.push(b);
    await tester.pumpAndSettle();
    await monitor.pendingTransitions;
    calls.clear();

    navigator.removeRoute(b);
    await tester.pumpAndSettle();
    await monitor.pendingTransitions;
    expect(calls.map((c) => c.method), [methodRumStopView, methodRumStartView]);
    expect(calls[0].arguments['viewId'], 'B-2');
    expect(calls[1].arguments['viewName'], 'A');
    await monitor.showRoute(null);
    expect(calls.last.arguments['viewId'], 'A-3');
  });

  navigationTest('replacing a lower route preserves the visible View until pop',
      (tester) async {
    final a = page('A');
    final b = page('B');
    final navigator = await mount(tester, FTRouteObserver(), a);
    navigator.push(b);
    await tester.pumpAndSettle();
    await monitor.pendingTransitions;
    calls.clear();

    navigator.replace(oldRoute: a, newRoute: page('C'));
    await tester.pumpAndSettle();
    await monitor.pendingTransitions;
    expect(calls, isEmpty);
    navigator.pop();
    await tester.pumpAndSettle();
    await monitor.pendingTransitions;
    expect(calls.map((c) => c.method), [methodRumStopView, methodRumStartView]);
    expect(calls[0].arguments['viewId'], 'B-2');
    expect(calls[1].arguments['viewName'], 'C');
  });

  navigationTest('removing a lower route does not restart the current View',
      (tester) async {
    final a = page('A');
    final navigator = await mount(tester, FTRouteObserver(), a);
    navigator.push(page('B'));
    await tester.pumpAndSettle();
    await monitor.pendingTransitions;
    calls.clear();
    navigator.removeRoute(a);
    await tester.pumpAndSettle();
    await monitor.pendingTransitions;
    expect(calls, isEmpty);
    await monitor.showRoute(null);
    expect(calls.single.arguments['viewId'], 'B-2');
  });

  navigationTest(
      'replacing the current route starts its replacement with a new ID',
      (tester) async {
    final navigator = await mount(tester, FTRouteObserver(), page('A'));
    calls.clear();
    navigator.pushReplacement(page('B'));
    await tester.pumpAndSettle();
    await monitor.pendingTransitions;
    expect(calls.map((c) => c.method), [methodRumStopView, methodRumStartView]);
    expect(calls[0].arguments['viewId'], 'A-1');
    expect(calls[1].arguments['viewName'], 'B');
  });

  navigationTest('same-named Route instances get separate View lifecycles',
      (tester) async {
    final a = page('same');
    final observer = FTRouteObserver();
    final navigator = await mount(tester, observer, a);
    calls.clear();
    observer.didPush(a, null);
    await monitor.pendingTransitions;
    expect(calls, isEmpty);
    navigator.push(page('same'));
    await tester.pumpAndSettle();
    await monitor.pendingTransitions;
    expect(calls[0].arguments['viewId'], 'same-1');
    expect(calls[1].arguments['viewName'], 'same');
    calls.clear();
    navigator.pop();
    await tester.pumpAndSettle();
    await monitor.pendingTransitions;
    expect(calls[0].arguments['viewId'], 'same-2');
    await monitor.showRoute(null);
    expect(calls.last.arguments['viewId'], 'same-3');
  });

  navigationTest('filtered Dialog routes preserve the underlying View ID',
      (tester) async {
    final navigator =
        await mount(tester, FTDialogRouteFilterObserver(), page('A'));
    calls.clear();
    navigator.push(DialogRoute<void>(
      context: navigator.context,
      builder: (_) => const SizedBox(),
    ));
    await tester.pumpAndSettle();
    await monitor.pendingTransitions;
    navigator.pop();
    await tester.pumpAndSettle();
    await monitor.pendingTransitions;
    expect(calls, isEmpty);
    await monitor.showRoute(null);
    expect(calls.single.arguments['viewId'], 'A-1');
  });
}
