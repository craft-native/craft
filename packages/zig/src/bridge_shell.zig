const std = @import("std");
const builtin = @import("builtin");
const bridge_error = @import("bridge_error.zig");
const capabilities = @import("capabilities.zig");
const io_context = @import("io_context.zig");
const shell_url = @import("shell_url.zig");

const BridgeError = bridge_error.BridgeError;

pub const A = struct {
    pub const exec = "exec";
    pub const spawn = "spawn";
    pub const kill = "kill";
    pub const open_url = "openUrl";
    pub const open_path = "openPath";
    pub const show_in_finder = "showInFinder";
    pub const get_env = "getEnv";
    pub const set_env = "setEnv";
};

pub const capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.exec, .reply = .result },
    .{ .name = A.spawn, .reply = .none },
    .{ .name = A.kill, .reply = .none },
    .{ .name = A.open_url, .reply = .result },
    .{ .name = A.open_path, .reply = .none },
    .{ .name = A.show_in_finder, .reply = .none },
    .{ .name = A.get_env, .reply = .result },
    .{ .name = A.set_env, .reply = .none },
};

// libc env mutators. `std.c.setenv` was removed in zig 0.17, so we
// declare the externs ourselves; on Windows the runtime exports
// `_putenv_s` from msvcrt instead.
extern "c" fn setenv(name: [*:0]const u8, value: [*:0]const u8, overwrite: c_int) c_int;
const c_setenv = setenv;
extern "c" fn _putenv_s(name: [*:0]const u8, value: [*:0]const u8) c_int;
const c_putenv_s = _putenv_s;

/// Running process entry
const ProcessEntry = struct {
    id: []const u8,
    child: ?std.process.Child,
};

