const std = @import("std");
const builtin = @import("builtin");
const bridge_error = @import("bridge_error.zig");
const capabilities = @import("capabilities.zig");

const BridgeError = bridge_error.BridgeError;

/// Every action `LocalServerBridge.handleMessage` dispatches on.
pub const A = struct {
    pub const start = "start";
    pub const stop = "stop";
    pub const respond = "respond";
};

/// Capability table for `localServer` on macOS (`LocalServerBridge`).
pub const capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.start, .reply = .result },
    .{ .name = A.stop, .reply = .result },
    .{ .name = A.respond, .reply = .result },
};

/// Local HTTP server bridge — designed for OAuth callback flows.
///
/// **Why this exists**: every app that signs in to Google/GitHub/Slack
/// needs to bind a local socket to receive the redirect. Browser apps
/// can't do this. Node ships an http server, but in a Craft window the
/// renderer is a webview without socket privileges. So we run a tiny
/// listener on the native side that emits incoming requests as
/// `craft:localServer:request` events.
///
/// **Scope**: this is intentionally not a general-purpose HTTP server.
/// We accept ONE connection at a time, read until end-of-headers,
/// emit the parsed request line + URL to JS, and respond with a small
/// HTML page (configurable). That's enough for OAuth and "click to
/// authorize" redirect flows; apps building real web servers should
/// use Bun's HTTP from the renderer or a separate process.
pub const LocalServerBridge = struct {
    allocator: std.mem.Allocator,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Self) void {
        self.stopServer() catch {};
    }

    pub fn handleMessage(self: *Self, action: []const u8, data: []const u8) !void {
        if (std.mem.eql(u8, action, A.start)) try self.startServer(data) else if (std.mem.eql(u8, action, A.stop)) try self.stopFromMessage() else if (std.mem.eql(u8, action, A.respond)) try self.respondToRequest(data) else return BridgeError.UnknownAction;
    }

    fn startServer(self: *Self, data: []const u8) !void {
        const ParseShape = struct { port: u16 = 0, host: []const u8 = "127.0.0.1" };
        const parsed = std.json.parseFromSlice(ParseShape, self.allocator, data, .{
            .ignore_unknown_fields = true,
            .allocate = .alloc_always,
        }) catch return BridgeError.InvalidJSON;
        defer parsed.deinit();

        if (server_socket.load(.acquire) != -1) {
            // Already running. Be idempotent — return the bound port.
            var buf: [128]u8 = undefined;
            const json = try std.fmt.bufPrint(&buf, "{{\"port\":{d},\"started\":true,\"alreadyRunning\":true}}", .{bound_port.load(.acquire)});
            bridge_error.sendResultToJS(self.allocator, "start", json);
            return;
        }

        // Bind + listen via libc sockets. AF_INET, SOCK_STREAM, IPPROTO_TCP.
        const fd = socket(2, 1, 0); // AF_INET=2, SOCK_STREAM=1
        if (fd < 0) {
            bridge_error.sendResultToJS(self.allocator, "start", "{\"started\":false,\"reason\":\"socket() failed\"}");
            return;
        }

        // SO_REUSEADDR so a hot-reload doesn't get "address in use."
        var one: c_int = 1;
        const sol_socket: c_int = if (builtin.os.tag == .macos) 0xffff else 1;
        const so_reuseaddr: c_int = if (builtin.os.tag == .macos) 0x0004 else 2;
        _ = setsockopt(fd, sol_socket, so_reuseaddr, &one, @sizeOf(c_int));

        var addr = makeLoopbackAddr(parsed.value.port);
        if (bind(fd, @ptrCast(&addr), @sizeOf(sockaddr_in)) < 0) {
            _ = close(fd);
            bridge_error.sendResultToJS(self.allocator, "start", "{\"started\":false,\"reason\":\"bind() failed — port in use?\"}");
            return;
        }
        if (listen(fd, 1) < 0) {
            _ = close(fd);
            bridge_error.sendResultToJS(self.allocator, "start", "{\"started\":false,\"reason\":\"listen() failed\"}");
            return;
        }

        // Read back the actual bound port (when caller passed 0).
        var actual_addr: sockaddr_in = undefined;
        var len: c_uint = @sizeOf(sockaddr_in);
        _ = getsockname(fd, @ptrCast(&actual_addr), &len);
        const port = ntohs(actual_addr.sin_port);
        bound_port.store(port, .release);
        server_socket.store(fd, .release);

        // Spawn an accept-loop on a detached pthread.
        spawnAcceptThread();

        var buf: [128]u8 = undefined;
        const json = try std.fmt.bufPrint(&buf, "{{\"port\":{d},\"started\":true}}", .{port});
        bridge_error.sendResultToJS(self.allocator, "start", json);
    }

    fn stopFromMessage(self: *Self) !void {
        try self.stopServer();
        bridge_error.sendResultToJS(self.allocator, "stop", "{\"ok\":true}");
    }

    fn stopServer(_: *Self) !void {
        _ = server_generation.fetchAdd(1, .acq_rel);
        const fd = server_socket.swap(-1, .acq_rel);
        if (fd != -1) {
            _ = shutdown(fd, 2); // SHUT_RDWR wakes threads blocked in accept() on macOS/BSD
            _ = close(fd);
        }
        const client_fd = active_client_socket.swap(-1, .acq_rel);
        if (client_fd != -1) {
            _ = shutdown(client_fd, 2);
            _ = close(client_fd);
        }
    }

    fn respondToRequest(self: *Self, data: []const u8) !void {
        const ParseShape = struct {
            status: u16 = 200,
            body: []const u8 = "OK",
            contentType: []const u8 = "text/html; charset=utf-8",
        };
        const parsed = std.json.parseFromSlice(ParseShape, self.allocator, data, .{
            .ignore_unknown_fields = true,
            .allocate = .alloc_always,
        }) catch return BridgeError.InvalidJSON;
        defer parsed.deinit();

        // Prevent HTTP Response Splitting (CRLF / control-char injection in Content-Type).
        if (parsed.value.contentType.len > 200) return BridgeError.InvalidParameter;
        for (parsed.value.contentType) |c| {
            if (c < 0x20 or c == 0x7f) return BridgeError.InvalidParameter;
        }

        // Atomically claim the in-flight socket so the timeout thread cannot double-close it.
        const client_fd = active_client_socket.swap(-1, .acq_rel);
        if (client_fd == -1) {
            bridge_error.sendResultToJS(self.allocator, "respond", "{\"ok\":false,\"reason\":\"no in-flight request\"}");
            return;
        }
        defer _ = close(client_fd);

        var header_buf: [512]u8 = undefined;
        const header = try std.fmt.bufPrint(&header_buf, "HTTP/1.1 {d} OK\r\nContent-Type: {s}\r\nContent-Length: {d}\r\nConnection: close\r\n\r\n", .{ parsed.value.status, parsed.value.contentType, parsed.value.body.len });
        const send_flags: c_int = if (builtin.os.tag == .linux) 0x4000 else 0; // MSG_NOSIGNAL on Linux
        sendAll(client_fd, header, send_flags);
        sendAll(client_fd, parsed.value.body, send_flags);

        bridge_error.sendResultToJS(self.allocator, "respond", "{\"ok\":true}");
    }
};

