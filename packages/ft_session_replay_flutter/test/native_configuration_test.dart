import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ft_session_replay_flutter/ft_session_replay_flutter.dart';
import 'package:ft_session_replay_flutter/src/const.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() async {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    await FTSessionReplayManager().resetForTesting();
    calls.clear();
  });
  tearDown(() async {
    await FTSessionReplayManager().resetForTesting();
    messenger.setMockMethodCallHandler(channel, null);
  });

  test(
      'Replay configuration preserves percentage fields and legacy probabilities',
      () async {
    await FTSessionReplayManager().setConfig(FTSessionReplayConfig(
        sampleRate: .9,
        sessionReplaySamplingRate: 12.5,
        sessionReplayOnErrorSampleRate: .8,
        sessionReplayOnErrorSamplingRate: 0));
    final args = calls
        .singleWhere((call) => call.method == methodSessionReplayConfig)
        .arguments;
    expect(args['sessionReplaySamplingRate'], 12.5);
    expect(args['sessionReplayOnErrorSamplingRate'], 0);
    expect(args['sampleRate'], .9);
    expect(args['sessionReplayOnErrorSampleRate'], .8);
  });

  test('Replay omits new fields for legacy-only configuration', () {
    final args = FTSessionReplayConfig(
            sampleRate: .125, sessionReplayOnErrorSampleRate: .005)
        .toMap();
    expect(args['sampleRate'], .125);
    expect(args['sessionReplayOnErrorSampleRate'], .005);
    expect(args.containsKey('sessionReplaySamplingRate'), false);
    expect(args.containsKey('sessionReplayOnErrorSamplingRate'), false);
  });

  test('Replay rejects invalid percentages before native configuration',
      () async {
    for (final value in [-1.0, 101.0, double.nan, double.infinity]) {
      await expectLater(
          FTSessionReplayManager().setConfig(
              FTSessionReplayConfig(sessionReplaySamplingRate: value)),
          throwsArgumentError);
    }
    expect(calls, isEmpty);
  });
}
