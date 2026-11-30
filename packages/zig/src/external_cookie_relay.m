#import <Foundation/Foundation.h>
#import <WebKit/WebKit.h>
#include <errno.h>
#include <poll.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>
#include <fcntl.h>

typedef bool (*CraftExternalRelayPolicy)(void *, void *);

static BOOL waitForSocket(int fd, short events, uint64_t deadline) {
    uint64_t now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
    if (now >= deadline) return NO;
    struct pollfd pfd = {.fd = fd, .events = events};
    int timeout = (int)((deadline - now + NSEC_PER_MSEC - 1) / NSEC_PER_MSEC);
    return poll(&pfd, 1, timeout) == 1 && (pfd.revents & (events | POLLHUP)) != 0;
}

static NSData *exchange(NSString *path, NSData *request) {
    const char *file = path.fileSystemRepresentation;
    const char *parent = path.stringByDeletingLastPathComponent.fileSystemRepresentation;
    struct stat folderInfo, socketInfo;
    struct sockaddr_un address = {.sun_family = AF_UNIX};
    if (!file || !parent || strlen(file) >= sizeof(address.sun_path) ||
        stat(parent, &folderInfo) || !S_ISDIR(folderInfo.st_mode) ||
        folderInfo.st_uid != geteuid() || (folderInfo.st_mode & 077) ||
        lstat(file, &socketInfo) || !S_ISSOCK(socketInfo.st_mode) || socketInfo.st_uid != geteuid()) return nil;
    strlcpy(address.sun_path, file, sizeof(address.sun_path));
    address.sun_len = SUN_LEN(&address);
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0) return nil;
    NSData *result = nil;
    const int enabled = 1;
    const uint64_t deadline = clock_gettime_nsec_np(CLOCK_UPTIME_RAW) + 12 * NSEC_PER_SEC;
    if (fcntl(fd, F_SETFL, O_NONBLOCK) < 0 ||
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, sizeof(enabled)) < 0) goto done;
    if (connect(fd, (const struct sockaddr *)&address, address.sun_len) < 0) {
        if (errno != EINPROGRESS || !waitForSocket(fd, POLLOUT, deadline)) goto done;
        int error = 0;
        socklen_t len = sizeof(error);
        if (getsockopt(fd, SOL_SOCKET, SO_ERROR, &error, &len) < 0 || error) goto done;
    }
    uid_t peer;
    gid_t group;
    if (getpeereid(fd, &peer, &group) < 0 || peer != geteuid()) goto done;
    for (NSUInteger offset = 0; offset < request.length;) {
        if (!waitForSocket(fd, POLLOUT, deadline)) goto done;
        ssize_t count = write(fd, (const char *)request.bytes + offset, request.length - offset);
        if (count <= 0) goto done;
        offset += (NSUInteger)count;
    }
    {
        NSMutableData *line = [NSMutableData data];
        while (waitForSocket(fd, POLLIN, deadline)) {
            char buffer[2048];
            ssize_t count = read(fd, buffer, sizeof(buffer));
            if (count <= 0) break;
            char *end = memchr(buffer, '\n', (size_t)count);
            NSUInteger length = end ? (NSUInteger)(end - buffer) : (NSUInteger)count;
            if (line.length + length > 32768) break;
            [line appendBytes:buffer length:length];
            if (end) {
                result = line;
                break;
            }
        }
    }
done:
    close(fd);
    return result;
}

@interface CraftExternalCookieRelay : NSObject <WKScriptMessageHandlerWithReply>
@property(nonatomic, copy) NSString *socketPath;
@property(nonatomic, copy) NSString *cookieName;
@property(nonatomic) CraftExternalRelayPolicy allowed;
@property(nonatomic) NSUInteger pending;
@end