// =============================================================================
// libc socket bindings + accept loop
// =============================================================================

const sockaddr_in = if (builtin.os.tag == .macos) extern struct {
    sin_len: u8,
    sin_family: u8,
    sin_port: u16,
    sin_addr: u32,
    sin_zero: [8]u8,
} else extern struct {
    sin_family: u16,
    sin_port: u16,
    sin_addr: u32,
    sin_zero: [8]u8,
};

fn makeLoopbackAddr(port: u16) sockaddr_in {
    if (comptime builtin.os.tag == .macos) {
        return .{
            .sin_len = @sizeOf(sockaddr_in),
            .sin_family = 2,
            .sin_port = htons(port),
            .sin_addr = inAddrLoopback(),
            .sin_zero = @splat(0),
        };
    } else {
        return .{
            .sin_family = 2,
            .sin_port = htons(port),
            .sin_addr = inAddrLoopback(),
            .sin_zero = @splat(0),
        };
    }
}

extern "c" fn socket(domain: c_int, type_: c_int, protocol: c_int) c_int;
extern "c" fn bind(fd: c_int, addr: *const anyopaque, addrlen: c_uint) c_int;
extern "c" fn listen(fd: c_int, backlog: c_int) c_int;
extern "c" fn accept(fd: c_int, addr: ?*anyopaque, addrlen: ?*c_uint) c_int;
extern "c" fn setsockopt(fd: c_int, level: c_int, name: c_int, value: *const anyopaque, len: c_uint) c_int;
extern "c" fn getsockname(fd: c_int, addr: *anyopaque, addrlen: *c_uint) c_int;
extern "c" fn close(fd: c_int) c_int;
extern "c" fn shutdown(fd: c_int, how: c_int) c_int;
extern "c" fn read(fd: c_int, buf: [*]u8, len: usize) isize;
extern "c" fn send(fd: c_int, buf: [*]const u8, len: usize, flags: c_int) isize;
extern "c" fn pthread_create(thread: *?*anyopaque, attr: ?*anyopaque, start: *const fn (?*anyopaque) callconv(.c) ?*anyopaque, arg: ?*anyopaque) c_int;
extern "c" fn pthread_detach(thread: ?*anyopaque) c_int;
extern "c" fn usleep(microseconds: c_uint) c_int;
extern "c" var _dispatch_main_q: anyopaque;
extern "c" fn dispatch_async_f(queue: *anyopaque, context: ?*anyopaque, work: *const fn (?*anyopaque) callconv(.c) void) void;

