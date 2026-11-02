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

  test('typed metric selection keeps empty and named lists', () async {
    await FTRUMManager().setConfig(
        deviceMetricsMonitorType: 16,
        deviceMetricsMonitorTypes: [FTDeviceMetric.memory, FTDeviceMetric.cpu]);
    expect(
        calls.last.arguments['deviceMetricsMonitorTypes'], ['memory', 'cpu']);
    await FTRUMManager().setConfig(deviceMetricsMonitorTypes: []);
    expect(calls.last.arguments['deviceMetricsMonitorTypes'], isEmpty);
  });
}
