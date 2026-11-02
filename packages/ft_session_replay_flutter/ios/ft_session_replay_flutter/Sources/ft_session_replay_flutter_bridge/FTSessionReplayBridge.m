#import "./include/ft_session_replay_flutter_bridge/FTSessionReplayBridge.h"
#import <Flutter/Flutter.h>
#import <UIKit/UIKit.h>
#if SWIFT_PACKAGE
@import GuanceSDK;
@import GuanceSessionReplay;
#import <FTConstants.h>
#else
#import <GuanceSDK/FTConstants.h>
#import <GuanceSDK/FTInnerLog.h>
#import <GuanceSDK/FTMessageReceiver.h>
#import <GuanceSDK/FTModuleManager.h>
#import <GuanceSDK/FTRumSessionReplay.h>
#import <GuanceSDK/FTRumSessionReplay+ExternalRecorder.h>
#import <GuanceSDK/FTSessionReplayConfig.h>
#endif

static NSObject *FTFlutterSessionReplayInitializationLock(void) {
    static NSObject *lock;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        lock = [NSObject new];
    });
    return lock;
}

static NSObject *FTFlutterSessionReplaySampleStateLock(void) {
    static NSObject *lock;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        lock = [NSObject new];
    });
    return lock;
}

static BOOL FTFlutterSessionReplayNativeInitialized = NO;
static NSDictionary<NSString *, id> *FTFlutterSessionReplayLastSampleState;

@interface FTDefaultSessionReplayBridge () <FTMessageReceiver>
@property (nonatomic, copy) NSString *externalRecorderOwner;
@property (nonatomic, assign) BOOL externalRecorderActive;
@property (nonatomic, copy, nullable) NSDictionary<NSString *, id> *sampleStateContext;
@property (nonatomic, copy, nullable) FTSessionReplaySampleStateChangedHandler sampleStateChangedHandler;
@end

@implementation FTDefaultSessionReplayBridge

- (instancetype)init {
    self = [super init];
    if (self) {
        _externalRecorderOwner = [NSString stringWithFormat:@"flutter:%@", NSUUID.UUID.UUIDString];
        @synchronized (FTFlutterSessionReplaySampleStateLock()) {
            _sampleStateContext = [FTFlutterSessionReplayLastSampleState copy];
        }
        [[FTModuleManager sharedInstance] addMessageReceiver:self];
    }
    return self;
}

- (void)dealloc {
    [self setExternalRecorderActive:NO];
    [[FTModuleManager sharedInstance] removeMessageReceiver:self];
}

- (void)config:(NSDictionary<NSString *, id> *)context {
    FTSessionReplayConfig *config = [[FTSessionReplayConfig alloc] init];

    NSNumber *sessionReplaySamplingRate = [self numberForKey:@"sessionReplaySamplingRate" inContext:context];
    NSNumber *sampleRateLegacy = [self numberForKey:@"sampleRate" inContext:context];
    if (sessionReplaySamplingRate) {
        config.sessionReplaySamplingRate = sessionReplaySamplingRate.floatValue;
    } else if (sampleRateLegacy) {
        config.sessionReplaySamplingRate = sampleRateLegacy.floatValue * 100;
    }
    NSNumber *sessionReplayOnErrorSamplingRate = [self numberForKey:@"sessionReplayOnErrorSamplingRate" inContext:context];
    NSNumber *sessionReplayOnErrorSampleRateLegacy = [self numberForKey:@"sessionReplayOnErrorSampleRate" inContext:context];
    if (sessionReplayOnErrorSamplingRate) {
        config.sessionReplayOnErrorSamplingRate = sessionReplayOnErrorSamplingRate.floatValue;
    } else if (sessionReplayOnErrorSampleRateLegacy) {
        config.sessionReplayOnErrorSamplingRate = sessionReplayOnErrorSampleRateLegacy.floatValue * 100;
    }

    NSNumber *touchPrivacy = [self numberForKey:@"touchPrivacy" inContext:context];
    if (touchPrivacy) {
        config.touchPrivacy = (FTTouchPrivacyLevel)touchPrivacy.unsignedIntegerValue;
    }
    NSNumber *textAndInputPrivacy = [self numberForKey:@"textAndInputPrivacy" inContext:context];
    if (textAndInputPrivacy) {
        config.textAndInputPrivacy = (FTTextAndInputPrivacyLevel)textAndInputPrivacy.unsignedIntegerValue;
    }
    NSNumber *imagePrivacy = [self numberForKey:@"imagePrivacy" inContext:context];
    if (imagePrivacy) {
        config.imagePrivacy = [self nativeImagePrivacyForFlutterValue:imagePrivacy.integerValue];
    }
    config.enableSwiftUI = [[self numberForKey:@"enableSwiftUI" inContext:context] boolValue];
    config.enableLinkRUMKeys = [self stringArrayFromValue:context[@"enableLinkRUMKeys"]];

    BOOL shouldInitialize = NO;
    @synchronized (FTFlutterSessionReplayInitializationLock()) {
        if (!FTFlutterSessionReplayNativeInitialized) {
            FTFlutterSessionReplayNativeInitialized = YES;
            shouldInitialize = YES;
        }
    }
    if (shouldInitialize) {
        [[FTRumSessionReplay sharedInstance] startWithSessionReplayConfig:config];
    }
}