fn htons(p: u16) u16 {
    return std.mem.nativeToBig(u16, p);
}
fn ntohs(p: u16) u16 {
    return std.mem.bigToNative(u16, p);
}
fn inAddrLoopback() u32 {
    return std.mem.nativeToBig(u32, 0x7F000001);
}

var server_socket = std.atomic.Value(c_int).init(-1);
var server_generation = std.atomic.Value(u64).init(0);
var bound_port = std.atomic.Value(u16).init(0);
var active_client_socket = std.atomic.Value(c_int).init(-1);

fn sendAll(fd: c_int, data: []const u8, flags: c_int) void {
    var sent: usize = 0;
    while (sent < data.len) {
        const n = send(fd, data.ptr + sent, data.len - sent, flags);
        if (n <= 0) break;
        sent += @intCast(n);
    }
}

fn spawnAcceptThread() void {
    const gen = server_generation.fetchAdd(1, .acq_rel) + 1;
    var thread: ?*anyopaque = null;
    if (pthread_create(&thread, null, acceptLoop, @ptrFromInt(gen)) == 0) {
        _ = pthread_detach(thread);
    }
}

fn acceptLoop(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    const my_gen: u64 = @intFromPtr(arg);
    while (server_generation.load(.acquire) == my_gen) {
        const srv = server_socket.load(.acquire);
        if (srv == -1) break;
        const client = accept(srv, null, null);
        if (client < 0) {
            if (server_socket.load(.acquire) == -1 or server_generation.load(.acquire) != my_gen) break;
            continue;
        }
        if (server_generation.load(.acquire) != my_gen) {
            _ = close(client);
            break;
        }

        // Guard against slowloris / stalled TCP connections hanging the accept loop,
        // and suppress SIGPIPE when a peer disconnects before the response is written.
        if (comptime builtin.os.tag != .windows) {
            const TimeVal = extern struct {
                tv_sec: isize,
                tv_usec: if (builtin.os.tag == .macos) i32 else isize,
            };
            const tv = TimeVal{ .tv_sec = 10, .tv_usec = 0 };
            const sol_socket: c_int = if (builtin.os.tag == .macos) 0xffff else 1;
            const so_rcvtimeo: c_int = if (builtin.os.tag == .macos) 0x1006 else 20;
            _ = setsockopt(client, sol_socket, so_rcvtimeo, &tv, @sizeOf(TimeVal));
            if (comptime builtin.os.tag == .macos) {
                var one: c_int = 1;
                const so_nosigpipe: c_int = 0x1022;
                _ = setsockopt(client, sol_socket, so_nosigpipe, &one, @sizeOf(c_int));
            }
        }

        // Loop read() up to 32 KiB until end of HTTP headers so long OAuth/OIDC
        // callbacks or segmented TCP packets are never truncated at 4 KiB.
        var buf: [32768]u8 = undefined;
        var total_read: usize = 0;
        while (total_read < buf.len) {
            const n = read(client, buf[total_read..].ptr, buf.len - total_read);
            if (n <= 0) break;
            total_read += @intCast(n);
            if (std.mem.indexOf(u8, buf[0..total_read], "\r\n\r\n") != null) break;
        }
        if (total_read == 0) {
            _ = close(client);
            continue;
        }

        const text = buf[0..total_read];
        const eol = std.mem.indexOf(u8, text, "\r\n") orelse {
            _ = close(client);
            continue;
        };
        const line = text[0..eol];
        const method_end = std.mem.indexOf(u8, line, " ") orelse {
            _ = close(client);
            continue;
        };
        const path_start = method_end + 1;
        const path_end = std.mem.indexOfPos(u8, line, path_start, " ") orelse {
            _ = close(client);
            continue;
        };
        const method = line[0..method_end];
        const path = line[path_start..path_end];

        const prev = active_client_socket.swap(client, .acq_rel);
        if (prev != -1) _ = close(prev);
        emitRequestEvent(method, path);

        var waited: u32 = 0;
        const tick_ms: u32 = 50;
        const max_ms: u32 = 5000;
        while (active_client_socket.load(.acquire) != -1 and waited < max_ms) : (waited += tick_ms) {
            _ = usleep(tick_ms * 1000);
        }
        const stale = active_client_socket.swap(-1, .acq_rel);
        if (stale != -1) {
            const default_body = "OK";
            var hdr: [128]u8 = undefined;
            const hdr_text = std.fmt.bufPrint(&hdr, "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: {d}\r\nConnection: close\r\n\r\n", .{default_body.len}) catch "HTTP/1.1 200 OK\r\n\r\n";
            const send_flags: c_int = if (builtin.os.tag == .linux) 0x4000 else 0; // MSG_NOSIGNAL on Linux
            sendAll(stale, hdr_text, send_flags);
            sendAll(stale, default_body, send_flags);
            _ = close(stale);
        }
    }
    return null;
}