/// Shell commands bridge for executing system commands
pub const ShellBridge = struct {
    allocator: std.mem.Allocator,
    processes: std.StringHashMap(ProcessEntry),

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .allocator = allocator,
            .processes = std.StringHashMap(ProcessEntry).init(allocator),
        };
    }

    /// Handle shell-related messages from JavaScript
    pub fn handleMessage(self: *Self, action: []const u8, data: []const u8) !void {
        self.handleMessageInternal(action, data) catch |err| {
            self.reportError(action, err);
        };
    }

    pub fn handleMessageInternal(self: *Self, action: []const u8, data: []const u8) !void {
        if (std.mem.eql(u8, action, A.exec)) {
            try self.exec(data);
        } else if (std.mem.eql(u8, action, A.spawn)) {
            try self.spawn(data);
        } else if (std.mem.eql(u8, action, A.kill)) {
            try self.kill(data);
        } else if (std.mem.eql(u8, action, A.open_url)) {
            try self.openUrl(data);
        } else if (std.mem.eql(u8, action, A.open_path)) {
            try self.openPath(data);
        } else if (std.mem.eql(u8, action, A.show_in_finder)) {
            try self.showInFinder(data);
        } else if (std.mem.eql(u8, action, A.get_env)) {
            try self.getEnv(data);
        } else if (std.mem.eql(u8, action, A.set_env)) {
            try self.setEnv(data);
        } else {
            return BridgeError.UnknownAction;
        }
    }

    fn reportError(self: *Self, action: []const u8, err: anyerror) void {
        bridge_error.sendErrorToJS(self.allocator, action, bridge_error.fromHandlerError(err));
    }

    /// Fire-and-forget spawn used by `openUrl` / `openPath` / `showInFinder`
    /// on Linux and Windows. Ignores all stdio so we don't need to drain
    /// anything. Consolidates the legacy `Child.init + spawn()` call sites
    /// onto the same Zig-0.16 API that `exec`/`spawn` already use.
    fn fireAndForget(self: *Self, argv: []const []const u8) void {
        _ = self;
        const io = io_context.get();
        var child = std.process.spawn(io, .{
            .argv = argv,
            .stdout = .ignore,
            .stderr = .ignore,
            .stdin = .ignore,
        }) catch return;
        _ = child.wait(io) catch |err| {
            std.log.debug("child process wait failed: {}", .{err});
        };
    }

    const max_command_output_bytes: usize = 16 * 1024 * 1024;

    /// Drain bytes from `file` into `out` up to `max_command_output_bytes` so a
    /// runaway child process cannot OOM the host.
    fn drainInto(
        io: anytype,
        file: anytype,
        out: *std.ArrayListUnmanaged(u8),
        allocator: std.mem.Allocator,
    ) !void {
        var chunk: [8192]u8 = undefined;
        while (true) {
            const n = file.readStreaming(io, &.{&chunk}) catch |err| switch (err) {
                error.EndOfStream => break,
                else => return err,
            };
            if (n == 0) break;
            if (out.items.len < max_command_output_bytes) {
                const remaining = max_command_output_bytes - out.items.len;
                try out.appendSlice(allocator, chunk[0..@min(n, remaining)]);
            }
        }
    }

    /// Shell argument tuple for cross-platform support.
    /// Most arguments a page may hand to one `spawn`.
    ///
    /// Generous for any real command and bounded because the array comes from
    /// the page: without a limit a single message can ask craft to build an
    /// argv as large as the JSON it is willing to parse.
    const max_spawn_args = 256;

    const ShellArgs = struct { argv: [3][]const u8 };

    /// Return the platform-appropriate shell invocation for a command string.
    fn getShellArgs(command: []const u8) ShellArgs {
        return switch (builtin.os.tag) {
            .windows => .{ .argv = .{ "cmd.exe", "/c", command } },
            else => .{ .argv = .{ "/bin/sh", "-c", command } },
        };
    }

    /// The argv a spawn should run, and the only place that decision is made.
    ///
    /// Pure and separated from `spawn` so it can be tested without starting a
    /// process: the interesting behaviour is entirely in what ends up in the
    /// array, and nothing about that needs a running child to check.
    fn buildSpawnArgv(
        allocator: std.mem.Allocator,
        command: []const u8,
        args: []const []const u8,
        use_shell: bool,
    ) BridgeError!std.ArrayListUnmanaged([]const u8) {
        var argv: std.ArrayListUnmanaged([]const u8) = .empty;
        errdefer argv.deinit(allocator);

        if (use_shell) {
            // A command line run by the platform shell. Arguments have no
            // meaning here — `sh -c` takes one string — and silently ignoring
            // them is the exact bug this change exists to fix, so refuse
            // rather than half-honour them.
            if (args.len > 0) {
                std.log.warn("bridge_shell: spawn with shell:true cannot take args; pass one command string", .{});
                return BridgeError.InvalidParameter;
            }
            try validateCommand(command);
            const shell = getShellArgs(command);
            argv.appendSlice(allocator, &shell.argv) catch return BridgeError.AllocationFailed;
            return argv;
        }

        // Executed directly: argv[0] is the program, the rest are its
        // arguments, and no shell ever sees them.
        //
        // Deliberately not `validateCommand`. That blocklist exists to stop
        // `sh -c` interpreting metacharacters; with no shell in the picture a
        // `;` in an argument is a semicolon the program receives, and
        // rejecting it would refuse ordinary commands to defend against
        // nothing.
        argv.append(allocator, command) catch return BridgeError.AllocationFailed;
        argv.appendSlice(allocator, args) catch return BridgeError.AllocationFailed;
        return argv;
    }

    /// Validate a command string for dangerous shell metacharacters.
    /// Returns error.UnsafeCommand if the command contains injection patterns.
    ///
    /// Previously used `"; "` (with a trailing space) as the command-separator
    /// check, which let attackers bypass the filter with a simple `;attack`.
    /// Now all of `;`, `|`, `&`, `>`, `<`, and `\n` are blocked — any of them
    /// is sufficient for command chaining or redirection via `sh -c`.
    fn validateCommand(command: []const u8) BridgeError!void {
        // Multi-byte dangerous patterns (command substitution only).
        const multi_patterns = [_][]const u8{ "$(", "`" };
        for (multi_patterns) |pattern| {
            if (std.mem.indexOf(u8, command, pattern) != null) {
                std.log.warn("bridge_shell: blocked unsafe command containing '{s}': {s}", .{ pattern, command });
                return BridgeError.UnsafeCommand;
            }
        }
        // Single-byte metacharacters that can chain commands, expand env vars
        // on cmd.exe, or redirect IO. Reject if any appear unescaped.
        for (command) |c| {
            switch (c) {
                ';', '|', '&', '>', '<', '\n', '\r', 0 => {
                    std.log.warn("bridge_shell: blocked unsafe command metacharacter '{c}': {s}", .{ c, command });
                    return BridgeError.UnsafeCommand;
                },
                '%', '^', '!' => if (builtin.os.tag == .windows) {
                    std.log.warn("bridge_shell: blocked unsafe Windows command metacharacter '{c}': {s}", .{ c, command });
                    return BridgeError.UnsafeCommand;
                },
                else => {},
            }
        }
    }

    /// Refuse a URL whose scheme `shell.openExternal` does not open.
    ///
    /// The list and the reasons for it live in `shell_url.zig`, where the
    /// decision is a pure function and is tested as one.
    fn validateUrl(url: []const u8) BridgeError!void {
        if (shell_url.decide(url, builtin.os.tag) == .open) return;
        std.log.warn("bridge_shell: refused to open URL with a scheme that is not allowed: {s}", .{url});
        return BridgeError.UrlSchemeNotAllowed;
    }

    /// Validate that a path does not contain shell metacharacters. Same
    /// hardening as `validateCommand`: the previous `"; "` check let `;attack`
    /// slip through because it required a trailing space.
    fn validatePath(path: []const u8) BridgeError!void {
        const multi_patterns = [_][]const u8{ "$(", "`" };
        for (multi_patterns) |pattern| {
            if (std.mem.indexOf(u8, path, pattern) != null) {
                std.log.warn("bridge_shell: blocked unsafe path containing '{s}': {s}", .{ pattern, path });
                return BridgeError.UnsafeCommand;
            }
        }
        for (path) |c| {
            switch (c) {
                ';', '|', '&', '>', '<', '\n', '\r', '%', '^', '"', '!', 0 => {
                    std.log.warn("bridge_shell: blocked unsafe path metacharacter: {s}", .{path});
                    return BridgeError.UnsafeCommand;
                },
                else => {},
            }
        }
    }

    /// Execute command and wait for result
    /// JSON: {"command": "ls -la", "cwd": "/path", "callbackId": "cb1"}
    fn exec(self: *Self, data: []const u8) !void {
        const ExecParams = struct {
            command: []const u8 = "",
            cwd: []const u8 = "",
            callbackId: []const u8 = "",
        };

        const parsed = std.json.parseFromSlice(ExecParams, self.allocator, data, .{
            .ignore_unknown_fields = true,
            .allocate = .alloc_always,
        }) catch return BridgeError.InvalidJSON;
        defer parsed.deinit();
        const params = parsed.value;

        const command = params.command;
        const cwd = params.cwd;
        const callback_id = params.callbackId;

        if (command.len == 0) return BridgeError.MissingData;

        try validateCommand(command);
        if (cwd.len > 0) {
            @import("desktop_capabilities.zig").checkFsPathAllowed(self.allocator, cwd) catch return BridgeError.PermissionDenied;
        }

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[ShellBridge] exec: {s}\n", .{command});

        // Build argv array using cross-platform shell args
        const shell = getShellArgs(command);
        const io = io_context.get();

        // Create child process using Zig 0.16 API
        var child = std.process.spawn(io, .{
            .argv = &shell.argv,
            .cwd = if (cwd.len > 0) .{ .path = cwd } else .inherit,
            .stdout = .pipe,
            .stderr = .pipe,
            .stdin = .ignore,
        }) catch |err| {
            self.sendShellError(callback_id, "exec", command, err);
            return;
        };

        // Drain stdout and stderr concurrently BEFORE waiting. Draining
        // stdout sequentially before stderr deadlocks whenever a child fills
        // the ~64 KiB stderr pipe buffer before closing stdout.
        var stdout_list = std.ArrayListUnmanaged(u8).empty;
        defer stdout_list.deinit(self.allocator);
        var stderr_list = std.ArrayListUnmanaged(u8).empty;
        defer stderr_list.deinit(self.allocator);

        const DrainCtx = struct {
            io: std.Io,
            file: std.Io.File,
            list: *std.ArrayListUnmanaged(u8),
            allocator: std.mem.Allocator,
            fn run(ctx: *@This()) void {
                drainInto(ctx.io, ctx.file, ctx.list, ctx.allocator) catch {};
            }
        };

        var stderr_ctx: DrainCtx = undefined;
        var stderr_thread: ?std.Thread = null;
        if (child.stderr) |stderr_file| {
            stderr_ctx = .{ .io = io, .file = stderr_file, .list = &stderr_list, .allocator = self.allocator };
            stderr_thread = std.Thread.spawn(.{}, DrainCtx.run, .{&stderr_ctx}) catch null;
        }
        if (child.stdout) |stdout_file| {
            drainInto(io, stdout_file, &stdout_list, self.allocator) catch {};
        }
        if (stderr_thread) |t| {
            t.join();
        } else if (child.stderr) |stderr_file| {
            drainInto(io, stderr_file, &stderr_list, self.allocator) catch {};
        }

        const term = child.wait(io) catch |err| {
            self.sendShellError(callback_id, "exec", command, err);
            return;
        };

        const stdout = stdout_list.items;
        const stderr = stderr_list.items;

        const exit_code: i32 = switch (term) {
            .exited => |code| @intCast(code),
            .signal => |sig| -@as(i32, @intCast(@backingInt(sig))),
            else => -1,
        };

        self.sendShellResult(callback_id, "exec", exit_code, stdout, stderr);
    }

    /// Spawn a process without waiting.
    ///
    /// JSON: {"id", "command", "args": [..], "cwd", "shell": false}
    ///
    /// `command` is an executable and `args` are its arguments — the shape both
    /// `craft.shell.spawn(id, cmd, args)` and the SDK's
    /// `spawn(command, args?, options?)` have always advertised. The arguments
    /// were parsed and thrown away: `SpawnParams` did not declare `args`, and
    /// `ignore_unknown_fields` dropped it without a word, so
    /// `craft.shell.spawn('p', 'git', ['status'])` ran `git` bare and reported
    /// success.
    ///
    /// ## Why this no longer goes through a shell
    ///
    /// It used to run `/bin/sh -c <command>`, which is why the arguments had
    /// nowhere to go — a shell takes one string, not an argv. Appending them to
    /// that string would have meant quoting every argument correctly forever,
    /// on two platforms, against page-supplied input, to avoid handing a web
    /// page a shell. Executing the program directly removes the shell, and with
    /// it the entire class: `;`, `|` and `$(...)` inside an argument are now
    /// just bytes the program receives.
    ///
    /// `shell: true` asks for the old behaviour explicitly, for a caller who
    /// genuinely wants a command line. That path keeps the metacharacter
    /// blocklist, because that is the path that needs it.
    ///
    /// This changes what `spawn('p', 'git status')` does: it used to work,
    /// because `sh` split the string, and now looks for a program named
    /// "git status". That is the same break Node made deliberate — the fix is
    /// `spawn('p', 'git', ['status'])`, which is what the signature asked for
    /// all along.
    fn spawn(self: *Self, data: []const u8) !void {
        const SpawnParams = struct {
            id: []const u8 = "",
            command: []const u8 = "",
            cwd: []const u8 = "",
            args: []const []const u8 = &.{},
            shell: bool = false,
        };

        const parsed = std.json.parseFromSlice(SpawnParams, self.allocator, data, .{
            .ignore_unknown_fields = true,
            .allocate = .alloc_always,
        }) catch return BridgeError.InvalidJSON;
        defer parsed.deinit();
        const params = parsed.value;

        const id = params.id;
        const command = params.command;
        const cwd = params.cwd;

        if (id.len == 0 or command.len == 0) return BridgeError.MissingData;

        // Bounded so a page cannot ask craft to build an unbounded argv.
        if (params.args.len > max_spawn_args) {
            std.log.warn("bridge_shell: spawn refused, {d} arguments exceeds {d}", .{ params.args.len, max_spawn_args });
            return BridgeError.InvalidParameter;
        }

        var argv = try buildSpawnArgv(self.allocator, command, params.args, params.shell);
        defer argv.deinit(self.allocator);

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[ShellBridge] spawn: {s} -> {s} ({d} args, shell={})\n", .{ id, command, params.args.len, params.shell });

        if (cwd.len > 0) {
            @import("desktop_capabilities.zig").checkFsPathAllowed(self.allocator, cwd) catch return BridgeError.PermissionDenied;
        }

        const io = io_context.get();

        // Create child process using Zig 0.16 API
        const child = std.process.spawn(io, .{
            .argv = argv.items,
            .cwd = if (cwd.len > 0) .{ .path = cwd } else .inherit,
            .stdout = .inherit,
            .stderr = .inherit,
            .stdin = .ignore,
        }) catch |err| {
            self.sendShellError("", "spawn", command, err);
            return;
        };

        // Reap any prior child using the same id so we never leak zombies or keys.
        if (self.processes.fetchRemove(id)) |old_kv| {
            if (old_kv.value.child) |old_child| {
                var child_to_kill = old_child;
                child_to_kill.kill(io);
                _ = child_to_kill.wait(io) catch {};
            }
            self.allocator.free(old_kv.key);
        }

        // Store process reference
        const id_owned = try self.allocator.dupe(u8, id);
        errdefer self.allocator.free(id_owned);
        try self.processes.put(id_owned, ProcessEntry{
            .id = id_owned,
            .child = child,
        });

        self.sendSpawnSuccess(id);
    }

    /// Kill a spawned process
    /// JSON: {"id": "proc1"}
    fn kill(self: *Self, data: []const u8) !void {
        const KillParams = struct {
            id: []const u8 = "",
        };

        const parsed = std.json.parseFromSlice(KillParams, self.allocator, data, .{
            .ignore_unknown_fields = true,
            .allocate = .alloc_always,
        }) catch return BridgeError.InvalidJSON;
        defer parsed.deinit();
        const id = parsed.value.id;

        if (id.len == 0) return BridgeError.MissingData;

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[ShellBridge] kill: {s}\n", .{id});

        // Mirror the cleanup order from `deinit`: close any open pipes
        // (prevents fd leaks), signal the process, then reap it with `wait`
        // so we don't leave zombies behind.
        if (self.processes.getPtr(id)) |entry| {
            if (entry.child) |*child| {
                if (child.stdout) |*stdout| {
                    stdout.close(io_context.get());
                    child.stdout = null;
                }
                if (child.stderr) |*stderr| {
                    stderr.close(io_context.get());
                    child.stderr = null;
                }
                child.kill(io_context.get());
                _ = child.wait(io_context.get()) catch {};
            }
        }

        if (self.processes.fetchRemove(id)) |kv| {
            self.allocator.free(kv.value.id);
        }
    }

    /// Open a URL with whatever the system uses for it.
    /// JSON: {"url": "https://example.com"}
    ///
    /// Always answers the page: a result once the system accepted the URL, an
    /// error otherwise. It used to answer nothing either way, so a refused
    /// scheme and a URL nothing could open both looked like success.
    fn openUrl(self: *Self, data: []const u8) !void {
        const OpenUrlParams = struct {
            url: []const u8 = "",
        };

        const parsed = std.json.parseFromSlice(OpenUrlParams, self.allocator, data, .{
            .ignore_unknown_fields = true,
            .allocate = .alloc_always,
        }) catch return BridgeError.InvalidJSON;
        defer parsed.deinit();
        const url = parsed.value.url;

        if (url.len == 0) return BridgeError.MissingData;

        try validateUrl(url);

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[ShellBridge] openUrl: {s}\n", .{url});

        if (comptime builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            // [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:url]]
            const NSWorkspace = macos.getClass("NSWorkspace");
            const workspace = macos.msgSend0(NSWorkspace, "sharedWorkspace");

            const url_z = @import("memory.zig").dupeZ(self.allocator, u8, url) catch return BridgeError.AllocationFailed;
            defer self.allocator.free(url_z);
            const NSString = macos.getClass("NSString");
            const url_str = macos.msgSend1(
                NSString,
                "stringWithUTF8String:",
                url_z.ptr,
            );
            // Nil for bytes that are not UTF-8.
            if (@intFromPtr(url_str) == 0) return BridgeError.InvalidParameter;

            const NSURL = macos.getClass("NSURL");
            const nsurl = macos.msgSend1(NSURL, "URLWithString:", url_str);
            // Nil for a string NSURL cannot parse, and `openURL:` raises on nil.
            if (@intFromPtr(nsurl) == 0) return BridgeError.InvalidParameter;

            // NO when nothing on this Mac opens the URL.
            if (!macos.msgSendBool1Id(workspace, "openURL:", nsurl)) return BridgeError.NativeCallFailed;
        } else if (comptime builtin.os.tag == .linux) {
            // Linux: use xdg-open
            // Use the same Zig-0.16 `std.process.spawn` API as exec/spawn —
            // previously these branches used the legacy `Child.init + spawn()`
            // shape which doesn't compile alongside the new API.
            const argv = [_][]const u8{ "xdg-open", url };
            const io = io_context.get();
            var child = std.process.spawn(io, .{
                .argv = &argv,
                .stdout = .ignore,
                .stderr = .ignore,
                .stdin = .ignore,
            }) catch return BridgeError.NativeCallFailed;
            _ = child.wait(io) catch |err| {
                std.log.debug("child process wait failed: {}", .{err});
            };
        } else if (comptime builtin.os.tag == .windows) {
            const argv = shell_url.windowsArgv(url);
            const io = io_context.get();
            var child = std.process.spawn(io, .{
                .argv = &argv,
                .stdout = .ignore,
                .stderr = .ignore,
                .stdin = .ignore,
            }) catch return BridgeError.NativeCallFailed;
            _ = child.wait(io) catch |err| {
                std.log.debug("child process wait failed: {}", .{err});
            };
        }

        bridge_error.sendResultToJS(self.allocator, "openUrl", "{\"opened\":true}");
    }

    /// Open file/folder with default app
    /// JSON: {"path": "/path/to/file"}
    fn openPath(self: *Self, data: []const u8) !void {
        const PathParams = struct {
            path: []const u8 = "",
        };

        const parsed = std.json.parseFromSlice(PathParams, self.allocator, data, .{
            .ignore_unknown_fields = true,
            .allocate = .alloc_always,
        }) catch return BridgeError.InvalidJSON;
        defer parsed.deinit();
        const path = parsed.value.path;

        if (path.len == 0) return BridgeError.MissingData;

        try validatePath(path);
        @import("desktop_capabilities.zig").checkFsPathAllowed(self.allocator, path) catch return BridgeError.PermissionDenied;

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[ShellBridge] openPath: {s}\n", .{path});

        if (comptime builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            const NSWorkspace = macos.getClass("NSWorkspace");
            const workspace = macos.msgSend0(NSWorkspace, "sharedWorkspace");

            const path_z = @import("memory.zig").dupeZ(self.allocator, u8, path) catch return;
            defer self.allocator.free(path_z);
            const NSString = macos.getClass("NSString");
            const path_str = macos.msgSend1(
                NSString,
                "stringWithUTF8String:",
                path_z.ptr,
            );

            const NSURL = macos.getClass("NSURL");
            const file_url = macos.msgSend1(NSURL, "fileURLWithPath:", path_str);

            _ = macos.msgSend1(workspace, "openURL:", file_url);
        } else if (comptime builtin.os.tag == .linux) {
            const argv = [_][]const u8{ "xdg-open", path };
            self.fireAndForget(&argv);
        } else if (comptime builtin.os.tag == .windows) {
            // Never invoke `cmd /c start`: cmd re-parses metacharacters.
            const argv = shell_url.windowsArgv(path);
            self.fireAndForget(&argv);
        }
    }

    /// Show file in file manager
    /// JSON: {"path": "/path/to/file"}
    fn showInFinder(self: *Self, data: []const u8) !void {
        const PathParams = struct {
            path: []const u8 = "",
        };

        const parsed = std.json.parseFromSlice(PathParams, self.allocator, data, .{
            .ignore_unknown_fields = true,
            .allocate = .alloc_always,
        }) catch return BridgeError.InvalidJSON;
        defer parsed.deinit();
        const path = parsed.value.path;

        if (path.len == 0) return BridgeError.MissingData;

        try validatePath(path);
        @import("desktop_capabilities.zig").checkFsPathAllowed(self.allocator, path) catch return BridgeError.PermissionDenied;

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[ShellBridge] showInFinder: {s}\n", .{path});

        if (comptime builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            const NSWorkspace = macos.getClass("NSWorkspace");
            const workspace = macos.msgSend0(NSWorkspace, "sharedWorkspace");

            const path_z = @import("memory.zig").dupeZ(self.allocator, u8, path) catch return;
            defer self.allocator.free(path_z);
            const NSString = macos.getClass("NSString");
            const path_str = macos.msgSend1(
                NSString,
                "stringWithUTF8String:",
                path_z.ptr,
            );

            const NSURL = macos.getClass("NSURL");
            const file_url = macos.msgSend1(NSURL, "fileURLWithPath:", path_str);

            const NSArray = macos.getClass("NSArray");
            const urls = macos.msgSend1(NSArray, "arrayWithObject:", file_url);
            _ = macos.msgSend1(workspace, "activateFileViewerSelectingURLs:", urls);
        } else if (comptime builtin.os.tag == .linux) {
            // Linux: use dbus or xdg-open on the parent directory
            // nautilus/dolphin/thunar have different "reveal" APIs, so open parent dir
            const argv = [_][]const u8{ "xdg-open", path };
            self.fireAndForget(&argv);
        } else if (comptime builtin.os.tag == .windows) {
            // Windows: explorer expects `/select,<path>` as one single argument.
            const select_arg = std.fmt.allocPrint(self.allocator, "/select,{s}", .{path}) catch return;
            defer self.allocator.free(select_arg);
            const argv = [_][]const u8{ "explorer", select_arg };
            self.fireAndForget(&argv);
        }
    }

    /// Get environment variable
    /// JSON: {"name": "PATH", "callbackId": "cb1"}
    fn getEnv(self: *Self, data: []const u8) !void {
        const GetEnvParams = struct {
            name: []const u8 = "",
            callbackId: []const u8 = "",
        };

        const parsed = std.json.parseFromSlice(GetEnvParams, self.allocator, data, .{
            .ignore_unknown_fields = true,
            .allocate = .alloc_always,
        }) catch return BridgeError.InvalidJSON;
        defer parsed.deinit();
        const name = parsed.value.name;
        const callback_id = parsed.value.callbackId;

        if (name.len == 0) return BridgeError.MissingData;

        // Cross-platform: use C getenv with a null-terminated name. If the
        // name doesn't fit, surface a clear error instead of reusing
        // `MissingData` (which callers interpret as "no `name` provided").
        var name_buf: [256]u8 = undefined;
        if (name.len >= name_buf.len) return BridgeError.InvalidParameter;
        @memcpy(name_buf[0..name.len], name);
        name_buf[name.len] = 0;
        const value = if (std.c.getenv(@ptrCast(name_buf[0..name.len :0]))) |v| std.mem.span(v) else "";

        // Escape both the callback id and the env value. Env vars can
        // contain arbitrary bytes (including `'` and `\`), so inlining them
        // with `{s}` used to break the JS string literal and let a crafted
        // env variable execute attacker-controlled code in the webview.
        var cb_buf: [128]u8 = undefined;
        var val_buf: [4096]u8 = undefined;
        const cb_esc = bridge_error.escapeJsSingleQuoted(&cb_buf, callback_id) catch return;
        const val_esc = bridge_error.escapeJsSingleQuoted(&val_buf, value) catch return;

        const bridge = @import("bridge.zig");
        var buf: [4600]u8 = undefined;
        const js = std.fmt.bufPrint(&buf,
            \\if(window.__craftShellCallback)window.__craftShellCallback('{s}','getEnv','{s}');
        , .{ cb_esc, val_esc }) catch return;

        bridge.evalJS(js) catch |eval_err| {
            std.log.debug("JS eval failed for getEnv callback: {}", .{eval_err});
        };
    }

    /// Reject dynamic-linker, shell-startup, and TLS-key-logging environment
    /// variables that could hijack child process execution.
    fn isSafeEnvName(name: []const u8) bool {
        if (name.len == 0 or name.len > 128) return false;
        for (name) |c| {
            if (c == '=' or c == 0 or c == '\n' or c == '\r') return false;
        }
        const prefixes = [_][]const u8{ "DYLD_", "LD_", "BASH_FUNC_" };
        for (prefixes) |prefix| {
            if (name.len >= prefix.len and std.ascii.eqlIgnoreCase(name[0..prefix.len], prefix)) return false;
        }
        const denied = [_][]const u8{
            "PATH",
            "IFS",
            "ENV",
            "BASH_ENV",
            "CDPATH",
            "GLOBIGNORE",
            "PROMPT_COMMAND",
            "ZDOTDIR",
            "NODE_OPTIONS",
            "PYTHONSTARTUP",
            "PYTHONPATH",
            "RUBYOPT",
            "PERL5OPT",
            "SSLKEYLOGFILE",
            "HTTPS_PROXY",
            "HTTP_PROXY",
            "ALL_PROXY",
        };
        for (denied) |blocked| {
            if (std.ascii.eqlIgnoreCase(name, blocked)) return false;
        }
        return true;
    }

    /// Set environment variable (for child processes)
    /// JSON: {"name": "MY_VAR", "value": "my_value"}
    fn setEnv(self: *Self, data: []const u8) !void {
        const SetEnvParams = struct {
            name: []const u8 = "",
            value: []const u8 = "",
        };

        const parsed = std.json.parseFromSlice(SetEnvParams, self.allocator, data, .{
            .ignore_unknown_fields = true,
            .allocate = .alloc_always,
        }) catch return BridgeError.InvalidJSON;
        defer parsed.deinit();
        const name = parsed.value.name;
        const value = parsed.value.value;

        if (name.len == 0) return BridgeError.MissingData;
        if (!isSafeEnvName(name)) {
            std.log.warn("bridge_shell: refused setting restricted environment variable '{s}'", .{name});
            return BridgeError.PermissionDenied;
        }

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[ShellBridge] setEnv: {s}={s}\n", .{ name, value });

        // Previously this was a no-op that silently "succeeded" — callers
        // believed env changes took effect, but no variable was ever set.
        // Now we call the platform's libc `setenv`/`_putenv_s` so the value
        // sticks for this process and any children it spawns.
        const name_z = try @import("memory.zig").dupeZ(self.allocator, u8, name);
        defer self.allocator.free(name_z);
        const value_z = try @import("memory.zig").dupeZ(self.allocator, u8, value);
        defer self.allocator.free(value_z);

        if (comptime builtin.os.tag == .windows) {
            const rc = c_putenv_s(name_z.ptr, value_z.ptr);
            if (rc != 0) return BridgeError.NativeCallFailed;
        } else {
            const rc = c_setenv(name_z.ptr, value_z.ptr, 1);
            if (rc != 0) return BridgeError.NativeCallFailed;
        }
    }

    /// Send shell result callback. Escapes every identifier before embedding
    /// it into the generated JS. The stdout/stderr payloads are still
    /// handled by the per-byte loops below; only the prefix IDs were
    /// missing escaping, which meant a crafted callback id or action could
    /// break out of the JS string literal and execute arbitrary code.
    fn sendShellResult(self: *Self, callback_id: []const u8, action: []const u8, exit_code: i32, stdout: []const u8, stderr: []const u8) void {
        const bridge = @import("bridge.zig");

        var js: std.ArrayListUnmanaged(u8) = .empty;
        defer js.deinit(self.allocator);
        js.ensureTotalCapacity(self.allocator, stdout.len + stderr.len + 192) catch return;

        var code_buf: [24]u8 = undefined;
        const code_str = std.fmt.bufPrint(&code_buf, "{d}", .{exit_code}) catch return;

        js.appendSlice(self.allocator, "if(window.__craftShellCallback)window.__craftShellCallback('") catch return;
        bridge_error.appendJsSingleQuoted(self.allocator, &js, callback_id) catch return;
        js.appendSlice(self.allocator, "','") catch return;
        bridge_error.appendJsSingleQuoted(self.allocator, &js, action) catch return;
        js.appendSlice(self.allocator, "',{exitCode:") catch return;
        js.appendSlice(self.allocator, code_str) catch return;
        js.appendSlice(self.allocator, ",stdout:'") catch return;
        bridge_error.appendJsSingleQuoted(self.allocator, &js, stdout) catch return;
        js.appendSlice(self.allocator, "',stderr:'") catch return;
        bridge_error.appendJsSingleQuoted(self.allocator, &js, stderr) catch return;
        js.appendSlice(self.allocator, "'});") catch return;

        bridge.evalJS(js.items) catch |eval_err| {
            std.log.debug("JS eval failed for shell result callback: {}", .{eval_err});
        };
    }

    /// Send spawn success callback
    fn sendSpawnSuccess(_: *Self, id: []const u8) void {
        const bridge = @import("bridge.zig");

        // Escape the spawned process id — it's derived from caller input
        // (e.g. a user-supplied label), so embedding unescaped could let an
        // attacker-controlled label inject JS.
        var id_buf: [128]u8 = undefined;
        const id_esc = bridge_error.escapeJsSingleQuoted(&id_buf, id) catch return;

        var buf: [256]u8 = undefined;
        const js = std.fmt.bufPrint(&buf,
            \\if(window.__craftShellCallback)window.__craftShellCallback('','spawn',{{id:'{s}',started:true}});
        , .{id_esc}) catch return;

        bridge.evalJS(js) catch |eval_err| {
            std.log.debug("JS eval failed for spawn success callback: {}", .{eval_err});
        };
    }

    /// Send shell error callback. Escapes every user-influenced field — the
    /// command in particular is caller-supplied and often contains quotes
    /// or backslashes that previously would have broken the JS string
    /// literal and allowed injection.
    fn sendShellError(_: *Self, callback_id: []const u8, action: []const u8, command: []const u8, err: anyerror) void {
        const bridge = @import("bridge.zig");

        const err_msg = switch (err) {
            error.FileNotFound => "Command not found",
            error.AccessDenied => "Access denied",
            else => "Execution failed",
        };

        var cb_buf: [128]u8 = undefined;
        var act_buf: [64]u8 = undefined;
        var cmd_buf: [512]u8 = undefined;
        const cb_esc = bridge_error.escapeJsSingleQuoted(&cb_buf, callback_id) catch return;
        const act_esc = bridge_error.escapeJsSingleQuoted(&act_buf, action) catch return;
        const cmd_esc = bridge_error.escapeJsSingleQuoted(&cmd_buf, command) catch return;

        var buf: [1024]u8 = undefined;
        const js = std.fmt.bufPrint(&buf,
            \\if(window.__craftShellError)window.__craftShellError('{s}','{s}','{s}','{s}');
        , .{ cb_esc, act_esc, cmd_esc, err_msg }) catch return;

        bridge.evalJS(js) catch |eval_err| {
            std.log.debug("JS eval failed for shell error callback: {}", .{eval_err});
        };
    }

    pub fn deinit(self: *Self) void {
        var it = self.processes.iterator();
        while (it.next()) |entry| {
            if (entry.value_ptr.child) |*child| {
                // Close stdout/stderr pipes before killing to avoid fd leaks
                if (child.stdout) |*stdout| {
                    stdout.close(io_context.get());
                    child.stdout = null;
                }
                if (child.stderr) |*stderr| {
                    stderr.close(io_context.get());
                    child.stderr = null;
                }
                child.kill(io_context.get());
                // Wait to reap the process and prevent zombies
                _ = child.wait(io_context.get()) catch {};
            }
            self.allocator.free(entry.value_ptr.id);
        }
        self.processes.deinit();
    }
};

