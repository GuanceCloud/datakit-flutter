#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Internal adapter for framework-owned automatic Views.
@interface FTFlutterViewBridge : NSObject
+ (nullable NSString *)startViewWithName:(NSString *)name
                               property:(nullable NSDictionary *)property;
+ (BOOL)stopViewWithID:(NSString *)viewID property:(nullable NSDictionary *)property;
@end

NS_ASSUME_NONNULL_END
