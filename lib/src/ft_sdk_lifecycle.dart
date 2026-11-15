/// Internal lifecycle coordination with the optional Session Replay package.
class FTSdkLifecycle {
  static Future<void> Function()? _sessionReplayShutdown;

  /// Registers cleanup before Replay starts asynchronous initialization.
  /// Passing null removes the registration.
  static void registerSessionReplayShutdown(Future<void> Function()? cleanup) {
    _sessionReplayShutdown = cleanup;
  }

  static Future<void> prepareForShutdown() async {
    await _sessionReplayShutdown?.call();
  }
}
