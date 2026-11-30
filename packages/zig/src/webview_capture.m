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