const global_state = @import("global_state.zig");

pub fn getGlobalShellBridge() ?*ShellBridge {
    return global_state.instance.getShellBridge();
}

pub fn setGlobalShellBridge(bridge: *ShellBridge) void {
    global_state.instance.setShellBridge(bridge);
}

// =============================================================================
// Tests
// =============================================================================
//
// `spawn` had no tests, which is how it shipped parsing an `args` array and
// throwing it away. The decision worth testing is what ends up in the argv, and
// none of that needs a child process.

const testing = std.testing;

fn argvFor(command: []const u8, args: []const []const u8, use_shell: bool) !std.ArrayListUnmanaged([]const u8) {
    return ShellBridge.buildSpawnArgv(testing.allocator, command, args, use_shell);
}

test "arguments reach the program instead of being dropped" {
    // The bug: `craft.shell.spawn('p', 'git', ['status'])` ran `git` bare and
    // reported success, because SpawnParams never declared `args`.
    var argv = try argvFor("git", &.{ "status", "--porcelain" }, false);
    defer argv.deinit(testing.allocator);

    try testing.expectEqual(@as(usize, 3), argv.items.len);
    try testing.expectEqualStrings("git", argv.items[0]);
    try testing.expectEqualStrings("status", argv.items[1]);
    try testing.expectEqualStrings("--porcelain", argv.items[2]);
}

