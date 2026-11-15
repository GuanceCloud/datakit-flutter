import 'package:meta/meta.dart';
import 'package:ft_mobile_agent_flutter/ft_mobile_agent_flutter_internal.dart';
import 'src/session_replay_platform.dart';

import 'src/ft_session_replay.dart';

export 'src/ft_session_replay.dart' show FTSessionReplay;
export 'src/widgets.dart' show SessionReplayCapture, SessionReplayPrivacy;

typedef TouchPrivacyLevel = FTTouchPrivacyLevel;
typedef TextAndInputPrivacyLevel = FTTextAndInputPrivacyLevel;
typedef ImagePrivacyLevel = FTImagePrivacyLevel;

class FTSessionReplayConfig {
  FTSessionReplayConfig({
    this.sampleRate,
    this.sessionReplaySamplingRate,
    this.sessionReplayOnErrorSampleRate,
    this.sessionReplayOnErrorSamplingRate,
    this.touchPrivacy = FTTouchPrivacyLevel.hide,
    this.textAndInputPrivacy = FTTextAndInputPrivacyLevel.maskAll,
    this.imagePrivacy = FTImagePrivacyLevel.maskAll,
    this.enableLinkRUMKeys,
    this.enableSwiftUI = false,
  })  : assert(sessionReplaySamplingRate != null ||
            sampleRate == null ||
            (sampleRate >= 0 && sampleRate <= 1)),
        assert(sessionReplayOnErrorSamplingRate != null ||
            sessionReplayOnErrorSampleRate == null ||
            (sessionReplayOnErrorSampleRate >= 0 &&
                sessionReplayOnErrorSampleRate <= 1));

  /// Sampling rate in range [0, 1]. Defaults to 1.0.
  final double? sampleRate;

  /// Sampling percentage in [0, 100]; takes precedence over sampleRate.
  final double? sessionReplaySamplingRate;

  /// Error replay percentage in [0, 100]; takes precedence over the legacy field.
  final double? sessionReplayOnErrorSamplingRate;

  /// Error-session replay sampling rate in range [0, 1]. Defaults to 0.0.
  final double? sessionReplayOnErrorSampleRate;

  final FTTouchPrivacyLevel touchPrivacy;
  final FTTextAndInputPrivacyLevel textAndInputPrivacy;
  final FTImagePrivacyLevel imagePrivacy;

  /// Additional RUM keys attached to replay records and native replay resource
  /// existence checks/uploads. Values can therefore affect backend resource
  /// routing and must not contain secrets.
  final List<String>? enableLinkRUMKeys;

  /// iOS only. Enable native SwiftUI recording in Session Replay.
  final bool enableSwiftUI;

  Map<String, dynamic> toMap() {
    for (final value in [
      sessionReplaySamplingRate,
      sessionReplayOnErrorSamplingRate
    ]) {
      if (value != null && (!value.isFinite || value < 0 || value > 100)) {
        throw ArgumentError.value(value, 'samplingPercentage',
            'must be finite and between 0 and 100');
      }
    }
    return <String, dynamic>{
      if (sessionReplaySamplingRate != null)
        'sessionReplaySamplingRate': sessionReplaySamplingRate,
      if (sessionReplayOnErrorSamplingRate != null)
        'sessionReplayOnErrorSamplingRate': sessionReplayOnErrorSamplingRate,
      'sampleRate': sampleRate,
      'sessionReplayOnErrorSampleRate': sessionReplayOnErrorSampleRate,
      'touchPrivacy': touchPrivacy.index,
      'textAndInputPrivacy': textAndInputPrivacy.index,
      'imagePrivacy': imagePrivacy.index,
      'enableLinkRUMKeys': enableLinkRUMKeys,
      'enableSwiftUI': enableSwiftUI,
    };
  }
}

enum FTTouchPrivacyLevel {
  show,
  hide,
}

enum FTTextAndInputPrivacyLevel {
  maskSensitiveInputs,
  maskAllInputs,
  maskAll,
}

enum FTImagePrivacyLevel {
  /// Record image content.
  maskNone,

  /// Apply the native SDK's partial image masking policy.
  ///
  /// Android masks large content images. iOS records only bundled images and
  /// masks non-bundled images.
  maskLargeOnly,

  /// Mask all images.
  maskAll,
}

class FTSessionReplayManager {
  static final FTSessionReplayManager _singleton =
      FTSessionReplayManager._internal();

  factory FTSessionReplayManager() {
    return _singleton;
  }

  FTSessionReplayManager._internal();

  bool _configured = false;
  bool _captureActive = true;
  int _generation = 0;
  Future<void>? _initialization;

  Future<void> setConfig(FTSessionReplayConfig config) async {
    if (_configured) return;
    if (_initialization != null) return _initialization;
    config.toMap(); // Validate before publishing initialization state.
    final generation = _generation;
    FTSdkLifecycle.registerSessionReplayShutdown(_shutdownForCore);
    final pending = _initialize(config, generation);
    _initialization = pending;
    try {
      await pending;
    } finally {
      if (identical(_initialization, pending)) _initialization = null;
    }
  }

  Future<void> _initialize(FTSessionReplayConfig config, int generation) async {
    await FTSessionReplay.init(config, captureActive: _captureActive);
    if (generation != _generation) return;
    _configured = true;
  }

  Future<void> _shutdownForCore() async {
    _generation++;
    _configured = false;
    _captureActive = true;
    FTSessionReplayPlatform.instance.invalidateRuntime();
    final initialization = _initialization;
    try {
      await resetSessionReplay();
    } finally {
      if (initialization != null) {
        try {
          await initialization;
        } catch (_) {/* Initialization was invalidated. */}
        // init may have been suspended before publishing its instance. Retire
        // that late runtime too, before Core shutdown is allowed to finish.
        FTSessionReplayPlatform.instance.invalidateRuntime();
        await resetSessionReplay();
      }
    }
  }

  /// Controls whether Flutter is actively capturing Session Replay.
  ///
  /// Add-to-App integrations should set this to `false` before showing native
  /// UI and restore it to `true` when the Flutter surface becomes visible.
  Future<void> setCaptureActive(bool active) async {
    _captureActive = active;
    await FTSessionReplay.instance?.setCaptureActive(active);
  }

  @visibleForTesting
  Future<void> resetForTesting() async {
    await _shutdownForCore();
  }
}