- (NSDictionary<NSString *, id> *)currentRUMContext {
    return [[FTRumSessionReplay sharedInstance] currentExternalRUMContext];
}

- (void)setSampleStateChangedHandler:(FTSessionReplaySampleStateChangedHandler)handler {
    NSDictionary<NSString *, id> *sampleState = nil;
    @synchronized (self) {
        _sampleStateChangedHandler = [handler copy];
        sampleState = [self.sampleStateContext copy];
    }
    if (handler && sampleState) {
        dispatch_async(dispatch_get_main_queue(), ^{
            handler(sampleState);
        });
    }
}

- (void)setExternalRecorderActive:(BOOL)active {
    @synchronized (self) {
        if (_externalRecorderActive == active) {
            return;
        }
        [[FTRumSessionReplay sharedInstance] setExternalRecorderActive:active
                                                              forOwner:self.externalRecorderOwner];
        _externalRecorderActive = active;
    }
}

- (void)setHasReplay:(NSDictionary<NSString *, id> *)context {
    NSNumber *hasReplay = [self numberForKey:@"hasReplay" inContext:context] ?: @(YES);
    NSString *viewID = [self stringForKey:@"viewId" inContext:context];
    if (viewID.length > 0) {
        [[FTRumSessionReplay sharedInstance] setExternalHasReplay:hasReplay.boolValue];
    }
}

- (void)setRecordCount:(NSDictionary<NSString *, id> *)context {
    NSString *viewID = [self stringForKey:@"viewId" inContext:context];
    NSNumber *count = [self numberForKey:@"count" inContext:context];
    if (viewID.length == 0 || !count) {
        return;
    }
    [[FTRumSessionReplay sharedInstance] updateExternalRecordCount:count.unsignedIntegerValue viewID:viewID];
}

- (void)writeSegment:(NSDictionary<NSString *, id> *)context {
    NSString *segment = [self stringForKey:@"segment" inContext:context];
    NSString *viewID = [self stringForKey:@"viewId" inContext:context];
    NSString *normalizedSegment = [self normalizedSegmentFromSegment:segment viewID:viewID];
    if (normalizedSegment.length == 0 || viewID.length == 0) {
        return;
    }
    FTRumSessionReplay *replay = [FTRumSessionReplay sharedInstance];
    [replay writeExternalSegment:normalizedSegment viewID:viewID];
}

- (void)telemetryDebug:(NSDictionary<NSString *, id> *)context {
    NSString *identifier = [self stringForKey:@"id" inContext:context] ?: @"debug";
    NSString *message = [self stringForKey:@"message" inContext:context] ?: @"";
    FTInnerLogDebug(@"[Flutter Session Replay][%@] %@", identifier, message);
}

- (void)telemetryError:(NSDictionary<NSString *, id> *)context {
    NSString *message = [self stringForKey:@"message" inContext:context] ?: @"";
    NSString *kind = [self stringForKey:@"kind" inContext:context] ?: @"error";
    NSString *stack = [self stringForKey:@"stack" inContext:context];
    if (stack.length > 0) {
        FTInnerLogError(@"[Flutter Session Replay][%@] %@\n%@", kind, message, stack);
    } else {
        FTInnerLogError(@"[Flutter Session Replay][%@] %@", kind, message);
    }
}