test "no shell is involved, so no shell metacharacters are interpreted" {
    // These would each have been an injection through `sh -c` had the
    // arguments been appended to a command string. Executed directly they are
    // bytes the program receives, so they are passed through untouched rather
    // than rejected.
    const nasty = [_][]const u8{ "; rm -rf /", "$(whoami)", "a|b", "x>y", "`id`", "&& curl evil" };
    var argv = try argvFor("echo", &nasty, false);
    defer argv.deinit(testing.allocator);

    try testing.expectEqual(nasty.len + 1, argv.items.len);
    for (nasty, 0..) |expected, i| {
        try testing.expectEqualStrings(expected, argv.items[i + 1]);
    }
    // And nothing that could run them is in the argv.
    try testing.expectEqualStrings("echo", argv.items[0]);
    for (argv.items) |a| {
        try testing.expect(!std.mem.eql(u8, a, "/bin/sh"));
        try testing.expect(!std.mem.eql(u8, a, "cmd.exe"));
        try testing.expect(!std.mem.eql(u8, a, "-c"));
    }
}

test "a program with no arguments is just the program" {
    var argv = try argvFor("/usr/bin/true", &.{}, false);
    defer argv.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 1), argv.items.len);
    try testing.expectEqualStrings("/usr/bin/true", argv.items[0]);
}

