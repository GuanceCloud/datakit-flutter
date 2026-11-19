import '../const.dart';
import '../ft_mobile_agent_flutter.dart' show FTMobileFlutter;

/// Internal framework-owned View identity; manual RUM View APIs stay unchanged.
class FTFrameworkViewLifecycle {
  static Future<String?> start(String viewName) => channel.invokeMethod<String>(
        methodRumStartView,
        {
          'viewName': viewName,
          'property':
              Map<String, Object?>.from(FTMobileFlutter.globalProperties),
          'isAutomatic': true
        },
      );

  static Future<void> stop(String? viewId) => channel.invokeMethod<void>(
        methodRumStopView,
        {
          'viewId': viewId,
          'isAutomatic': true,
          'property':
              Map<String, Object?>.from(FTMobileFlutter.globalProperties)
        },
      );
}
