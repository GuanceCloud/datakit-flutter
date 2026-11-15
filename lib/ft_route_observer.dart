import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'src/ft_route_lifecycle.dart';

/// Monitor page sleep and wake
@Deprecated(
    "Just remove. Same staff will be done in FTRouteObserver and FTDialogRouteFilterObserver")
class FTLifeRecycleHandler {
  void initObserver() {}

  void removeObserver() {}
}

/// When using route navigation, monitor page lifecycle, filter DialogRoute and PopupRoute type components
class FTDialogRouteFilterObserver extends FTRouteObserver {
  /// [filterOnlyNoSettingName] Only filter data where [RouteSettings.name] is null
  /// [filterPopRoute] Filter PopupRoute type
  FTDialogRouteFilterObserver({
    bool filterOnlyNoSettingName = false,
    bool filterPopRoute = true,
  }) {
    _routeFilter = (route, pre) {
      if (route is DialogRoute || (filterPopRoute && route is PopupRoute)) {
        if (!filterOnlyNoSettingName) {
          return true;
        }
        return route?.settings.name == null;
      }
      if (pre is DialogRoute || (filterPopRoute && pre is PopupRoute)) {
        if (!filterOnlyNoSettingName) {
          return true;
        }
        return pre?.settings.name == null;
      }
      return false;
    };
  }
}

typedef RouteFilter = bool Function(Route? route, Route? previousRoute);

/// When using route navigation, monitor page lifecycle
class FTRouteObserver extends RouteObserver<PageRoute<dynamic>> {
  RouteFilter? _routeFilter;
  Route? _currentRoute;

  ///
  /// [routeFilter] Set filter, return true for items to be filtered, return false for items not to be filtered
  ///
  FTRouteObserver({RouteFilter? routeFilter}) {
    this._routeFilter = routeFilter;
  }

  Future<void> sendScreenView(Route? route, Route? previousRoute) async {
    if (_routeFilter?.call(route, previousRoute) ?? false) {
      return;
    }
    if (identical(route, _currentRoute)) return;
    _currentRoute = route;
    final name = route == null
        ? null
        : (route.settings.name?.isNotEmpty == true
            ? route.settings.name!
            : route.runtimeType.toString());
    await FTLifeRecycleMonitor.instance.showRoute(name);
  }

  @override
  void didPush(Route route, Route? previousRoute) {
    sendScreenView(route, previousRoute);
    super.didPush(route, previousRoute);
  }

  @override
  void didReplace({Route? newRoute, Route? oldRoute}) {
    if (identical(oldRoute, _currentRoute)) {
      sendScreenView(newRoute, oldRoute);
    }
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }

  @override
  void didPop(Route route, Route? previousRoute) {
    if (identical(route, _currentRoute)) {
      sendScreenView(previousRoute, route);
    }
    super.didPop(route, previousRoute);
  }

  @override
  void didRemove(Route route, Route? previousRoute) {
    if (identical(route, _currentRoute)) {
      sendScreenView(previousRoute, route);
    }
    super.didRemove(route, previousRoute);
  }
}

class FTLifeRecycleMonitor with WidgetsBindingObserver {
  static final FTLifeRecycleMonitor instance = FTLifeRecycleMonitor._internal();
  String? _currentPageName;
  String? _viewId;
  bool _active = false;
  bool _foreground = true;
  int _lifecycleEpoch = 0;
  Future<void> _pending = Future<void>.value();

  FTLifeRecycleMonitor._internal() {
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null ||
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    WidgetsBinding.instance.addObserver(this);
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    final next = _pending.then((_) => operation());
    _pending = next.catchError((Object error, StackTrace stack) {
      FlutterError.reportError(
          FlutterErrorDetails(exception: error, stack: stack));
    });
    return next;
  }

  Future<void> showRoute(String? name) {
    final epoch = _lifecycleEpoch;
    return _enqueue(() async {
      await _stop();
      _currentPageName = name;
      await _start(epoch);
    });
  }

  Future<void> _stop() async {
    if (!_active) return;
    final id = _viewId;
    _viewId = null;
    _active = false;
    if (id != null) await _stopView(id);
  }

  Future<void> _stopView(String id) async {
    try {
      await FTFrameworkViewLifecycle.stop(id);
    } on PlatformException catch (error) {
      if (error.code != 'RUM_NOT_READY') rethrow;
    }
  }

  Future<void> _start(int epoch) async {
    final name = _currentPageName;
    if (!_foreground || epoch != _lifecycleEpoch || name == null || _active) {
      return;
    }
    String? id;
    try {
      id = await FTFrameworkViewLifecycle.start(name);
    } on PlatformException catch (error) {
      // Navigation can precede asynchronous RUM initialization.
      if (error.code == 'RUM_NOT_READY') return;
      rethrow;
    }
    if (!_foreground || epoch != _lifecycleEpoch) {
      // A late native start may have arrived after the background boundary.
      // Retire its own ID; never adopt it as the resumed View.
      if (id != null) await _stopView(id);
      return;
    }
    _viewId = id;
    _active = id != null;
  }

  @visibleForTesting
  Future<void> resetForTesting() async {
    await _pending;
    _currentPageName = null;
    _viewId = null;
    _active = false;
    _foreground = true;
    _lifecycleEpoch = 0;
  }

  @visibleForTesting
  Future<void> get pendingTransitions => _pending;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.resumed) {
      final foreground = state == AppLifecycleState.resumed;
      if (_foreground == foreground) return;
      // Record the event boundary before awaiting any pending native callback.
      _foreground = foreground;
      final epoch = ++_lifecycleEpoch;
      _enqueue(() async {
        if (foreground) {
          await _start(epoch);
        } else {
          await _stop();
        }
      });
    }
  }
}
