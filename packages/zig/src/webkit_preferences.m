#import <WebKit/WebKit.h>
#import <objc/runtime.h>
#include <errno.h>

typedef void (*CraftDataStoreCompletion)(void *, void *);

static char storeReleaseKey;

@interface CraftStoreRelease : NSObject
@property(nonatomic, copy) dispatch_block_t released;
@end
@implementation CraftStoreRelease
- (void)dealloc { if (_released) _released(); }
@end

API_AVAILABLE(macos(14.0))
@interface CraftStoreRemoval : NSObject
@property(nonatomic, strong) NSUUID *identifier;
@property(nonatomic) void *context;
@property(nonatomic) CraftDataStoreCompletion completion;
@property(nonatomic) BOOL completed;
@property(nonatomic) BOOL removing;
@property(nonatomic) BOOL cleared;
@property(nonatomic) BOOL released;
- (void)remove;
- (void)didClear;
- (void)finish:(NSError *)error;
@end
@implementation CraftStoreRemoval
- (void)finish:(NSError *)error {
    if (self.completed) return;
    self.completed = YES;
    self.completion(self.context, (__bridge void *)error);
    self.context = NULL;
    self.completion = NULL;
}
- (void)remove {
    if (self.completed || self.removing || !self.cleared || !self.released) return;
    self.removing = YES;
    // Clearing removes cached cookies, but also keeps a network session alive.
    // Only remove the files after its wrapper has actually been released.
    [WKWebsiteDataStore removeDataStoreForIdentifier:self.identifier completionHandler:^(NSError *error) {
        [self finish:error];
    }];
}
- (void)didClear {
    self.cleared = YES;
    [self remove];
    // The clearing operation has completed, so timing out this ownership wait
    // cannot leave an in-flight clear running against a reopened profile.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (!self.removing) {
            NSError *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:ETIMEDOUT userInfo:@{
                NSLocalizedDescriptionKey: @"Timed out waiting for the named WebKit store to be released"
            }];
            [self finish:error];
        }
    });
}

@end

void craft_webview_remove_data_store(const unsigned char *identifier, void *context, CraftDataStoreCompletion completion) {
    if (@available(macOS 14.0, *)) {
        CraftStoreRemoval *operation = [CraftStoreRemoval new];
        operation.identifier = [[NSUUID alloc] initWithUUIDBytes:identifier];
        operation.context = context;
        operation.completion = completion;
        [WKWebsiteDataStore fetchAllDataStoreIdentifiers:^(NSArray<NSUUID *> *identifiers) {
            if (![identifiers containsObject:operation.identifier]) {
                // An absent profile must not be recreated merely to clear it.
                operation.cleared = YES; operation.released = YES;
                [operation remove];
                return;
            }
            @autoreleasepool {
                WKWebsiteDataStore *store = [WKWebsiteDataStore dataStoreForIdentifier:operation.identifier];
                // A main-queue dispatch can run before AppKit's autorelease
                // pool drains. Observe release without retaining the wrapper;
                // the observer owns only this operation, never the store.
                CraftStoreRelease *observer = [CraftStoreRelease new];
                observer.released = ^{
                    dispatch_async(dispatch_get_main_queue(), ^{
                        operation.released = YES;
                        [operation remove];
                    });
                };
                objc_setAssociatedObject(store, &storeReleaseKey, observer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [store removeDataOfTypes:[WKWebsiteDataStore allWebsiteDataTypes]
                           modifiedSince:[NSDate distantPast]
                      completionHandler:^{ [operation didClear]; }];
            }
        }];
    } else {
        NSError *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFeatureUnsupportedError userInfo:nil];
        completion(context, (__bridge void *)error);
    }
}

int craft_webview_supports_transparency(void) {
#if defined(CRAFT_PUBLIC_APIS_ONLY)
    return 0;
#else
    return 1;
#endif
}

int craft_webview_make_transparent(void *view) {
#if defined(CRAFT_PUBLIC_APIS_ONLY)
    (void)view;
    return 0;
#else
    @try {
        [(__bridge WKWebView *)view setValue:@NO forKey:@"drawsBackground"];
        return 1;
    } @catch (NSException *exception) {
        (void)exception;
        return 0;
    }
#endif
}
