//! Native bridge trust follows app-directed loads, never page navigation.
//! The platform supplies canonical URL parts and unforgeable frame metadata.
const std = @import("std");

pub const URL = struct {
    scheme: []const u8,
    host: []const u8,
    port: u64 = 0,
    path: []const u8 = "",

    fn effectivePort(self: URL) u64 {
        if (self.port != 0) return self.port;
        if (std.ascii.eqlIgnoreCase(self.scheme, "https")) return 443;
        if (std.ascii.eqlIgnoreCase(self.scheme, "http")) return 80;
        return 0;
    }
};

pub fn parseURL(raw: []const u8) ?URL {
    const trimmed = std.mem.trim(u8, raw, " \t\r\n");
    if (trimmed.len == 0) return null;

    const colon = std.mem.indexOfScalar(u8, trimmed, ':') orelse return null;
    if (colon == 0) return null;
    const scheme = trimmed[0..colon];
    const rest = trimmed[colon + 1 ..];

    // Strip query and fragment from the remainder before parsing authority/path.
    const no_frag = if (std.mem.indexOfScalar(u8, rest, '#')) |i| rest[0..i] else rest;
    const no_query = if (std.mem.indexOfScalar(u8, no_frag, '?')) |i| no_frag[0..i] else no_frag;

    if (!std.mem.startsWith(u8, no_query, "//")) {
        return .{
            .scheme = scheme,
            .host = "",
            .port = 0,
            .path = no_query,
        };
    }

    // Reject backslashes, ASCII control chars, whitespace, or userinfo (@) in
    // the authority so WHATWG URL parsers in WebViews cannot diverge from
    // parseURL() (e.g. https://evil.com\@trusted.example/).
    const after_slashes = no_query[2..];
    const path_start = std.mem.indexOfScalar(u8, after_slashes, '/');
    const authority = if (path_start) |i| after_slashes[0..i] else after_slashes;
    const path = if (path_start) |i| after_slashes[i..] else "/";

    for (authority) |ch| {
        if (ch == '\\' or ch == '@' or ch <= 0x20 or ch == 0x7f) return null;
    }

    const hostport = authority;

    // Handle IPv6 bracketed host: [::1]:8080
    if (hostport.len > 0 and hostport[0] == '[') {
        const close_bracket = std.mem.indexOfScalar(u8, hostport, ']') orelse return null;
        const host = hostport[0 .. close_bracket + 1];
        const after_bracket = hostport[close_bracket + 1 ..];
        var port: u64 = 0;
        if (after_bracket.len > 0) {
            if (after_bracket[0] != ':') return null;
            port = std.fmt.parseInt(u64, after_bracket[1..], 10) catch return null;
            if (port == 0 or port > 65535) return null;
        }
        return .{ .scheme = scheme, .host = host, .port = port, .path = path };
    }

    if (std.mem.lastIndexOfScalar(u8, hostport, ':')) |pcolon| {
        const host = hostport[0..pcolon];
        if (host.len == 0 and (std.ascii.eqlIgnoreCase(scheme, "http") or std.ascii.eqlIgnoreCase(scheme, "https"))) return null;
        const port_str = hostport[pcolon + 1 ..];
        const port = std.fmt.parseInt(u64, port_str, 10) catch return null;
        if (port == 0 or port > 65535) return null;
        return .{ .scheme = scheme, .host = host, .port = port, .path = path };
    }

    if (hostport.len == 0 and (std.ascii.eqlIgnoreCase(scheme, "http") or std.ascii.eqlIgnoreCase(scheme, "https"))) return null;

    return .{ .scheme = scheme, .host = hostport, .port = 0, .path = path };
}

pub fn sameOrigin(trusted: URL, candidate: URL) bool {
    return std.ascii.eqlIgnoreCase(trusted.scheme, candidate.scheme) and
        std.ascii.eqlIgnoreCase(trusted.host, candidate.host) and
        trusted.effectivePort() == candidate.effectivePort();
}