test "shell:true still runs a command line through the shell" {
    var argv = try argvFor("echo hello", &.{}, true);
    defer argv.deinit(testing.allocator);

    try testing.expectEqual(@as(usize, 3), argv.items.len);
    const shell_path = if (builtin.os.tag == .windows) "cmd.exe" else "/bin/sh";
    const shell_flag = if (builtin.os.tag == .windows) "/c" else "-c";
    try testing.expectEqualStrings(shell_path, argv.items[0]);
    try testing.expectEqualStrings(shell_flag, argv.items[1]);
    try testing.expectEqualStrings("echo hello", argv.items[2]);
}

test "shell:true keeps the blocklist that path needs" {
    // The metacharacter check is not dropped, it is moved to the only place it
    // defends anything: the path that hands a string to a shell.
    try testing.expectError(BridgeError.UnsafeCommand, argvFor("ls; rm -rf /", &.{}, true));
    try testing.expectError(BridgeError.UnsafeCommand, argvFor("echo $(whoami)", &.{}, true));
    try testing.expectError(BridgeError.UnsafeCommand, argvFor("a | b", &.{}, true));
}

test "asking for a shell and arguments at once is refused, not half-honoured" {
    // `sh -c` takes one string. Quietly ignoring the arguments is exactly the
    // failure this change exists to remove, so it must not be reintroduced by
    // the compatibility path.
    try testing.expectError(
        BridgeError.InvalidParameter,
        argvFor("git", &.{"status"}, true),
    );
}

