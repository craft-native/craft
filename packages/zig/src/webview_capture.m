#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#include <math.h>

typedef bool (*CraftCapturePolicy)(void *, void *);

@interface CraftWebViewCapture : NSObject <WKScriptMessageHandlerWithReply>
@property(nonatomic) CraftCapturePolicy allowed;
@end

@implementation CraftWebViewCapture
- (void)userContentController:(WKUserContentController *)controller
       didReceiveScriptMessage:(WKScriptMessage *)message
                  replyHandler:(void (^)(id, NSString *))reply {
    (void)controller;
    WKWebView *view = message.webView;
    if (!view || !message.frameInfo.isMainFrame ||
        !self.allowed((__bridge void *)view, (__bridge void *)message.frameInfo)) {
        reply(nil, @"Capture is available only to the app's main document.");
        return;
    }

    NSDictionary *args = [message.body isKindOfClass:NSDictionary.class] ? message.body : nil;
    double values[4];
    NSArray<NSString *> *fields = @[@"x", @"y", @"width", @"height"];
    for (NSUInteger i = 0; i < fields.count; i++) {
        id number = args[fields[i]];
        if (![number isKindOfClass:NSNumber.class]) {
            reply(nil, @"Provide a capture rectangle within the webview.");
            return;
        }
        values[i] = [number doubleValue];
        if (!isfinite(values[i]) || values[i] < 0 || values[i] > 1) {
            reply(nil, @"Provide a capture rectangle within the webview.");
            return;
        }
    }

    NSRect bounds = view.bounds;
    CGFloat width = NSWidth(bounds) * MIN(values[2], 1 - values[0]);
    CGFloat height = NSHeight(bounds) * MIN(values[3], 1 - values[1]);
    if (width < 1 || height < 1 || !view.window || view.loading) {
        reply(nil, @"Wait for the visible page to finish loading before capturing it.");
        return;
    }
    // WKWebView uses top-left view coordinates for content snapshots.
    WKSnapshotConfiguration *config = [WKSnapshotConfiguration new];
    config.rect = NSMakeRect(NSMinX(bounds) + NSWidth(bounds) * values[0],
                             NSMinY(bounds) + NSHeight(bounds) * values[1], width, height);
    config.snapshotWidth = @(MIN(width, sqrt(4000000 * width / height) / MAX(1, view.window.backingScaleFactor)));
    config.afterScreenUpdates = YES;
    NSURL *url = view.URL;
    [view takeSnapshotWithConfiguration:config completionHandler:^(NSImage *image, NSError *error) {
        if (error || !image || view.loading || ![view.URL isEqual:url]) {
            reply(nil, @"Could not capture the current page.");
            return;
        }
        CGRect imageRect = NSMakeRect(0, 0, image.size.width, image.size.height);
        CGImageRef pixels = [image CGImageForProposedRect:&imageRect context:nil hints:nil];
        NSBitmapImageRep *bitmap = pixels ? [[NSBitmapImageRep alloc] initWithCGImage:pixels] : nil;
        NSData *png = [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        if (!png.length || png.length > 10 * 1024 * 1024) {
            reply(nil, @"The preview could not be encoded as a PNG under 10 MiB.");
            return;
        }
        reply([@"data:image/png;base64," stringByAppendingString:[png base64EncodedStringWithOptions:0]], nil);
    }];
}
@end

void craft_install_webview_capture(void *controller, CraftCapturePolicy allowed) {
    if (@available(macOS 11.0, *)) {
        CraftWebViewCapture *handler = [CraftWebViewCapture new];
        handler.allowed = allowed;
        [(__bridge WKUserContentController *)controller addScriptMessageHandlerWithReply:handler
                                                                           contentWorld:WKContentWorld.pageWorld
                                                                                   name:@"craftWebViewCapture"];
    }
}

// Route one request into the direct iframe under the selected point. The
// cross-frame message carries a nonce only; the result stays in a named world
// and returns through WebKit, never through the embedded page's message bus.
@interface CraftEmbeddedElementRequest : NSObject
@property(nonatomic, weak) WKWebView *view;
@property(nonatomic, strong) NSURL *url;
@property(nonatomic, strong) NSDictionary *geometry;
@property(nonatomic, strong) WKFrameInfo *frame;
@property(nonatomic) BOOL resolving;
@property(nonatomic, copy) void (^reply)(id, NSString *);
@end
@implementation CraftEmbeddedElementRequest
@end

@interface CraftEmbeddedElement : NSObject <WKScriptMessageHandlerWithReply>
@property(nonatomic) CraftCapturePolicy allowed;
@property(nonatomic, strong) WKContentWorld *world;
@property(nonatomic, copy) NSString *nonce;
@property(nonatomic, strong) CraftEmbeddedElementRequest *pending;
@end

static BOOL sameEmbeddedOrigin(NSURL *url, NSString *origin) {
    NSURLComponents *left = url ? [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO] : nil;
    NSURLComponents *right = [NSURLComponents componentsWithString:origin];
    if (!left.host || !right.host || ![left.scheme isEqualToString:right.scheme]) return NO;
    NSNumber *defaultPort = [left.scheme isEqualToString:@"https"] ? @443 : @80;
    return [left.host.lowercaseString isEqualToString:right.host.lowercaseString]
        && [(left.port ?: defaultPort) isEqualToNumber:(right.port ?: defaultPort)];
}

@implementation CraftEmbeddedElement
- (void)complete:(NSString *)nonce value:(id)value error:(NSString *)error {
    if (![self.nonce isEqualToString:nonce]) return;
    CraftEmbeddedElementRequest *request = self.pending;
    self.pending = nil;
    self.nonce = nil;
    request.reply(value, error);
}

- (void)resolve:(NSString *)nonce {
    if (![self.nonce isEqualToString:nonce]) return;
    CraftEmbeddedElementRequest *request = self.pending;
    NSDictionary *geometry = request.geometry;
    WKFrameInfo *frame = request.frame;
    if (!geometry || !frame) return;
    WKWebView *view = request.view;
    if (!view || ![view.URL isEqual:request.url] || !sameEmbeddedOrigin(frame.request.URL, geometry[@"origin"])) {
        [self complete:nonce value:nil error:@"The preview navigated before its element could be selected."];
        return;
    }
    request.resolving = YES;
    [view callAsyncJavaScript:
        @"const node = document.elementFromPoint(x * innerWidth, y * innerHeight);"
         "if (!node) return null;"
         "const rect = node.getBoundingClientRect();"
         "const left = Math.max(0, rect.left), top = Math.max(0, rect.top);"
         "const w = Math.min(innerWidth, rect.right) - left, h = Math.min(innerHeight, rect.bottom) - top;"
         "if (!(w > 0 && h > 0)) return null;"
         "return { tag: node.localName.slice(0, 40), id: node.id.slice(0, 80),"
         "x: left / innerWidth, y: top / innerHeight, width: w / innerWidth, height: h / innerHeight };"
                     arguments:@{@"x": geometry[@"x"], @"y": geometry[@"y"]}
                       inFrame:frame inContentWorld:self.world completionHandler:^(id result, NSError *error) {
        BOOL valid = !error && [result isKindOfClass:NSDictionary.class] && [view.URL isEqual:request.url];
        [self complete:nonce value:valid ? result : nil
                  error:valid ? nil : @"No visible element could be selected in the preview."];
    }];
}

- (void)userContentController:(WKUserContentController *)controller
       didReceiveScriptMessage:(WKScriptMessage *)message
                  replyHandler:(void (^)(id, NSString *))reply {
    (void)controller;
    WKWebView *view = message.webView;
    if ([message.name isEqualToString:@"craftEmbeddedElementRelay"]) {
        NSString *nonce = [message.body isKindOfClass:NSString.class] ? message.body : nil;
        if (!message.frameInfo.isMainFrame && self.pending.view && self.pending.view == view
            && nonce && [self.nonce isEqualToString:nonce] && !self.pending.frame && !self.pending.resolving) {
            self.pending.frame = message.frameInfo;
            [self resolve:nonce];
        }
        reply(@YES, nil);
        return;
    }

    if (!view || !message.frameInfo.isMainFrame ||
        !self.allowed((__bridge void *)view, (__bridge void *)message.frameInfo)) {
        reply(nil, @"Element selection is available only to the app's main document.");
        return;
    }
    NSDictionary *args = [message.body isKindOfClass:NSDictionary.class] ? message.body : nil;
    NSNumber *x = args[@"x"], *y = args[@"y"];
    if (![x isKindOfClass:NSNumber.class] || ![y isKindOfClass:NSNumber.class]
        || !isfinite(x.doubleValue) || !isfinite(y.doubleValue)
        || x.doubleValue < 0 || x.doubleValue >= 1 || y.doubleValue < 0 || y.doubleValue >= 1) {
        reply(nil, @"Provide a point inside the webview.");
        return;
    }
    if (self.pending) {
        reply(nil, @"An element selection is already in progress.");
        return;
    }

    NSString *nonce = NSUUID.UUID.UUIDString;
    CraftEmbeddedElementRequest *request = [CraftEmbeddedElementRequest new];
    request.view = view;
    request.url = view.URL;
    request.reply = reply;
    self.pending = request;
    self.nonce = nonce;
    [view callAsyncJavaScript:
        @"const px = x * innerWidth, py = y * innerHeight;"
         "const frame = document.elementFromPoint(px, py);"
         "if (!(frame instanceof HTMLIFrameElement) || !frame.hasAttribute('sandbox') || !frame.contentWindow) return null;"
         "const url = new URL(frame.src, location.href);"
         "if (!/^https?:$/.test(url.protocol)) return null;"
         "const rect = frame.getBoundingClientRect();"
         "if (!rect.width || !rect.height) return null;"
         "frame.contentWindow.postMessage({craftEmbeddedElement: nonce}, url.origin);"
         "return { x: (px - rect.left) / rect.width, y: (py - rect.top) / rect.height, origin: url.origin };"
                     arguments:@{@"x": x, @"y": y, @"nonce": nonce}
                       inFrame:nil inContentWorld:self.world completionHandler:^(id result, NSError *error) {
        if (![self.nonce isEqualToString:nonce]) return;
        if (error || ![result isKindOfClass:NSDictionary.class]) {
            [self complete:nonce value:nil error:@"Select an element inside a visible embedded preview."];
            return;
        }
        request.geometry = result;
        [self resolve:nonce];
    }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        [self complete:nonce value:nil error:@"The embedded preview did not answer the selection."];
    });
}
@end

