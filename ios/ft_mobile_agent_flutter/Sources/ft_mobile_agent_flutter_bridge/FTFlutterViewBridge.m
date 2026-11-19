#import "include/ft_mobile_agent_flutter_bridge/FTFlutterViewBridge.h"

#if SWIFT_PACKAGE
@import TrueWatchSDK;
#import <NSDictionary+FTCopyProperties.h>
#else
#import <TrueWatchSDK/FTExternalDataManager.h>
#import <TrueWatchSDK/FTRumDatasProtocol.h>
#import <TrueWatchSDK/NSDictionary+FTCopyProperties.h>
#endif

// The SDK implements this getter, but its declaration is not exported by SwiftPM.
// Declare it locally without replacing its implementation or retaining the SDK owner.
@interface FTExternalDataManager (FTFlutterViewDelegateAccess)
- (nullable id<FTRumDatasProtocol>)delegate;
@end

@implementation FTFlutterViewBridge
+ (nullable NSString *)startViewWithName:(NSString *)name property:(nullable NSDictionary *)property {
    if (name.length == 0) return nil;
    id<FTRumDatasProtocol> rum = [FTExternalDataManager sharedManager].delegate;
    if (![rum respondsToSelector:@selector(startViewWithViewID:viewName:property:)] ||
        ![rum respondsToSelector:@selector(stopViewWithViewID:property:)]) return nil;

    NSString *viewID = NSUUID.UUID.UUIDString;
    // Native marks this ID-based entry point as Automatic.
    [rum startViewWithViewID:viewID viewName:[name copy] property:[property ft_deepCopy]];
    return viewID;
}

+ (BOOL)stopViewWithID:(NSString *)viewID property:(nullable NSDictionary *)property {
    if (viewID.length == 0) return NO;
    id<FTRumDatasProtocol> rum = [FTExternalDataManager sharedManager].delegate;
    if (![rum respondsToSelector:@selector(stopViewWithViewID:property:)]) return NO;
    [rum stopViewWithViewID:[viewID copy] property:[property ft_deepCopy]];
    return YES;
}
@end
