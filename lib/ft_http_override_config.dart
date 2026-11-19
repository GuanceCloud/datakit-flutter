import 'dart:io';

import 'package:ft_mobile_agent_flutter/ft_http_client.dart';

class FTHttpOverrideConfig {
  static final FTHttpOverrideConfig _singleton =
      FTHttpOverrideConfig._internal();

  FTHttpOverrideConfig._internal();

  bool _traceHeader = false;
  bool _traceResource = false;
  bool _webSocketResource = false;
  HttpOverrides? _customHttpOverrides;
  HttpOverrides? _previousHttpOverrides;
  FTHttpOverrides? _installedOverrides;
  bool _capturedPreviousOverrides = false;

  bool get traceHeader => _traceHeader;

  set traceHeader(bool value) {
    _traceHeader = value;
    if (value) {
      _setFTOverrides();
    }
  }

  bool get traceResource => _traceResource;

  set traceResource(bool value) {
    _traceResource = value;
    if (value) {
      _setFTOverrides();
    }
  }

  bool get webSocketResource => _webSocketResource;

  set webSocketResource(bool value) {
    _webSocketResource = value;
    if (value) {
      _setFTOverrides();
    }
  }

  bool get webSocketCollectionEnabled => _traceResource && _webSocketResource;

  static get global {
    return _singleton;
  }

  bool Function(String url)? isInTakeUrl;

  HttpOverrides? get customHttpOverrides => _customHttpOverrides;

  set customHttpOverrides(HttpOverrides? value) {
    _customHttpOverrides = value;
    if (_traceHeader || _traceResource || _webSocketResource) {
      _setFTOverrides();
    }
  }

  void _setFTOverrides() {
    final current = HttpOverrides.current;
    if (!identical(current, _installedOverrides)) {
      _previousHttpOverrides = current;
      _capturedPreviousOverrides = true;
    } else if (!_capturedPreviousOverrides) {
      _previousHttpOverrides = null;
      _capturedPreviousOverrides = true;
    }

    final delegate = _customHttpOverrides ?? _previousHttpOverrides;
    if (current is FTHttpOverrides && identical(current.delegate, delegate)) {
      _installedOverrides = current;
      return;
    }

    final overrides = FTHttpOverrides(delegate);
    _installedOverrides = overrides;
    HttpOverrides.global = overrides;
  }
}
