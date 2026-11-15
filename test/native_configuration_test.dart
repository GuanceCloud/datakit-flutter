import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ft_mobile_agent_flutter/const.dart';
import 'package:ft_mobile_agent_flutter/ft_mobile_agent_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test(
      'percentage payloads retain fractional values, zero, and compatibility fields',
      () async {
    await FTRUMManager().setConfig(
        sampleRate: .9,
        sessionSamplingRate: 12.5,
        sessionOnErrorSampleRate: .8,
        sessionOnErrorSamplingRate: 0);
    expect(calls.last.arguments['sessionSamplingRate'], 12.5);
    expect(calls.last.arguments['sessionOnErrorSamplingRate'], 0);
    expect(calls.last.arguments['sampleRate'], .9);
    await FTLogger()
        .logConfig(sampleRate: .8, logSamplingRate: 0, enableWebViewLog: true);
    expect(calls.last.arguments['logSamplingRate'], 0);
    expect(calls.last.arguments['enableWebViewLog'], true);
    await FTTracer().setConfig(sampleRate: .7, traceSamplingRate: 12.5);
    expect(calls.last.arguments['traceSamplingRate'], 12.5);
  });

  test('invalid new percentages are rejected before configuration side effects',
      () async {
    for (final value in [-1.0, 101.0, double.nan, double.infinity]) {
      await expectLater(FTRUMManager().setConfig(sessionSamplingRate: value),
          throwsArgumentError);
      await expectLater(
          FTLogger().logConfig(logSamplingRate: value), throwsArgumentError);
      await expectLater(
          FTTracer().setConfig(traceSamplingRate: value), throwsArgumentError);
    }
    expect(calls, isEmpty);
  });

  test(
      'base host list preserves an explicit empty list and permits missing endpoint',
      () async {
    await FTMobileFlutter.sdkConfig(allowWebViewHost: []);
    expect(calls.single.arguments['allowWebViewHost'], isEmpty);
    expect(calls.single.arguments['datakitUrl'], isNull);
    await FTMobileFlutter.setDatakitURL('https://intake.example.com');
    expect(calls.last.arguments['datakitUrl'], 'https://intake.example.com');
  });

  test('launch prewarm threshold preserves omission and integer milliseconds',
      () async {
    await FTRUMManager().setConfig();
    expect(calls.last.arguments.containsKey('launchPrewarmInterval'), isFalse);
    for (final interval in [0, 1500, 9223372036854, -1, 9223372036855]) {
      await FTRUMManager().setConfig(launchPrewarmInterval: interval);
      expect(calls.last.arguments['launchPrewarmInterval'], interval);
    }
  });

  test('native View loading settings preserve omission and explicit values',
      () async {
    await FTRUMManager().setConfig();
    expect(calls.last.arguments.containsKey('enableNativeUserViewLoadingTime'),
        isFalse);
    expect(
        calls.last.arguments
            .containsKey('nativeViewLoadingTimeClassNameExcludes'),
        isFalse);

    await FTRUMManager().setConfig(
      enableNativeUserView: true,
      enableNativeUserViewLoadingTime: false,
      nativeViewLoadingTimeClassNameExcludes: ['MyApp.SlowController'],
    );
    expect(calls.last.arguments['enableUserView'], isTrue);
    expect(calls.last.arguments['enableNativeUserViewLoadingTime'], isFalse);
    expect(calls.last.arguments['nativeViewLoadingTimeClassNameExcludes'],
        ['MyApp.SlowController']);

    await FTRUMManager().setConfig(
      enableNativeUserViewLoadingTime: true,
      nativeViewLoadingTimeClassNameExcludes: [],
    );
    expect(calls.last.arguments['enableNativeUserViewLoadingTime'], isTrue);
    expect(calls.last.arguments['nativeViewLoadingTimeClassNameExcludes'],
        isEmpty);
  });

  test('device metric bitmasks preserve combinations, all, zero and omission',
      () async {
    for (final mask in [
      DeviceMetricsMonitorType.memory.value |
          DeviceMetricsMonitorType.cpu.value,
      DeviceMetricsMonitorType.all.value,
      0,
    ]) {
      await FTRUMManager().setConfig(
          deviceMetricsMonitorType: mask,
          detectFrequency: DetectFrequency.rare);
      expect(calls.last.arguments['deviceMetricsMonitorType'], mask);
      expect(calls.last.arguments['detectFrequency'], 2);
    }
    await FTRUMManager().setConfig();
    expect(calls.last.arguments['deviceMetricsMonitorType'], isNull);
  });
}