const MainThreadScriptCtx = struct {
    script: []u8,
};

fn runEvalOnMainThread(raw: ?*anyopaque) callconv(.c) void {
    const ctx: *MainThreadScriptCtx = @ptrCast(@alignCast(raw orelse return));
    defer {
        std.heap.c_allocator.free(ctx.script);
        std.heap.c_allocator.destroy(ctx);
    }
    if (comptime builtin.os.tag != .macos) return;
    const macos = @import("macos.zig");
    const webview = macos.getGlobalWebView() orelse return;
    const js = macos.createNSString(ctx.script);
    _ = macos.msgSend2(webview, "evaluateJavaScript:completionHandler:", js, @as(?*anyopaque, null));
}

fn emitRequestEvent(method: []const u8, path: []const u8) void {
    if (comptime builtin.os.tag != .macos) return;
    const allocator = std.heap.c_allocator;

    var script: std.ArrayListUnmanaged(u8) = .empty;
    errdefer script.deinit(allocator);
    script.appendSlice(allocator, "if (window.dispatchEvent) window.dispatchEvent(new CustomEvent('craft:localServer:request', { detail: { method: '") catch return;
    bridge_error.appendJsSingleQuoted(allocator, &script, method) catch return;
    script.appendSlice(allocator, "', url: '") catch return;
    bridge_error.appendJsSingleQuoted(allocator, &script, path) catch return;
    script.appendSlice(allocator, "' } }));") catch return;

    const ctx = allocator.create(MainThreadScriptCtx) catch {
        script.deinit(allocator);
        return;
    };
    ctx.* = .{ .script = script.toOwnedSlice(allocator) catch {
        allocator.destroy(ctx);
        script.deinit(allocator);
        return;
    } };
    dispatch_async_f(&_dispatch_main_q, ctx, &runEvalOnMainThread);
}