pub fn allowsNavigation(trusted: URL, candidate: URL, inline_html: bool) bool {
    if (!sameOrigin(trusted, candidate)) return false;
    if (inline_html) return false;
    if (std.ascii.eqlIgnoreCase(trusted.scheme, "file"))
        return std.mem.eql(u8, trusted.path, candidate.path);
    return (std.ascii.eqlIgnoreCase(trusted.scheme, "https") or
        std.ascii.eqlIgnoreCase(trusted.scheme, "http")) and trusted.host.len > 0;
}

pub fn allowsBridge(trusted: URL, frame_origin: URL, frame_url: URL, main_frame: bool, inline_html: bool) bool {
    if (!main_frame or !sameOrigin(trusted, frame_origin)) return false;
    if (inline_html and std.ascii.eqlIgnoreCase(frame_url.scheme, "about") and
        std.mem.eql(u8, frame_url.path, "blank")) return true;
    if (inline_html) return sameOrigin(trusted, frame_url) and std.mem.eql(u8, trusted.path, frame_url.path);
    return allowsNavigation(trusted, frame_url, false);
}

test "bridge messages require the trusted origin and main frame" {
    const local = URL{ .scheme = "https", .host = "app.example", .path = "/" };
    const remote = URL{ .scheme = "https", .host = "evil.example", .path = "/" };
    try std.testing.expect(allowsBridge(local, local, local, true, false));
    try std.testing.expect(!allowsBridge(local, remote, remote, true, false));
    try std.testing.expect(!allowsBridge(local, local, local, false, false));
    try std.testing.expect(!allowsBridge(local, remote, local, true, false));
    try std.testing.expect(!allowsNavigation(local, .{ .scheme = "https", .host = "app.example", .port = 8443 }, false));
    try std.testing.expect(!allowsNavigation(local, .{ .scheme = "http", .host = "app.example" }, false));
    try std.testing.expect(allowsNavigation(local, .{ .scheme = "HTTPS", .host = "APP.EXAMPLE", .port = 443, .path = "/next" }, false));
}

test "inline HTML and file documents cannot navigate into other privileged documents" {
    const file = URL{ .scheme = "file", .host = "", .path = "/app/index.html" };
    try std.testing.expect(allowsNavigation(file, file, false));
    try std.testing.expect(!allowsNavigation(file, .{ .scheme = "file", .host = "", .path = "/tmp/evil.html" }, false));
    const html = URL{ .scheme = "http", .host = "localhost", .path = "/" };
    try std.testing.expect(allowsBridge(html, html, .{ .scheme = "about", .host = "", .path = "blank" }, true, true));
    try std.testing.expect(!allowsBridge(html, html, .{ .scheme = "http", .host = "localhost", .path = "/evil" }, true, true));
    try std.testing.expect(!allowsBridge(html, html, .{ .scheme = "data", .host = "", .path = "x" }, true, true));
}

test "parseURL extracts scheme, host, port, and path" {
    const url1 = parseURL("https://app.example:8443/dash?x=1#top").?;
    try std.testing.expectEqualStrings("https", url1.scheme);
    try std.testing.expectEqualStrings("app.example", url1.host);
    try std.testing.expectEqual(@as(u64, 8443), url1.port);
    try std.testing.expectEqualStrings("/dash", url1.path);

    const url2 = parseURL("file:///app/index.html").?;
    try std.testing.expectEqualStrings("file", url2.scheme);
    try std.testing.expectEqualStrings("", url2.host);
    try std.testing.expectEqualStrings("/app/index.html", url2.path);

    const url3 = parseURL("about:blank").?;
    try std.testing.expectEqualStrings("about", url3.scheme);
    try std.testing.expectEqualStrings("blank", url3.path);
}

test "parseURL rejects backslash, userinfo, control chars, and empty http hosts" {
    try std.testing.expect(parseURL("https://evil.com\\@app.example/") == null);
    try std.testing.expect(parseURL("https://app.example\\@evil.com/") == null);
    try std.testing.expect(parseURL("https://user:pass@app.example/") == null);
    try std.testing.expect(parseURL("https:///path") == null);
    try std.testing.expect(parseURL("https://:443/path") == null);
    try std.testing.expect(parseURL("https://app.example\t/path") == null);
}