@implementation CraftExternalCookieRelay
- (BOOL)allowsView:(WKWebView *)view frame:(WKFrameInfo *)frame {
    if (!view || !frame.isMainFrame ||
        ![frame.securityOrigin.protocol isEqualToString:@"https"] ||
        !self.allowed((__bridge void *)view, (__bridge void *)frame)) return NO;
    NSURL *current = view.URL;
    NSInteger port = current.port ? current.port.integerValue : 443;
    NSInteger framePort = frame.securityOrigin.port ?: 443;
    return [current.scheme isEqualToString:@"https"] && current.host.length &&
        frame.securityOrigin.host.length && port == framePort &&
        [current.host caseInsensitiveCompare:frame.securityOrigin.host] == NSOrderedSame;
}

- (void)userContentController:(WKUserContentController *)controller
       didReceiveScriptMessage:(WKScriptMessage *)message
                  replyHandler:(void (^)(id, NSString *))reply {
    (void)controller;
    WKWebView *view = message.webView;
    WKFrameInfo *frame = message.frameInfo;
    if (![self allowsView:view frame:frame]) {
        reply(nil, @"Cookie relay is available only to the configured HTTPS document.");
        return;
    }
    NSDictionary *payload = [message.body isKindOfClass:NSDictionary.class] ? message.body : nil;
    NSData *body = payload && [NSJSONSerialization isValidJSONObject:payload]
        ? [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil] : nil;
    if (!body || body.length > 4096 || self.pending >= 4) {
        reply(nil, @"Cookie relay request is invalid or busy.");
        return;
    }
    self.pending++;
    [view.configuration.websiteDataStore.httpCookieStore getAllCookies:^(NSArray<NSHTTPCookie *> *cookies) {
        NSString *credential = nil;
        for (NSHTTPCookie *cookie in cookies) {
            if (![cookie.name isEqualToString:self.cookieName] || !cookie.isHTTPOnly || !cookie.isSecure ||
                ![cookie.path isEqualToString:@"/"] ||
                [cookie.domain caseInsensitiveCompare:frame.securityOrigin.host] != NSOrderedSame ||
                (cookie.expiresDate && cookie.expiresDate.timeIntervalSinceNow <= 0)) continue;
            if (credential) { credential = nil; break; }
            credential = cookie.value;
        }
        if (!credential.length || credential.length > 4096 || ![self allowsView:view frame:frame]) {
            self.pending--;
            reply(nil, @"The configured site cookie is unavailable.");
            return;
        }
        NSMutableData *request = [[NSJSONSerialization dataWithJSONObject:@{@"cookie": credential, @"request": payload}
                                                                     options:0 error:nil] mutableCopy];
        [request appendBytes:"\n" length:1];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSData *response = exchange(self.socketPath, request);
            id decoded = response ? [NSJSONSerialization JSONObjectWithData:response options:0 error:nil] : nil;
            NSDictionary *object = [decoded isKindOfClass:NSDictionary.class] ? decoded : nil;
            NSNumber *status = [object[@"status"] isKindOfClass:NSNumber.class] ? object[@"status"] : nil;
            NSString *body = [object[@"body"] isKindOfClass:NSString.class] ? object[@"body"] : nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                self.pending--;
                if (![self allowsView:view frame:frame] || !body || !status ||
                    status.integerValue < 200 || status.integerValue > 599 || [body containsString:credential]) {
                    reply(nil, @"Cookie relay did not return a valid response.");
                    return;
                }
                reply(@{@"status": status, @"body": body}, nil);
            });
        });
    }];
}
@end

void craft_install_external_cookie_relay(void *controller, void *path, void *name, CraftExternalRelayPolicy allowed) {
    CraftExternalCookieRelay *handler = [CraftExternalCookieRelay new];
    handler.socketPath = (__bridge NSString *)path;
    handler.cookieName = (__bridge NSString *)name;
    handler.allowed = allowed;
    [(__bridge WKUserContentController *)controller addScriptMessageHandlerWithReply:handler
                                                                       contentWorld:WKContentWorld.pageWorld
                                                                               name:@"craftExternalCookieRelay"];
}
