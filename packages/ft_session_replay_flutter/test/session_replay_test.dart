import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ft_mobile_agent_flutter/const.dart' as core;
import 'package:ft_mobile_agent_flutter/ft_mobile_agent_flutter.dart'
    show FTMobileFlutter;
import 'package:ft_session_replay_flutter/ft_session_replay_flutter.dart';
import 'package:ft_session_replay_flutter/src/const.dart';
import 'package:ft_session_replay_flutter/src/rum_context.dart';
import 'package:ft_session_replay_flutter/src/session_replay_platform.dart';

void main() {
  const MethodChannel channel = MethodChannel('ft_session_replay_flutter');

  TestWidgetsFlutterBinding.ensureInitialized();

  final callResult = <String, bool>{};
  final methodCalls = <MethodCall>[];
  Map<String, dynamic>? lastMethodArguments;

  setUp(() async {
    await FTSessionReplayManager().resetForTesting();
    callResult.clear();
    methodCalls.clear();
    lastMethodArguments = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
      methodCalls.add(methodCall);
      if (methodCall.method == methodSessionReplayConfig &&
          methodCall.arguments is Map) {
        lastMethodArguments = Map<String, dynamic>.from(
          methodCall.arguments as Map<dynamic, dynamic>,
        );
      }
      switch (methodCall.method) {
        case methodSessionReplayConfig:
          callResult[methodCall.method] = true;
          return null;
        case methodSessionReplayGetRumContext:
          return <String, dynamic>{
            'applicationId': 'app-id',
            'sessionId': 'session-id',
            'viewId': 'view-id',
          };
        default:
          return null;
      }
    });
  });

  tearDown(() async {
    await FTSessionReplayManager().resetForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(sessionReplayStateChannel, null);
  });

  test('Session Replay config payload', () async {
    await FTSessionReplayManager().setConfig(FTSessionReplayConfig(
      sampleRate: 0.75,
      sessionReplayOnErrorSampleRate: 0.25,
      touchPrivacy: FTTouchPrivacyLevel.hide,
      textAndInputPrivacy: FTTextAndInputPrivacyLevel.maskAllInputs,
      imagePrivacy: FTImagePrivacyLevel.maskAll,
      enableLinkRUMKeys: const ['session_id', 'view_id'],
      enableSwiftUI: true,
    ));

    expect(callResult[methodSessionReplayConfig], true);
    expect(
      methodCalls.map((call) => call.method).take(2),
      orderedEquals(<String>[
        methodSessionReplayConfig,
        methodSessionReplaySetExternalRecorderActive,
      ]),
    );
    expect(lastMethodArguments, <String, dynamic>{
      'runtimeId': (FTSessionReplayPlatform.instance
              as FTMethodChannelSessionReplayPlatform)
          .runtimeIdForTesting,
      'sampleRate': 0.75,
      'sessionReplayOnErrorSampleRate': 0.25,
      'touchPrivacy': FTTouchPrivacyLevel.hide.index,
      'textAndInputPrivacy': FTTextAndInputPrivacyLevel.maskAllInputs.index,
      'imagePrivacy': FTImagePrivacyLevel.maskAll.index,
      'enableLinkRUMKeys': const ['session_id', 'view_id'],
      'enableSwiftUI': true,
    });
  });

  test('Session Replay config boundary payload', () async {
    await FTSessionReplayManager().setConfig(FTSessionReplayConfig(
      sampleRate: 0.0,
      sessionReplayOnErrorSampleRate: 1.0,
    ));

    expect(callResult[methodSessionReplayConfig], true);
    expect(lastMethodArguments, <String, dynamic>{
      'runtimeId': (FTSessionReplayPlatform.instance
              as FTMethodChannelSessionReplayPlatform)
          .runtimeIdForTesting,
      'sampleRate': 0.0,
      'sessionReplayOnErrorSampleRate': 1.0,
      'touchPrivacy': FTTouchPrivacyLevel.hide.index,
      'textAndInputPrivacy': FTTextAndInputPrivacyLevel.maskAll.index,
      'imagePrivacy': FTImagePrivacyLevel.maskAll.index,
      'enableLinkRUMKeys': null,
      'enableSwiftUI': false,
    });
  });

  test('Session Replay config still applies when both sample rates are zero',
      () async {
    await FTSessionReplayManager().setConfig(FTSessionReplayConfig(
      sampleRate: 0.0,
      sessionReplayOnErrorSampleRate: 0.0,
    ));

    expect(callResult[methodSessionReplayConfig], true);
    expect(lastMethodArguments, <String, dynamic>{
      'runtimeId': (FTSessionReplayPlatform.instance
              as FTMethodChannelSessionReplayPlatform)
          .runtimeIdForTesting,
      'sampleRate': 0.0,
      'sessionReplayOnErrorSampleRate': 0.0,
      'touchPrivacy': FTTouchPrivacyLevel.hide.index,
      'textAndInputPrivacy': FTTextAndInputPrivacyLevel.maskAll.index,
      'imagePrivacy': FTImagePrivacyLevel.maskAll.index,
      'enableLinkRUMKeys': null,
      'enableSwiftUI': false,
    });
    expect(FTSessionReplay.instance, isNotNull);
  });

  test(
      'Session Replay config still applies when sample rate is zero and error rate uses default',
      () async {
    await FTSessionReplayManager().setConfig(FTSessionReplayConfig(
      sampleRate: 0.0,
    ));

    expect(callResult[methodSessionReplayConfig], true);
    expect(lastMethodArguments, <String, dynamic>{
      'runtimeId': (FTSessionReplayPlatform.instance
              as FTMethodChannelSessionReplayPlatform)
          .runtimeIdForTesting,
      'sampleRate': 0.0,
      'sessionReplayOnErrorSampleRate': null,
      'touchPrivacy': FTTouchPrivacyLevel.hide.index,
      'textAndInputPrivacy': FTTextAndInputPrivacyLevel.maskAll.index,
      'imagePrivacy': FTImagePrivacyLevel.maskAll.index,
      'enableLinkRUMKeys': null,
      'enableSwiftUI': false,
    });
    expect(FTSessionReplay.instance, isNotNull);
  });

  test('Session Replay config only applies once', () async {
    await FTSessionReplayManager().setConfig(FTSessionReplayConfig(
      sampleRate: 0.0,
      sessionReplayOnErrorSampleRate: 0.0,
    ));
    final firstReplay = FTSessionReplay.instance;
    expect(callResult[methodSessionReplayConfig], true);
    expect(firstReplay, isNotNull);

    callResult.clear();
    lastMethodArguments = null;

    await FTSessionReplayManager().setConfig(FTSessionReplayConfig(
      sampleRate: 1.0,
      sessionReplayOnErrorSampleRate: 0.0,
    ));

    expect(callResult[methodSessionReplayConfig], isNull);
    expect(FTSessionReplay.instance, same(firstReplay));

    await FTSessionReplayManager().resetForTesting();
    callResult.clear();
    lastMethodArguments = null;

    await FTSessionReplayManager().setConfig(FTSessionReplayConfig(
      sampleRate: 1.0,
      sessionReplayOnErrorSampleRate: 0.0,
    ));
    final replay = FTSessionReplay.instance;
    expect(callResult[methodSessionReplayConfig], true);
    expect(replay, isNotNull);

    callResult.clear();
    lastMethodArguments = null;
    await FTSessionReplayManager().setConfig(FTSessionReplayConfig(
      sampleRate: 0.0,
      sessionReplayOnErrorSampleRate: 0.0,
    ));

    expect(callResult[methodSessionReplayConfig], isNull);
    expect(lastMethodArguments, isNull);
    expect(FTSessionReplay.instance, same(replay));
  });

  test('Session Replay sample state malformed payload is not sampled',
      () async {
    final previousPlatform = FTSessionReplayPlatform.instance;
    final platform = FTMethodChannelSessionReplayPlatform();
    FTSessionReplayPlatform.instance = platform;
    addTearDown(() {
      FTSessionReplayPlatform.instance = previousPlatform;
    });

    final states = <FTSessionReplaySampleState>[];
    platform.setSampleStateChangedHandler(states.add);

    expect(platform.sessionReplaySampled, true);
    expect(platform.sessionReplaySampledForErrorReplay, false);

    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      'ft_session_replay_flutter/session_replay',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall(
          methodSessionReplaySampleStateChanged,
          <String, dynamic>{},
        ),
      ),
      (_) {},
    );

    expect(platform.sessionReplaySampled, false);
    expect(platform.sessionReplaySampledForErrorReplay, false);
    expect(states, hasLength(1));
    expect(states.single.sampled, false);
    expect(states.single.sampledForErrorReplay, false);
  });

  test('external recorder ownership follows capture activity idempotently',
      () async {
    await FTSessionReplayManager().setConfig(FTSessionReplayConfig());

    List<bool> activeStates() => methodCalls
        .where((call) =>
            call.method == methodSessionReplaySetExternalRecorderActive)
        .map((call) =>
            (call.arguments as Map<dynamic, dynamic>)['active'] as bool)
        .toList();

    expect(activeStates(), <bool>[true]);

    await FTSessionReplayManager().setCaptureActive(true);
    await FTSessionReplayManager().setCaptureActive(false);
    await FTSessionReplayManager().setCaptureActive(false);
    await FTSessionReplayManager().setCaptureActive(true);

    expect(activeStates(), <bool>[true, false, true]);

    await FTSessionReplayManager().resetForTesting();
    expect(activeStates(), <bool>[true, false, true, false]);
  });

  test('configuration keeps recorder released while capture is inactive',
      () async {
    await FTSessionReplayManager().setCaptureActive(false);
    await FTSessionReplayManager().setConfig(FTSessionReplayConfig());

    List<bool> activeStates() => methodCalls
        .where((call) =>
            call.method == methodSessionReplaySetExternalRecorderActive)
        .map((call) =>
            (call.arguments as Map<dynamic, dynamic>)['active'] as bool)
        .toList();

    expect(activeStates(), isEmpty);

    await FTSessionReplayManager().setCaptureActive(true);
    expect(activeStates(), <bool>[true]);

    await FTSessionReplayManager().resetForTesting();
    expect(activeStates(), <bool>[true, false]);
  });

  test('Session Replay current context parses linked RUM keys', () async {
    final previousPlatform = FTSessionReplayPlatform.instance;
    final platform = FTMethodChannelSessionReplayPlatform();
    FTSessionReplayPlatform.instance = platform;
    var linkContextField = 'globalContext';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
      if (methodCall.method == methodSessionReplayGetRumContext) {
        return <String, dynamic>{
          'applicationId': 'app-id',
          'sessionId': 'session-id',
          'viewId': 'view-id',
          linkContextField: <String, dynamic>{
            'wgt_id': 'widget-id',
            'rum_key': 'rum-value',
          },
        };
      }
      return null;
    });
    addTearDown(() {
      FTSessionReplayPlatform.instance = previousPlatform;
    });

    for (final field in <String>['globalContext', 'bindInfo']) {
      linkContextField = field;
      final context = await platform.getCurrentContext();

      expect(context, isNotNull);
      expect(context!.globalContext, <String, Object?>{
        'wgt_id': 'widget-id',
        'rum_key': 'rum-value',
      });
    }
  });

  testWidgets(
      'pause and resume preserve the current View cumulative record count',
      (tester) async {
    final previousPlatform = FTSessionReplayPlatform.instance;
    final platform = _RecordingSessionReplayPlatform();
    FTSessionReplayPlatform.instance = platform;
    try {
      await tester.pumpWidget(
        const SessionReplayCapture(
          key: ValueKey<String>('record-count-root'),
          child: SizedBox(
            width: 100,
            height: 100,
            child: ColoredBox(color: Color(0xFFFFFFFF)),
          ),
        ),
      );
      await FTSessionReplayManager().setConfig(FTSessionReplayConfig());
      await tester.pump(FTSessionReplay.minCaptureTiming * 2);
      await tester.pump();
      expect(platform.recordCounts, [3]);

      await FTSessionReplayManager().setCaptureActive(false);
      await tester.pump(FTSessionReplay.minCaptureTiming * 2);
      expect(platform.recordCounts, [3]);

      await FTSessionReplayManager().setCaptureActive(true);
      await tester.pump(FTSessionReplay.minCaptureTiming * 2);
      await tester.pump();
      expect(platform.recordCounts, [3, 6]);
      expect(platform.segments, hasLength(2));
    } finally {
      await FTSessionReplayManager().resetForTesting();
      FTSessionReplayPlatform.instance = previousPlatform;
    }
  });

  testWidgets(
      'Core shutdown and reconfiguration reattach mounted capture roots',
      (tester) async {
    final previousPlatform = FTSessionReplayPlatform.instance;
    final platform = _RecordingSessionReplayPlatform();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    FTSessionReplayPlatform.instance = platform;
    messenger.setMockMethodCallHandler(core.channel, (_) async => null);
    try {
      await tester.pumpWidget(
        const SessionReplayCapture(
          key: ValueKey<String>('reopening-root'),
          child: SizedBox(
            width: 100,
            height: 100,
            child: ColoredBox(color: Color(0xFFFFFFFF)),
          ),
        ),
      );
      await FTSessionReplayManager().setConfig(FTSessionReplayConfig());
      await tester.pump(FTSessionReplay.minCaptureTiming * 2);
      await tester.pump();
      expect(platform.recordCounts, [3]);

      await FTMobileFlutter.shutDown();
      await tester.pump(FTSessionReplay.minCaptureTiming * 2);
      expect(FTSessionReplay.instance, isNull);
      expect(platform.segments, hasLength(1));

      await FTSessionReplayManager().setConfig(FTSessionReplayConfig());
      await tester.pump(FTSessionReplay.minCaptureTiming * 2);
      await tester.pump();
      expect(platform.recordCounts, [3, 3]);
      expect(platform.segments, hasLength(2));
    } finally {
      await FTSessionReplayManager().resetForTesting();
      messenger.setMockMethodCallHandler(core.channel, null);
      FTSessionReplayPlatform.instance = previousPlatform;
    }
  });

  testWidgets('SessionReplayCapture records when config is applied after mount',
      (tester) async {
    final previousPlatform = FTSessionReplayPlatform.instance;
    final platform = _RecordingSessionReplayPlatform();
    FTSessionReplayPlatform.instance = platform;
    addTearDown(() {
      FTSessionReplayPlatform.instance = previousPlatform;
    });

    try {
      await tester.pumpWidget(
        SessionReplayCapture(
          key: const ValueKey<String>('session-replay-root'),
          child: const Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox(
              width: 100,
              height: 100,
              child: ColoredBox(
                color: Color(0xFFFFFFFF),
                child: Text('Replay me'),
              ),
            ),
          ),
        ),
      );

      await FTSessionReplayManager().setConfig(FTSessionReplayConfig());
      await tester.pump(FTSessionReplay.minCaptureTiming * 2);
      await tester.pump();

      expect(platform.segments, isNotEmpty);
    } finally {
      await FTSessionReplayManager().resetForTesting();
    }
  });
}

class _RecordingSessionReplayPlatform extends FTSessionReplayPlatform {
  final List<String> segments = <String>[];
  final List<int> recordCounts = <int>[];

  @override
  Future<void> setRecordCount(String viewId, int count) async {
    recordCounts.add(count);
  }

  @override
  Future<bool> enable(
    Map<String, dynamic> configuration,
    void Function(RUMContext p1) onContextChanged,
  ) async {
    return true;
  }

  @override
  Future<RUMContext?> getCurrentContext() async {
    return RUMContext(
      applicationId: 'app-id',
      sessionId: 'session-id',
      viewId: 'view-id',
    );
  }

  @override
  Future<void> writeSegment(String record, String viewId) async {
    segments.add(record);
  }
}
