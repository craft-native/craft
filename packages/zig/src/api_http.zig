const std = @import("std");
const io_context = @import("io_context.zig");

/// HTTP Client API
/// Provides HTTP/HTTPS request functionality
pub const HttpClient = struct {
    allocator: std.mem.Allocator,
    timeout_ms: u64 = 30000, // 30 seconds default

    pub fn init(allocator: std.mem.Allocator) HttpClient {
        return .{ .allocator = allocator };
    }

    pub fn fetch(self: *HttpClient, request: Request) !Response {
        var client = std.http.Client{ .allocator = self.allocator };
        defer client.deinit();

        // Parse URI
        const uri = try std.Uri.parse(request.url);

        // Create request
        var headers = std.http.Headers{ .allocator = self.allocator };
        defer headers.deinit();

        // Add custom headers
        if (request.headers) |req_headers| {
            var it = req_headers.iterator();
            while (it.next()) |entry| {
                try headers.append(entry.key_ptr.*, entry.value_ptr.*);
            }
        }

        // Make request
        var req = try client.open(request.method, uri, headers, .{});
        defer req.deinit();

        // Send body if present
        if (request.body) |body| {
            req.transfer_encoding = .{ .content_length = body.len };
            try req.send(.{});
            try req.writeAll(body);
        } else {
            try req.send(.{});
        }

        try req.finish();
        try req.wait();

        // Read response
        const body_reader = req.reader();
        const body = try body_reader.readAllAlloc(self.allocator, 10 * 1024 * 1024); // 10MB max
        errdefer self.allocator.free(body);

        // Extract response headers into a StringHashMap. On any failure
        // below, free every key/value we already duped — previously those
        // allocations would leak if `put` failed mid-loop.
        var response_headers = std.StringHashMap([]const u8).init(self.allocator);
        errdefer {
            var it = response_headers.iterator();
            while (it.next()) |e| {
                self.allocator.free(e.key_ptr.*);
                self.allocator.free(e.value_ptr.*);
            }
            response_headers.deinit();
        }

        var header_it = req.response.headers.iterator();
        var have_headers = false;
        while (header_it.next()) |header| {
            const key = try self.allocator.dupe(u8, header.name);
            errdefer self.allocator.free(key);
            const value = try self.allocator.dupe(u8, header.value);
            errdefer self.allocator.free(value);
            if (try response_headers.fetchPut(key, value)) |old| {
                self.allocator.free(old.key);
                self.allocator.free(old.value);
            }
            have_headers = true;
        }

        return Response{
            .status = @backingInt(req.response.status),
            .headers = if (have_headers) response_headers else blk: {
                response_headers.deinit();
                break :blk null;
            },
            .body = body,
        };
    }

    pub fn download(self: *HttpClient, url: []const u8, dest_path: []const u8, progress_callback: ?*const fn (u64, u64) void) !void {
        var response = try self.fetch(.{
            .url = url,
            .method = .GET,
        });
        defer {
            self.allocator.free(response.body);
            if (response.headers) |*hdrs| {
                var it = hdrs.iterator();
                while (it.next()) |entry| {
                    self.allocator.free(entry.key_ptr.*);
                    self.allocator.free(entry.value_ptr.*);
                }
                hdrs.deinit();
            }
        }

        const io = io_context.get();
        const file = try io_context.cwd().createFile(io, dest_path, .{});
        defer file.close(io);

        try file.writeStreamingAll(io, response.body);

        if (progress_callback) |callback| {
            callback(response.body.len, response.body.len);
        }
    }

    pub fn upload(self: *HttpClient, url: []const u8, file_path: []const u8, progress_callback: ?*const fn (u64, u64) void) !Response {
        // Read file
        const io = io_context.get();
        const file = try io_context.cwd().openFile(io, file_path, .{});
        defer file.close(io);

        const stat = try file.stat(io);
        const max_upload_bytes: u64 = 100 * 1024 * 1024;
        if (stat.size > max_upload_bytes) return error.FileTooBig;
        const file_contents = try self.allocator.alloc(u8, @intCast(stat.size));
        defer self.allocator.free(file_contents);
        var total_read: usize = 0;
        while (total_read < file_contents.len) {
            const n = try file.readPositional(io, &.{file_contents[total_read..]}, total_read);
            if (n == 0) break;
            total_read += n;
        }
        const payload = file_contents[0..total_read];

        if (progress_callback) |callback| {
            callback(payload.len, payload.len);
        }

        // Upload as POST body
        return try self.fetch(.{
            .url = url,
            .method = .POST,
            .body = payload,
        });
    }
};

pub const Request = struct {
    url: []const u8,
    method: std.http.Method = .GET,
    headers: ?std.StringHashMap([]const u8) = null,
    body: ?[]const u8 = null,
    timeout_ms: ?u64 = null,
};

pub const Response = struct {
    status: u32,
    headers: ?std.StringHashMap([]const u8),
    body: []const u8,
};

// Tests
test "HttpClient init" {
    const allocator = std.testing.allocator;
    const client = HttpClient.init(allocator);
    _ = client;
}