- (id)saveImageResource:(NSDictionary<NSString *, id> *)context {
    NSData *rgbaData = [self dataForKey:@"bytes" inContext:context];
    NSNumber *width = [self numberForKey:@"width" inContext:context];
    NSNumber *height = [self numberForKey:@"height" inContext:context];
    if (!rgbaData || !width || !height) {
        return nil;
    }
    NSData *pngData = [self pngDataFromRGBAData:rgbaData
                                         width:width.integerValue
                                        height:height.integerValue];
    if (!pngData) {
        FTInnerLogError(@"[Flutter Session Replay] Failed to encode image resource.");
        return nil;
    }
    FTRumSessionReplay *replay = [FTRumSessionReplay sharedInstance];
    return [replay saveExternalImageResourceData:pngData mimeType:@"image/png"];
}

- (void)receive:(NSString *)key message:(NSDictionary *)message {
    if (![key isEqualToString:FTMessageKeySessionHasReplay]) {
        return;
    }
    NSDictionary<NSString *, id> *sampleState = @{
        @"sampled": @([message[FT_SESSION_HAS_REPLAY] boolValue]),
        @"sampledForErrorReplay": @([message[FT_RUM_KEY_SAMPLED_FOR_ERROR_REPLAY] boolValue]),
    };
    @synchronized (FTFlutterSessionReplaySampleStateLock()) {
        FTFlutterSessionReplayLastSampleState = [sampleState copy];
    }

    FTSessionReplaySampleStateChangedHandler handler = nil;
    @synchronized (self) {
        self.sampleStateContext = sampleState;
        handler = [self.sampleStateChangedHandler copy];
    }
    if (handler) {
        dispatch_async(dispatch_get_main_queue(), ^{
            handler(sampleState);
        });
    }
}

- (FTFlutterSessionReplaySampleState)sampleStateValue {
    NSDictionary<NSString *, id> *sampleState = nil;
    @synchronized (self) {
        sampleState = [self.sampleStateContext copy];
    }
    if (![sampleState[@"sampled"] boolValue]) {
        return FTFlutterSessionReplaySampleStateNone;
    }
    return [sampleState[@"sampledForErrorReplay"] boolValue]
        ? FTFlutterSessionReplaySampleStateError
        : FTFlutterSessionReplaySampleStateNormal;
}

#pragma mark - Segment normalization

- (NSString *)normalizedSegmentFromSegment:(NSString *)segment viewID:(NSString *)viewID {
    NSData *data = [segment dataUsingEncoding:NSUTF8StringEncoding];
    if (!data) {
        return nil;
    }
    NSError *jsonError = nil;
    id object = [NSJSONSerialization JSONObjectWithData:data
                                                options:NSJSONReadingMutableContainers
                                                  error:&jsonError];
    if (![object isKindOfClass:NSDictionary.class]) {
        FTInnerLogError(@"[Flutter Session Replay] Segment payload is not a JSON object.");
        return nil;
    }
    NSMutableDictionary *segmentJSON = [(NSDictionary *)object mutableCopy];
    if (!segmentJSON[@"viewID"] && viewID.length > 0) {
        segmentJSON[@"viewID"] = viewID;
    }
    if (!segmentJSON[FT_LINK_RUM_KEYS]) {
        id globalContext = segmentJSON[@"globalContext"];
        if ([globalContext isKindOfClass:NSDictionary.class]) {
            segmentJSON[FT_LINK_RUM_KEYS] = globalContext;
        }
    }
    [segmentJSON removeObjectForKey:@"globalContext"];
    if (!segmentJSON[@"source"]) {
        segmentJSON[@"source"] = @"flutter";
    }
    if (![self isValidSegmentJSON:segmentJSON]) {
        return nil;
    }
    NSData *normalizedData = [NSJSONSerialization dataWithJSONObject:segmentJSON
                                                              options:0
                                                                error:&jsonError];
    if (!normalizedData) {
        return nil;
    }
    return [[NSString alloc] initWithData:normalizedData encoding:NSUTF8StringEncoding];
}

