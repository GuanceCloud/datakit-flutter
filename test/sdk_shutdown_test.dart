import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ft_mobile_agent_flutter/const.dart';
import 'package:ft_mobile_agent_flutter/ft_mobile_agent_flutter.dart';
import 'package:ft_mobile_agent_flutter/ft_mobile_agent_flutter_internal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final events = <String>[];

  setUp(() {
    FTSdkLifecycle.registerSessionReplayShutdown(null);
    events.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == methodShutDown) events.add('native-core-stopped');
      return null;
    });
    messenger.setMockMethodCallHandler(
        const MethodChannel('ft_session_replay_flutter/lifecycle'),
        (call) async {
      fail('Core must not use a MethodChannel to call Dart Replay cleanup');
    });
  });

  tearDown(() {
    FTSdkLifecycle.registerSessionReplayShutdown(null);
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(
        const MethodChannel('ft_session_replay_flutter/lifecycle'), null);
  });

  test('Core shuts down without a Replay registration', () async {
    await FTMobileFlutter.shutDown();
    expect(events, ['native-core-stopped']);
  });

  test('Core awaits registered Dart cleanup before native shutdown', () async {
    final entered = Completer<void>();
    final cleaned = Completer<void>();
    FTSdkLifecycle.registerSessionReplayShutdown(() async {
      entered.complete();
      await cleaned.future;
      events.add('replay-cleaned');
    });
    final shutdown = FTMobileFlutter.shutDown();
    await entered.future;
    expect(events, isEmpty);
    cleaned.complete();
    await shutdown;
    expect(events, ['replay-cleaned', 'native-core-stopped']);
  });

  test('concurrent shutdown callers await the same cleanup and native stop',
      () async {
    final entered = Completer<void>();
    final cleaned = Completer<void>();
    final stopped = Completer<void>();
    var cleanupCount = 0;
    var finished = 0;
    FTSdkLifecycle.registerSessionReplayShutdown(() async {
      cleanupCount++;
      entered.complete();
      await cleaned.future;
      events.add('replay-cleaned');
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      events.add('native-core-stopping');
      await stopped.future;
      events.add('native-core-stopped');
      return null;
    });
    final first = FTMobileFlutter.shutDown().then((_) => finished++);
    await entered.future;
    final second = FTMobileFlutter.shutDown().then((_) => finished++);
    expect(cleanupCount, 1);
    expect(finished, 0);
    cleaned.complete();
    await Future<void>.delayed(Duration.zero);
    expect(events, ['replay-cleaned', 'native-core-stopping']);
    expect(finished, 0);
    stopped.complete();
    await Future.wait([first, second]);
    expect(finished, 2);
    expect(events,
        ['replay-cleaned', 'native-core-stopping', 'native-core-stopped']);
  });

  test('cleanup failure still closes native Core and permits retry', () async {
    FTSdkLifecycle.registerSessionReplayShutdown(() async {
      throw StateError('cleanup failed');
    });
    await expectLater(FTMobileFlutter.shutDown(), throwsStateError);
    expect(events, ['native-core-stopped']);
    FTSdkLifecycle.registerSessionReplayShutdown(null);
    await FTMobileFlutter.shutDown();
    expect(events, ['native-core-stopped', 'native-core-stopped']);
  });

  test('native shutdown failure is surfaced and a later shutdown can retry',
      () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      events.add('native-core-stopping');
      throw PlatformException(code: 'NATIVE_SHUTDOWN_FAILED');
    });
    await expectLater(
        FTMobileFlutter.shutDown(), throwsA(isA<PlatformException>()));
    messenger.setMockMethodCallHandler(channel, (call) async {
      events.add('native-core-stopped');
      return null;
    });
    await FTMobileFlutter.shutDown();
    expect(events, ['native-core-stopping', 'native-core-stopped']);
  });
}
