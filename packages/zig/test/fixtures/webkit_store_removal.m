#import <WebKit/WebKit.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// A controlled public WebKit boundary holds wrappers and clear completions
// independently. The SDK fixture exercises the real network process/storage.
static unsigned materializations;
static NSMapTable<NSUUID *, id> *stores;
static NSMutableSet<NSUUID *> *identifiers;
static NSMutableDictionary<NSUUID *, id> *pending, *pendingClears;
static NSMutableArray<NSUUID *> *requests;

@interface FixtureWebsiteDataStore : NSObject
@property(nonatomic, strong) NSUUID *identifier;
+ (void)fetchAllDataStoreIdentifiers:(void (^)(NSArray<NSUUID *> *))completion;
+ (instancetype)dataStoreForIdentifier:(NSUUID *)identifier;
+ (NSSet *)allWebsiteDataTypes;
- (void)removeDataOfTypes:(NSSet *)types modifiedSince:(NSDate *)date completionHandler:(void (^)(void))completion;
+ (void)removeDataStoreForIdentifier:(NSUUID *)identifier completionHandler:(void (^)(NSError *))completion;
@end
@implementation FixtureWebsiteDataStore
+ (void)fetchAllDataStoreIdentifiers:(void (^)(NSArray<NSUUID *> *))completion {
    dispatch_async(dispatch_get_main_queue(), ^{ completion(identifiers.allObjects); });
}
+ (instancetype)dataStoreForIdentifier:(NSUUID *)identifier {
    materializations++;
    return [stores objectForKey:identifier];
}
+ (NSSet *)allWebsiteDataTypes { return [NSSet set]; }
- (void)removeDataOfTypes:(NSSet *)types modifiedSince:(NSDate *)date completionHandler:(void (^)(void))completion {
    pendingClears[self.identifier] = [completion copy];
}
+ (void)removeDataStoreForIdentifier:(NSUUID *)identifier completionHandler:(void (^)(NSError *))completion {
    [requests addObject:identifier]; pending[identifier] = [completion copy];
}
@end

#define WKWebsiteDataStore FixtureWebsiteDataStore
#include "../../src/webkit_preferences.m"
#undef WKWebsiteDataStore

typedef struct { unsigned calls; void *error; } Result;
static void finished(void *context, void *error) {
    Result *result = context; result->calls++; result->error = error;
}
static void require(BOOL condition, const char *message) {
    if (!condition) { fprintf(stderr, "%s (materializations=%u, requests=%lu)\n", message, materializations, (unsigned long)requests.count); exit(1); }
}
static void waitFor(BOOL (^condition)(void), NSTimeInterval seconds) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (!condition() && deadline.timeIntervalSinceNow > 0)
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.001]];
    require(condition(), "Timed out waiting for fixture progress");
}
static void drain(void) {
    __block BOOL done = NO; dispatch_async(dispatch_get_main_queue(), ^{ done = YES; });
    waitFor(^BOOL { return done; }, 2);
}
static FixtureWebsiteDataStore *makeStore(NSUUID *identifier) {
    FixtureWebsiteDataStore *store = [FixtureWebsiteDataStore new]; store.identifier = identifier;
    [stores setObject:store forKey:identifier]; [identifiers addObject:identifier]; return store;
}
static void clear(NSUUID *identifier) {
    void (^completion)(void) = pendingClears[identifier]; [pendingClears removeObjectForKey:identifier];
    require(completion != nil, "No pending clear"); completion(); drain();
}
static void answer(NSUUID *identifier, NSError *error) {
    void (^completion)(NSError *) = pending[identifier]; [pending removeObjectForKey:identifier];
    require(completion != nil, "No pending removal"); if (!error) [identifiers removeObject:identifier]; completion(error);
}

int main(void) {
    @autoreleasepool {
        stores = [NSMapTable strongToWeakObjectsMapTable]; identifiers = [NSMutableSet set];
        pending = [NSMutableDictionary dictionary]; pendingClears = [NSMutableDictionary dictionary]; requests = [NSMutableArray array];
        NSUUID *firstID = [NSUUID UUID], *secondID = [NSUUID UUID];
        __attribute__((objc_precise_lifetime)) FixtureWebsiteDataStore *held;
        __attribute__((objc_precise_lifetime)) FixtureWebsiteDataStore *heldOther;
        @autoreleasepool { held = makeStore(firstID); heldOther = makeStore(secondID); }
        uuid_t bytes; [firstID getUUIDBytes:bytes]; Result first = {0}, second = {0};
        craft_webview_remove_data_store(bytes, &first, finished);
        [secondID getUUIDBytes:bytes]; craft_webview_remove_data_store(bytes, &second, finished);
        memset(bytes, 0, sizeof(bytes)); // Each asynchronous operation owns its UUID.
        waitFor(^BOOL { return pendingClears.count == 2; }, 2);
        require(first.calls == 0 && second.calls == 0 && requests.count == 0, "Removal completed before clearing");
        clear(firstID);
        require(requests.count == 0, "Clear completion removed a still-retained store wrapper");
        held = nil; waitFor(^BOOL { return requests.count == 1; }, 2);
        require([requests[0] isEqual:firstID] && second.calls == 0, "One profile's release unlocked another profile");
        // The reverse order must also wait: releasing a wrapper alone does not
        // establish that the framework has finished clearing cached cookies.
        heldOther = nil; drain(); require(requests.count == 1, "Wrapper release bypassed the pending clear");
        clear(secondID); waitFor(^BOOL { return requests.count == 2; }, 2);
        NSError *error = [NSError errorWithDomain:@"fixture.disk" code:WKErrorUnknown userInfo:nil];
        answer(secondID, error);
        require(second.calls == 1 && second.error == (__bridge void *)error && first.calls == 0, "Failure was retried, swallowed or sent to another caller");
        answer(firstID, nil);
        require(first.calls == 1 && first.error == NULL, "Success did not complete once");
        // An absent identifier must not be recreated merely to clear it.
        [firstID getUUIDBytes:bytes]; Result absent = {0}; craft_webview_remove_data_store(bytes, &absent, finished);
        waitFor(^BOOL { return requests.count == 3; }, 2); answer(firstID, nil);
        require(absent.calls == 1 && absent.error == NULL && materializations == 2, "Repeat removal recreated a store");

        // Bound the wait after clearing. A late release after failure must
        // not delete a subsequently reused profile or invoke a recycled context.
        NSUUID *stuck = [NSUUID UUID]; [stuck getUUIDBytes:bytes]; @autoreleasepool { held = makeStore(stuck); }
        Result timeout = {0}; Result *timeoutResult = &timeout; craft_webview_remove_data_store(bytes, &timeout, finished);
        waitFor(^BOOL { return pendingClears[stuck] != nil; }, 2); clear(stuck);
        waitFor(^BOOL { return timeoutResult->calls != 0; }, 6);
        require(timeout.calls == 1 && timeout.error != NULL && requests.count == 3, "Retained wrapper did not fail once without removal");
        @autoreleasepool { heldOther = makeStore(stuck); } Result replacement = {0}; craft_webview_remove_data_store(bytes, &replacement, finished);
        waitFor(^BOOL { return pendingClears[stuck] != nil; }, 2); clear(stuck);
        heldOther = nil; waitFor(^BOOL { return requests.count == 4; }, 2); answer(stuck, nil);
        held = nil; drain();
        require(timeout.calls == 1 && replacement.calls == 1 && replacement.error == NULL && requests.count == 4, "Late release removed a replacement or reused a completed callback");
        puts("profile removal ownership and completion checks passed");
    }
    return 0;
}