- (BOOL)isValidSegmentJSON:(NSDictionary<NSString *, id> *)segmentJSON {
    if (![self isNonEmptyScalarValue:segmentJSON[@"applicationID"]] ||
        ![self isNonEmptyScalarValue:segmentJSON[@"sessionID"]] ||
        ![self isNonEmptyScalarValue:segmentJSON[@"viewID"]]) {
        FTInnerLogError(@"[Flutter Session Replay] Segment payload is missing applicationID, sessionID, or viewID.");
        return NO;
    }
    id recordsValue = segmentJSON[@"records"];
    if (![recordsValue isKindOfClass:NSArray.class] || [(NSArray *)recordsValue count] == 0) {
        FTInnerLogError(@"[Flutter Session Replay] Segment records payload is empty or invalid.");
        return NO;
    }
    for (id item in (NSArray *)recordsValue) {
        if (![item isKindOfClass:NSDictionary.class]) {
            return NO;
        }
        NSDictionary *record = (NSDictionary *)item;
        if (![self isNumberLikeValue:record[@"type"]] ||
            ![self isNumberLikeValue:record[@"timestamp"]]) {
            return NO;
        }
    }
    return YES;
}

#pragma mark - Helpers

- (FTImagePrivacyLevel)nativeImagePrivacyForFlutterValue:(NSInteger)value {
    switch (value) {
        case 0:
            return FTImagePrivacyLevelMaskNone;
        case 1:
            return FTImagePrivacyLevelMaskNonBundledOnly;
        case 2:
        default:
            return FTImagePrivacyLevelMaskAll;
    }
}

- (BOOL)isNonEmptyScalarValue:(id)value {
    if ([value isKindOfClass:NSString.class]) {
        return [(NSString *)value length] > 0;
    }
    if ([value respondsToSelector:@selector(stringValue)]) {
        return [[value stringValue] length] > 0;
    }
    return NO;
}

- (BOOL)isNumberLikeValue:(id)value {
    return [value isKindOfClass:NSNumber.class] || [value isKindOfClass:NSString.class];
}

- (NSString *)stringForKey:(NSString *)key inContext:(NSDictionary<NSString *, id> *)context {
    id value = context[key];
    if ([value isKindOfClass:NSString.class]) {
        return value;
    }
    if ([value respondsToSelector:@selector(stringValue)]) {
        return [value stringValue];
    }
    return nil;
}

- (NSArray<NSString *> *)stringArrayFromValue:(id)value {
    if (![value isKindOfClass:NSArray.class]) {
        return @[];
    }
    NSMutableArray<NSString *> *strings = [NSMutableArray array];
    for (id item in (NSArray *)value) {
        if ([item isKindOfClass:NSString.class] && [(NSString *)item length] > 0) {
            [strings addObject:item];
        }
    }
    return [strings copy];
}

- (NSNumber *)numberForKey:(NSString *)key inContext:(NSDictionary<NSString *, id> *)context {
    id value = context[key];
    if ([value isKindOfClass:NSNumber.class]) {
        return value;
    }
    if ([value isKindOfClass:NSString.class]) {
        return @([(NSString *)value doubleValue]);
    }
    return nil;
}

- (NSData *)dataForKey:(NSString *)key inContext:(NSDictionary<NSString *, id> *)context {
    id value = context[key];
    if ([value isKindOfClass:FlutterStandardTypedData.class]) {
        return [(FlutterStandardTypedData *)value data];
    }
    if ([value isKindOfClass:NSData.class]) {
        return value;
    }
    return nil;
}

- (NSData *)pngDataFromRGBAData:(NSData *)rgbaData width:(NSInteger)width height:(NSInteger)height {
    if (width <= 0 || height <= 0) {
        return nil;
    }
    NSUInteger expectedLength = (NSUInteger)width * (NSUInteger)height * 4;
    if (rgbaData.length < expectedLength) {
        return nil;
    }
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)rgbaData);
    if (!colorSpace || !provider) {
        if (provider) CGDataProviderRelease(provider);
        if (colorSpace) CGColorSpaceRelease(colorSpace);
        return nil;
    }
    CGImageRef imageRef = CGImageCreate((size_t)width,
                                        (size_t)height,
                                        8,
                                        32,
                                        (size_t)width * 4,
                                        colorSpace,
                                        kCGBitmapByteOrder32Big | kCGImageAlphaLast,
                                        provider,
                                        NULL,
                                        false,
                                        kCGRenderingIntentDefault);
    NSData *pngData = nil;
    if (imageRef) {
        pngData = UIImagePNGRepresentation([UIImage imageWithCGImage:imageRef]);
        CGImageRelease(imageRef);
    }
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(colorSpace);
    return pngData;
}

@end