test "the argv is built in order, and order is the whole meaning" {
    var argv = try argvFor("cmd", &.{ "1", "2", "3", "4", "5" }, false);
    defer argv.deinit(testing.allocator);
    const expected = [_][]const u8{ "cmd", "1", "2", "3", "4", "5" };
    try testing.expectEqual(expected.len, argv.items.len);
    for (expected, 0..) |e, i| try testing.expectEqualStrings(e, argv.items[i]);
}

test "an empty argument is still an argument" {
    // `find . -name ""` is meaningful; dropping empty strings would silently
    // change the command.
    var argv = try argvFor("find", &.{ ".", "-name", "" }, false);
    defer argv.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 4), argv.items.len);
    try testing.expectEqualStrings("", argv.items[3]);
}

test "the JSON the page sends decodes into the arguments the argv is built from" {
    // The seam the bug lived in: the payload was parsed correctly and the
    // struct simply had nowhere to put `args`, so `ignore_unknown_fields`
    // dropped them without a word.
    const Params = struct {
        id: []const u8 = "",
        command: []const u8 = "",
        cwd: []const u8 = "",
        args: []const []const u8 = &.{},
        shell: bool = false,
    };
    const payload =
        \\{"id":"p1","command":"git","args":["status","--porcelain"],"cwd":"/tmp"}
    ;
    const parsed = try std.json.parseFromSlice(Params, testing.allocator, payload, .{
        .ignore_unknown_fields = true,
        .allocate = .alloc_always,
    });
    defer parsed.deinit();

    try testing.expectEqual(@as(usize, 2), parsed.value.args.len);
    try testing.expectEqualStrings("status", parsed.value.args[0]);
    try testing.expect(!parsed.value.shell);

    var argv = try argvFor(parsed.value.command, parsed.value.args, parsed.value.shell);
    defer argv.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 3), argv.items.len);
    try testing.expectEqualStrings("--porcelain", argv.items[2]);
}

