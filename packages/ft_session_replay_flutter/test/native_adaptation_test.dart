import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ft_mobile_agent_flutter/const.dart' as core;
import 'package:ft_mobile_agent_flutter/ft_mobile_agent_flutter.dart'
    show FTMobileFlutter;
import 'package:ft_session_replay_flutter/ft_session_replay_flutter.dart';
import 'package:ft_session_replay_flutter/src/const.dart';
import 'package:ft_session_replay_flutter/src/session_replay_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  final instancesAtCoreShutdown = <FTSessionReplay?>[];
  late FTMethodChannelSessionReplayPlatform platform;
  setUp(() async {
    await FTSessionReplayManager().resetForTesting();
    platform = FTMethodChannelSessionReplayPlatform();
    FTSessionReplayPlatform.instance = platform;
    calls.clear();
    instancesAtCoreShutdown.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    messenger.setMockMethodCallHandler(core.channel, (call) async {
      if (call.method == core.methodShutDown) {
        instancesAtCoreShutdown.add(FTSessionReplay.instance);
      }
      return null;
    });
  });
  tearDown(() async {
    await FTSessionReplayManager().resetForTesting();
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(core.channel, null);
  });

  Future<void> deliver(MethodChannel target, String method,
      [Object? args]) async {
    final done = Completer<void>();
    messenger.handlePlatformMessage(
        target.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
        (_) => done.complete());
    await done.future;
  }

  test('concurrent config waits for the same initialization', () async {
    final enabled = Completer<void>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == methodSessionReplayConfig) await enabled.future;
      return null;
    });
    var secondFinished = false;
    final first = FTSessionReplayManager().setConfig(FTSessionReplayConfig());
    final second = FTSessionReplayManager()
        .setConfig(FTSessionReplayConfig())
        .then((_) => secondFinished = true);
    await Future<void>.delayed(Duration.zero);
    expect(calls.where((c) => c.method == methodSessionReplayConfig),
        hasLength(1));
    expect(secondFinished, false);
    enabled.complete();
    await Future.wait([first, second]);
    expect(secondFinished, true);
  });

  test('core cleanup clears runtime and allows explicit reconfiguration',
      () async {
    await FTSessionReplayManager().setConfig(FTSessionReplayConfig());
    final old = FTSessionReplay.instance;
    await FTMobileFlutter.shutDown();
    expect(FTSessionReplay.instance, isNull);
    expect(instancesAtCoreShutdown, [null]);
    await FTSessionReplayManager().setConfig(FTSessionReplayConfig());
    expect(FTSessionReplay.instance, isNot(same(old)));
    expect(calls.where((c) => c.method == methodSessionReplayConfig),
        hasLength(2));
  });

  test('ownership release failure still clears Replay before native Core stops',
      () async {
    await FTSessionReplayManager().setConfig(FTSessionReplayConfig());
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == methodSessionReplaySetExternalRecorderActive &&
          call.arguments['active'] == false) {
        throw PlatformException(code: 'RELEASE_FAILED');
      }
      return null;
    });
    await expectLater(
        FTMobileFlutter.shutDown(), throwsA(isA<PlatformException>()));
    expect(FTSessionReplay.instance, isNull);
    expect(instancesAtCoreShutdown, [null]);
  });

  test('late sampling notifications cannot change a replacement runtime',
      () async {
    await FTSessionReplayManager().setConfig(FTSessionReplayConfig());
    final oldId = platform.runtimeIdForTesting;
    await FTMobileFlutter.shutDown();
    expect(FTSessionReplay.instance, isNull);
    await deliver(
        sessionReplayStateChannel,
        methodSessionReplaySampleStateChanged,
        {'runtimeId': oldId, 'sampled': true, 'sampledForErrorReplay': true});
    expect(platform.sessionReplaySampled, false);
    await FTSessionReplayManager().setConfig(FTSessionReplayConfig());
    final replacement = FTSessionReplay.instance;
    await deliver(
        sessionReplayStateChannel, methodSessionReplaySampleStateChanged, {
      'runtimeId': platform.runtimeIdForTesting,
      'sampled': true,
      'sampledForErrorReplay': true
    });
    await deliver(
        sessionReplayStateChannel,
        methodSessionReplaySampleStateChanged,
        {'runtimeId': oldId, 'sampled': false, 'sampledForErrorReplay': false});
    expect(FTSessionReplay.instance, same(replacement));
    expect(platform.sessionReplaySampled, true);
    expect(platform.sessionReplaySampledForErrorReplay, true);
  });

  test('immediate shutdown cleans an instance published after shutdown starts',
      () async {
    final periodicTimers = <Timer>[];
    await runZoned(() async {
      final starting =
          FTSessionReplayManager().setConfig(FTSessionReplayConfig());
      // No event-loop turn: init is still suspended before publishing its instance.
      expect(FTSessionReplay.instance, isNull);
      final stopped = FTMobileFlutter.shutDown();
      await Future.wait([starting, stopped]);
    }, zoneSpecification: ZoneSpecification(
      createPeriodicTimer: (self, parent, zone, duration, callback) {
        final timer = parent.createPeriodicTimer(zone, duration, callback);
        periodicTimers.add(timer);
        return timer;
      },
    ));
    expect(FTSessionReplay.instance, isNull);
    expect(instancesAtCoreShutdown, [null]);
    expect(periodicTimers.where((timer) => timer.isActive), isEmpty);
    expect(
        calls
            .where((call) =>
                call.method == methodSessionReplaySetExternalRecorderActive)
            .map((call) => call.arguments['active']),
        [true, false]);
    final lateRuntimeId = calls
        .firstWhere((call) => call.method == methodSessionReplayConfig)
        .arguments['runtimeId'];
    await deliver(
        sessionReplayStateChannel, methodSessionReplaySampleStateChanged, {
      'runtimeId': lateRuntimeId,
      'sampled': true,
      'sampledForErrorReplay': true
    });
    expect(platform.sessionReplaySampled, false);
    expect(platform.sessionReplaySampledForErrorReplay, false);
    await FTSessionReplayManager().setConfig(FTSessionReplayConfig());
    expect(FTSessionReplay.instance, isNotNull);
  });

  test('shutdown invalidates delayed initialization', () async {
    final enabled = Completer<void>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == methodSessionReplayConfig) await enabled.future;
      return null;
    });
    final starting =
        FTSessionReplayManager().setConfig(FTSessionReplayConfig());
    final rejected = expectLater(starting, throwsStateError);
    await Future<void>.delayed(Duration.zero);
    final stopped = FTMobileFlutter.shutDown();
    await Future<void>.delayed(Duration.zero);
    final stoppedBeforeInitialization = instancesAtCoreShutdown.length;
    enabled.complete();
    await Future.wait([rejected, stopped]);
    expect(stoppedBeforeInitialization, 0);
    expect(instancesAtCoreShutdown, [null]);
    expect(FTSessionReplay.instance, isNull);
    expect(
        calls.where(
            (c) => c.method == methodSessionReplaySetExternalRecorderActive),
        isEmpty);
  });

  test('shutdown releases ownership acknowledged after shutdown began',
      () async {
    final acquired = Completer<void>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == methodSessionReplaySetExternalRecorderActive &&
          call.arguments['active'] == true) {
        await acquired.future;
      }
      return null;
    });
    final starting =
        FTSessionReplayManager().setConfig(FTSessionReplayConfig());
    await Future<void>.delayed(Duration.zero);
    final stopped = FTMobileFlutter.shutDown();
    await Future<void>.delayed(Duration.zero);
    final stoppedBeforeOwnership = instancesAtCoreShutdown.length;
    acquired.complete();
    await Future.wait([starting, stopped]);
    expect(stoppedBeforeOwnership, 0);
    expect(instancesAtCoreShutdown, [null]);
    expect(FTSessionReplay.instance, isNull);
    expect(
        calls
            .where(
                (c) => c.method == methodSessionReplaySetExternalRecorderActive)
            .map((c) => c.arguments['active']),
        [true, false]);
  });

  test('shutdown clears image mappings and ignores stale image completions',
      () async {
    final delayed = Completer<Object?>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == methodSessionReplaySaveImageResource) {
        return call.arguments['resourceKey'] == 1
            ? 'saved-image'
            : delayed.future;
      }
      return null;
    });
    final bytes = ByteData(4);
    await platform.saveImageForProcessing(1, 1, 1, bytes);
    expect(platform.resourceIdForKey(1), 'saved-image');
    final pending = platform.saveImageForProcessing(2, 1, 1, bytes);
    await Future<void>.delayed(Duration.zero);
    platform.invalidateRuntime();
    expect(platform.resourceIdForKey(1), isNull);
    delayed.complete('stale-image');
    await pending;
    expect(platform.resourceIdForKey(2), isNull);
  });
}