void craft_install_embedded_element(void *rawController, CraftCapturePolicy allowed) {
    if (@available(macOS 11.0, *)) {
        WKUserContentController *controller = (__bridge WKUserContentController *)rawController;
        CraftEmbeddedElement *handler = [CraftEmbeddedElement new];
        handler.allowed = allowed;
        handler.world = [WKContentWorld worldWithName:@"CraftEmbeddedElement"];
        [controller addScriptMessageHandlerWithReply:handler contentWorld:WKContentWorld.pageWorld name:@"craftEmbeddedElement"];
        [controller addScriptMessageHandlerWithReply:handler contentWorld:handler.world name:@"craftEmbeddedElementRelay"];
        NSString *source =
            @"if (window !== window.top && window.parent === window.top) {"
             "window.addEventListener('message', event => {"
             "const nonce = event.data?.craftEmbeddedElement;"
             "if (event.isTrusted && event.source === window.parent && typeof nonce === 'string' && /^[A-F0-9-]{36}$/.test(nonce))"
             "window.webkit.messageHandlers.craftEmbeddedElementRelay.postMessage(nonce).catch(() => {});"
             "});"
             "}";
        [controller addUserScript:[[WKUserScript alloc] initWithSource:source
                                                      injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                                                   forMainFrameOnly:NO inContentWorld:handler.world]];
    }
}