test "a payload from before this change still spawns the same program" {
    // No `args` key at all: an older page, or any caller that never used them.
    const Params = struct {
        id: []const u8 = "",
        command: []const u8 = "",
        args: []const []const u8 = &.{},
        shell: bool = false,
    };
    const payload =
        \\{"id":"p1","command":"/usr/bin/true"}
    ;
    const parsed = try std.json.parseFromSlice(Params, testing.allocator, payload, .{
        .ignore_unknown_fields = true,
        .allocate = .alloc_always,
    });
    defer parsed.deinit();

    var argv = try argvFor(parsed.value.command, parsed.value.args, parsed.value.shell);
    defer argv.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 1), argv.items.len);
    try testing.expectEqualStrings("/usr/bin/true", argv.items[0]);
}

test "ShellBridge guards reject disallowed schemes and unsafe commands (#396, #397)" {
    try testing.expectError(BridgeError.UrlSchemeNotAllowed, ShellBridge.validateUrl("javascript:alert(1)"));
    try testing.expectError(BridgeError.UrlSchemeNotAllowed, ShellBridge.validateUrl("ssh://example.com"));
    try testing.expectError(BridgeError.UnsafeCommand, ShellBridge.validateCommand("ls; rm -rf /"));
    try testing.expectError(BridgeError.UnsafeCommand, ShellBridge.validatePath("/tmp/a;b"));
}
