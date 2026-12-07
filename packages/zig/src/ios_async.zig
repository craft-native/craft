//! The machinery an asynchronous reply needs, built once.
//!
//! Everything served so far answers from inside the dispatch: the request id
//! is on `request_context`'s stack, the reply reads it, done. A completion
//! handler breaks both halves of that at once — it fires after the dispatch
//! frame is gone (so the id is no longer anywhere), and it fires on whatever
//! queue the framework felt like (so `evaluateJavaScript`, which is
//! main-thread-only, cannot be called from it directly).
//!
//! Getting this wrong is not hypothetical; it is the repo's inheritance.
//! `request_context.current()` returning null in a late reply silently drops
//! correlation to action-name matching, which hands caller B's answer to
//! caller A whenever two calls of one action are in flight. And the previous
//! block implementation was built on the stack and handed to an async API,
//! with its own doc comment asserting a lifetime ("valid for duration of
//! call") that async precisely does not honour.
//!
//! Three pieces, each chosen for being checkable:
//!
//!   - a slot pool that captures {request id, action} at dispatch time, with
//!     generation counters so a stale or double-firing completion cannot
//!     resolve a slot that has been reused;
//!   - completion blocks that are module-level and flagged BLOCK_IS_GLOBAL,
//!     because `Block_copy` on a global block returns the same pointer —
//!     no heap copy, no descriptor lifetime, no copy/dispose helpers. Each
//!     pool slot has its own pre-built block with the slot index baked in,
//!     which is how a non-capturing block knows who it is;
//!   - delivery hopped to the main queue with `dispatch_async_f` — the
//!     function-pointer variant, so the hop itself needs no block at all.

const std = @import("std");
const builtin = @import("builtin");
const objc_runtime = @import("objc_runtime.zig");
const request_context = @import("request_context.zig");
const window_context = @import("window_context.zig");
const bridge_error = @import("bridge_error.zig");
const compat_mutex = @import("compat_mutex.zig");

const objc = objc_runtime.objc;
const is_darwin = builtin.target.os.tag.isDarwin();

/// How many async calls may be in flight at once.
///
/// A page that exceeds it gets an answer rather than silence, which was the
/// point: `acquire` returns null and every caller reports `NativeCallFailed`.
/// Not the `Busy` this comment used to promise — no such code exists, and
/// adding one touches every caller's `poolFull`, so it is filed rather than
/// smuggled in here (#225).
pub const max_in_flight = 16;

const Slot = struct {
    /// Incremented on every acquire and release. A completion carrying a
    /// stale generation is a late or duplicate fire for a call that has
    /// already been answered; it must do nothing rather than resolve
    /// whoever owns the slot now.
    generation: u32 = 0,
    in_use: bool = false,
    /// The id the reply names. -1 for a call the page sent without one.
    request_id: i64 = -1,
    /// The window and webview that originated this call, captured at dispatch
    /// so the async reply lands back in the calling window in multi-window
    /// apps instead of falling back to the primary webview.
    sender_window: window_context.Handle = 0,
    sender_webview: window_context.Handle = 0,
    /// The action, copied into fixed storage: the dispatch frame's slices are
    /// dead by the time the completion fires.
    action_buf: [64]u8 = undefined,
    action_len: usize = 0,
    /// What the completion resolved. Written on the firing thread, read on
    /// the main thread after the dispatch_async_f hop.
    granted: bool = false,
    /// A module-shaped reply, for completions this file cannot shape itself.
    /// Owned by the slot; freed on delivery. Null means use `granted`.
    json: ?[]u8 = null,
    /// Which error to report when `failed`. Defaults to the generic one, so
    /// `deliverError` keeps its meaning and only a caller that knows better
    /// has to say so.
    fail_code: bridge_error.BridgeError = bridge_error.BridgeError.NativeCallFailed,
    /// Set when the reply could not be produced at all. Distinct from a null
    /// `json`, which legitimately means "this was a BOOL completion" — without
    /// the flag, a failure falls through to the BOOL wording and resolves
    /// `"denied"` for a caller expecting an array. That is a wrong answer
    /// reported as success, and the page's catch never runs.
    failed: bool = false,
    /// Whether this lease has handed a pool block to a framework and is still
    /// waiting for it. Cleared by the first fire, so a framework that calls
    /// its completion twice queues one hop rather than two.
    completion_armed: bool = false,
};

fn retainWebView(handle: window_context.Handle) void {
    if (comptime !is_darwin or builtin.is_test) return;
    if (handle == 0) return;
    _ = objc.retain(@as(objc.id, @ptrFromInt(handle)));
}

fn releaseWebView(handle: window_context.Handle) void {
    if (comptime !is_darwin or builtin.is_test) return;
    if (handle == 0) return;
    objc.release(@as(objc.id, @ptrFromInt(handle)));
}

/// Clear everything a lease may have written, so the next one starts clean.
///
/// Both release paths call it — the hop that delivered, and `abandon` — so a
/// slot is never handed out carrying the last lease's answer. `abandon` did
/// not free a stashed payload before, which leaked it whenever a module
/// abandoned a ticket it had already filled (#225).
///
/// Call with the mutex held, and move `json` and `sender_webview` out first
/// if you are delivering them: this frees/releases whatever is still there.
fn resetReply(slot: *Slot) void {
    if (slot.json) |owned| std.heap.c_allocator.free(owned);
    slot.json = null;
    if (slot.sender_webview != 0) releaseWebView(slot.sender_webview);
    slot.sender_window = 0;
    slot.sender_webview = 0;
    slot.failed = false;
    slot.fail_code = bridge_error.BridgeError.NativeCallFailed;
    slot.granted = false;
    slot.completion_armed = false;
}

var slots: [max_in_flight]Slot = @splat(.{});
var slots_mutex: compat_mutex.Mutex = .{};

/// A slot ticket: which slot, and which lease of it.
pub const Ticket = struct {
    index: u5,
    generation: u32,
};

/// Capture the current request's identity for a reply that will arrive after
/// the dispatch is gone. Called from inside the dispatch, which is the only
/// place `request_context.current()` still means this call.
///
/// Null means the pool is full. The caller must answer Busy — returning
/// silence here would reproduce the exact bug this file exists to prevent.
pub fn acquire(action: []const u8) ?Ticket {
    if (action.len > 64) return null;

    slots_mutex.lock();
    defer slots_mutex.unlock();

    for (&slots, 0..) |*slot, i| {
        if (slot.in_use) continue;
        slot.in_use = true;
        slot.generation +%= 1;
        slot.request_id = if (request_context.current()) |id| @intCast(id) else -1;
        slot.sender_window = window_context.current() orelse 0;
        slot.sender_webview = window_context.currentWebView() orelse 0;
        retainWebView(slot.sender_webview);
        @memcpy(slot.action_buf[0..action.len], action);
        slot.action_len = action.len;
        return .{ .index = @intCast(i), .generation = slot.generation };
    }
    return null;
}

/// Release without replying — for the error path between acquire and the
/// framework call, where the caller is about to answer synchronously itself.
pub fn abandon(ticket: Ticket) void {
    slots_mutex.lock();
    defer slots_mutex.unlock();
    const slot = &slots[ticket.index];
    if (slot.generation != ticket.generation or !slot.in_use) return;
    resetReply(slot);
    slot.in_use = false;
    slot.generation +%= 1;
}

// ---------------------------------------------------------------------------
// The block pool: one pre-built BOOL-completion block per slot.
// ---------------------------------------------------------------------------

const BlockDescriptor = extern struct {
    reserved: c_ulong = 0,
    size: c_ulong,
};

/// void (^)(BOOL) — the shape of `requestAccessForMediaType:completionHandler:`
/// and, with the error parameter ignored by the invoke, close enough to
/// `requestAuthorizationWithOptions:` that each gets its own invoke below.
const BoolBlock = extern struct {
    isa: ?*anyopaque,
    flags: c_int,
    reserved: c_int = 0,
    invoke: *const anyopaque,
    descriptor: *const BlockDescriptor,
};

/// 1 << 28. A global block is never copied: `Block_copy` returns the same
/// pointer. That is the entire trick — no heap block, no copy/dispose pair,
/// no descriptor lifetime, and the pool's blocks are safely handed to any
/// API that escapes them.
const BLOCK_IS_GLOBAL: c_int = 1 << 28;

const bool_block_descriptor = BlockDescriptor{ .size = @sizeOf(BoolBlock) };

extern var _NSConcreteGlobalBlock: anyopaque;

/// The per-slot invokes. Comptime-generated so each block knows its slot
/// without capturing anything: the index is baked into the function, and the
/// function is baked into the block.
fn makeBoolInvoke(comptime index: u5) *const anyopaque {
    const S = struct {
        fn invoke(_: *const BoolBlock, granted: bool) callconv(.c) void {
            completionFired(index, granted, false);
        }
    };
    return @ptrCast(&S.invoke);
}

/// void (^)(BOOL, NSError *) — `requestAuthorizationWithOptions:` and friends.
/// An NSError means the request failed, not that the user denied it. Preserve
/// that distinction so a headless or ineligible app cannot appear to have a
/// normal denial while its authorization status stays notDetermined.
fn makeBoolErrorInvoke(comptime index: u5) *const anyopaque {
    const S = struct {
        fn invoke(_: *const BoolBlock, granted: bool, err: objc.id) callconv(.c) void {
            if (err) |native_error| {
                if (objc.sel_registerName("localizedDescription")) |sel| {
                    if (objc.msgSendId(native_error, sel)) |description| {
                        if (objc.getNSStringUTF8(description)) |utf8|
                            std.log.warn("asynchronous authorization failed: {s}", .{std.mem.span(utf8)});
                    }
                }
            }
            completionFired(index, granted, err != null);
        }
    };
    return @ptrCast(&S.invoke);
}

fn makeBlocks(comptime maker: fn (comptime u5) *const anyopaque) [max_in_flight]BoolBlock {
    var out: [max_in_flight]BoolBlock = undefined;
    for (&out, 0..) |*b, i| {
        b.* = .{
            .isa = &_NSConcreteGlobalBlock,
            .flags = BLOCK_IS_GLOBAL,
            .invoke = maker(@intCast(i)),
            .descriptor = &bool_block_descriptor,
        };
    }
    return out;
}

var bool_blocks: [max_in_flight]BoolBlock = if (is_darwin) makeBlocks(makeBoolInvoke) else undefined;
var bool_error_blocks: [max_in_flight]BoolBlock = if (is_darwin) makeBlocks(makeBoolErrorInvoke) else undefined;

/// Mark this lease as waiting for its pool block to fire.
///
/// There is one block per *slot*, not per lease, so the block itself cannot
/// say which call it belongs to. This is what lets the first fire be told
/// from the second: the fire consumes the arming, and a framework that calls
/// its completion twice gets one hop.
fn armCompletion(ticket: Ticket) void {
    slots_mutex.lock();
    defer slots_mutex.unlock();
    const slot = &slots[ticket.index];
    if (!slot.in_use or slot.generation != ticket.generation) return;
    slot.completion_armed = true;
}

/// The block to pass as a `void (^)(BOOL)` completion handler for the call
/// this ticket was acquired for.
pub fn boolBlock(ticket: Ticket) *anyopaque {
    armCompletion(ticket);
    return @ptrCast(&bool_blocks[ticket.index]);
}

/// The block to pass as a `void (^)(BOOL, NSError *)` completion handler.
pub fn boolErrorBlock(ticket: Ticket) *anyopaque {
    armCompletion(ticket);
    return @ptrCast(&bool_error_blocks[ticket.index]);
}

// ---------------------------------------------------------------------------
// Firing: any thread → main queue → reply.
// ---------------------------------------------------------------------------

const dispatch_function_t = *const fn (?*anyopaque) callconv(.c) void;
extern "c" fn dispatch_async_f(queue: *anyopaque, context: ?*anyopaque, work: dispatch_function_t) void;
/// `dispatch_get_main_queue()` is a macro over this global.
extern var _dispatch_main_q: anyopaque;

fn completionFired(index: u5, granted: bool, failed: bool) void {
    // Record the outcome under the lock, but deliver from the main queue:
    // the reply ends in `evaluateJavaScript`, which is main-thread-only, and
    // this may be running on whatever queue the framework chose.
    var ticket: Ticket = undefined;
    {
        slots_mutex.lock();
        defer slots_mutex.unlock();
        const slot = &slots[index];
        if (!slot.in_use) return; // stale fire for an abandoned slot
        // A second fire for the same lease, or a fire for a lease that never
        // armed a pool block. Either way the answer is not this one's to give.
        if (!slot.completion_armed) return;
        slot.completion_armed = false;
        slot.granted = granted;
        slot.failed = failed;
        ticket = .{ .index = index, .generation = slot.generation };
    }

    // The lease the outcome belongs to, not just the slot: by the time this
    // hop runs, the slot may have been answered and re-leased (#225).
    dispatch_async_f(&_dispatch_main_q, ticketContext(ticket), deliverOnMain);
}

fn deliverOnMain(context: ?*anyopaque) callconv(.c) void {
    const ticket = ticketFromContext(context) orelse return;

    var action_buf: [64]u8 = undefined;
    var action_len: usize = 0;
    var request_id: i64 = -1;
    var sender_window: window_context.Handle = 0;
    var sender_webview: window_context.Handle = 0;
    var granted = false;
    var json: ?[]u8 = null;
    var failed = false;
    var fail_code = bridge_error.BridgeError.NativeCallFailed;
    {
        slots_mutex.lock();
        defer slots_mutex.unlock();
        const slot = &slots[ticket.index];
        // The slot being in use is not enough: it may be in use by a *later*
        // call. Two deliver* calls for one ticket could both pass their own
        // check before the first hop ran, and the second would then answer
        // whoever leased the slot next, with the first one's outcome (#225).
        if (!slot.in_use or slot.generation != ticket.generation) return;
        action_len = slot.action_len;
        @memcpy(action_buf[0..action_len], slot.action_buf[0..action_len]);
        request_id = slot.request_id;
        sender_window = slot.sender_window;
        sender_webview = slot.sender_webview;
        granted = slot.granted;
        json = slot.json;
        failed = slot.failed;
        fail_code = slot.fail_code;
        // Moved out, so the reset below has nothing left to free or release.
        slot.json = null;
        slot.sender_window = 0;
        slot.sender_webview = 0;
        resetReply(slot);
        slot.in_use = false;
        slot.generation +%= 1;
    }
    defer if (json) |owned| std.heap.c_allocator.free(owned);
    defer releaseWebView(sender_webview);

    const action = action_buf[0..action_len];

    // Restore both the request id and the originating window/webview captured
    // at dispatch so the reply resolves the caller's promise in the window
    // that actually made the request.
    const has_window_context = sender_window != 0 or sender_webview != 0;
    if (has_window_context) window_context.push(sender_window, sender_webview);
    defer if (has_window_context) window_context.pop();

    request_context.push(if (request_id < 0) null else @intCast(request_id));
    defer request_context.pop();

    if (failed) {
        bridge_error.sendErrorToJS(std.heap.c_allocator, action, fail_code);
        return;
    }

    bridge_error.sendResultToJS(
        std.heap.c_allocator,
        action,
        json orelse if (granted) "\"granted\"" else "\"denied\"",
    );
}

/// Deliver a reply for a ticket whose completion this file could not shape.
///
/// The pre-built pool blocks cover `void (^)(BOOL)` and `void (^)(BOOL, NSError *)`,
/// which is most permission-style APIs and nothing else. A completion handing
/// back an array — `getPendingNotificationRequestsWithCompletionHandler:` — has
/// to be shaped by the module that knows how to serialise it.
///
/// So a module may build its own block, and still get the two things that are
/// genuinely hard: the request id captured at dispatch (the block reads its
/// ticket from wherever it stashed it) and the hop to the main queue. It hands
/// the finished JSON here and this does the rest.
///
/// The JSON is copied, because the caller's buffer is usually a stack local in
/// a completion that returns immediately after this call.
pub fn deliverJson(ticket: Ticket, json: []const u8) void {
    const allocator = std.heap.c_allocator;

    slots_mutex.lock();
    const valid = slots[ticket.index].in_use and slots[ticket.index].generation == ticket.generation;
    if (valid) {
        // Stash the payload on the slot so the main-queue hop carries nothing
        // but an index, same as the BOOL path.
        if (allocator.dupe(u8, json)) |copy| {
            slots[ticket.index].json = copy;
        } else |_| {
            slots[ticket.index].failed = true;
        }
    }
    slots_mutex.unlock();

    if (!valid) return;
    dispatch_async_f(&_dispatch_main_q, ticketContext(ticket), deliverOnMain);
}

/// Reply to a captured call with a *specific* error.
///
/// `deliverError` reports `NativeCallFailed`, which is right for "the answer
/// could not be shaped" and wrong for everything else. A user tapping Cancel
/// on a picker is not a native call failing — the call worked perfectly and
/// the answer is "no". Telling the page otherwise sends anyone reading the
/// error looking for a bug that is not there.
pub fn deliverErrorCode(ticket: Ticket, err: bridge_error.BridgeError) void {
    slots_mutex.lock();
    const valid = slots[ticket.index].in_use and slots[ticket.index].generation == ticket.generation;
    if (valid) {
        slots[ticket.index].failed = true;
        slots[ticket.index].fail_code = err;
    }
    slots_mutex.unlock();

    if (!valid) return;
    dispatch_async_f(&_dispatch_main_q, ticketContext(ticket), deliverOnMain);
}

// ---------------------------------------------------------------------------
// Deadlines: a reply for a framework that may never call back.
// ---------------------------------------------------------------------------

extern "c" fn dispatch_time(when: u64, delta: i64) u64;
extern "c" fn dispatch_after_f(when: u64, queue: *anyopaque, context: ?*anyopaque, work: dispatch_function_t) void;

/// Run `work` on the main queue after `timeout_ms`, with `ticket` as its
/// context. Read it back with `ticketFromDeadline`.
///
/// The timer cannot be cancelled, so it always fires, and `work` must do
/// nothing for a call that has already been answered. The module decides that
/// under its own lock, by comparing the whole ticket, index and generation:
/// `deliver*` checks the generation only when it queues the hop, so it cannot
/// stop two answers on its own.
///
/// The clock is uptime, which pauses only while the device sleeps. A suspended
/// app cannot run `work`, but a deadline that passed meanwhile fires as soon as
/// the app resumes, and can race a completion that was also held back.
pub fn scheduleDeadline(ticket: Ticket, timeout_ms: u32, work: dispatch_function_t) void {
    if (!is_darwin) return;
    const delay_ns: i64 = @as(i64, timeout_ms) * 1_000_000;
    dispatch_after_f(dispatch_time(0, delay_ns), &_dispatch_main_q, ticketContext(ticket), work);
}

/// The ticket a deadline's `work` was scheduled for.
pub fn ticketFromDeadline(context: ?*anyopaque) Ticket {
    return ticketFromContext(context) orelse unreachable;
}

/// The whole ticket in the context pointer, plus one so it is never null.
/// Relies on 64-bit pointers: a `u32` generation shifted past the index bits.
///
/// Used by the main-queue hop as well as the deadline. Both need to say which
/// *lease* they are for, and a pointer-sized context is the only thing either
/// `dispatch_async_f` or `dispatch_after_f` will carry.
fn ticketContext(ticket: Ticket) ?*anyopaque {
    const encoded = (@as(usize, ticket.generation) << 5) | @as(usize, ticket.index);
    return @ptrFromInt(encoded + 1);
}

fn ticketFromContext(context: ?*anyopaque) ?Ticket {
    const encoded = @intFromPtr(context orelse return null) - 1;
    return .{
        .index = @intCast(encoded & 31),
        .generation = @intCast(encoded >> 5),
    };
}

/// Reply to a captured call with an error rather than a result.
///
/// A module's own completion can fail to shape its answer — a nil object where
/// one was promised, a serialisation that ran out of room. Without this the
/// only options were silence (the page waits out its timeout) or a fabricated
/// result. The slot is released either way.
pub fn deliverError(ticket: Ticket) void {
    slots_mutex.lock();
    const valid = slots[ticket.index].in_use and slots[ticket.index].generation == ticket.generation;
    if (valid) slots[ticket.index].failed = true;
    slots_mutex.unlock();

    if (!valid) return;
    dispatch_async_f(&_dispatch_main_q, ticketContext(ticket), deliverOnMain);
}

const testing = std.testing;

test "acquire captures the current request id, release makes the slot reusable" {
    request_context.push(42);
    defer request_context.pop();

    const ticket = acquire("requestPermission") orelse return error.PoolUnexpectedlyFull;
    try testing.expectEqual(@as(i64, 42), slots[ticket.index].request_id);
    try testing.expectEqualStrings("requestPermission", slots[ticket.index].action_buf[0..slots[ticket.index].action_len]);

    abandon(ticket);
    try testing.expect(!slots[ticket.index].in_use);
}

test "a stale ticket cannot abandon a slot that was re-leased" {
    const first = acquire("a") orelse return error.PoolUnexpectedlyFull;
    abandon(first);

    // Re-lease the same slot; the old ticket's generation is now stale.
    const second = acquire("b") orelse return error.PoolUnexpectedlyFull;
    defer abandon(second);

    abandon(first); // must be a no-op
    try testing.expect(slots[second.index].in_use);
}

test "the pool exhausts loudly rather than silently" {
    var tickets: [max_in_flight]Ticket = undefined;
    var n: usize = 0;
    defer for (tickets[0..n]) |t| abandon(t);

    while (n < max_in_flight) : (n += 1) {
        tickets[n] = acquire("x") orelse break;
    }
    // Whatever other tests leased, the pool must end by refusing with null —
    // never by handing out a slot it does not have.
    try testing.expect(acquire("one-too-many") == null);
}

test "an action longer than the slot's storage is refused at acquire" {
    // Truncating it instead would make the eventual reply name a different
    // action than the page called — correlation by wrong name, reported as
    // success.
    // (`**` no longer lexes as one operator in this Zig; @splat says the same.)
    const long: [65]u8 = @splat('a');
    try testing.expect(acquire(&long) == null);
}

test "a module-shaped reply is carried and freed, and beats the granted flag" {
    request_context.push(5);
    const ticket = acquire("getPendingNotifications") orelse return error.PoolUnexpectedlyFull;
    request_context.pop();

    deliverJson(ticket, "[{\"id\":\"a\"}]");

    // The payload is on the slot until the main-queue hop drains it. Reading it
    // here is the only way to assert the copy happened without a run loop.
    slots_mutex.lock();
    defer slots_mutex.unlock();
    try testing.expect(slots[ticket.index].json != null);
    try testing.expectEqualStrings("[{\"id\":\"a\"}]", slots[ticket.index].json.?);

    // Drain by hand so the test leaves no allocation behind: the dispatch hop
    // will not run without a live main queue.
    std.heap.c_allocator.free(slots[ticket.index].json.?);
    slots[ticket.index].json = null;
    slots[ticket.index].in_use = false;
    slots[ticket.index].generation +%= 1;
}

test "a stale ticket cannot inject a payload into a re-leased slot" {
    const first = acquire("a") orelse return error.PoolUnexpectedlyFull;
    abandon(first);
    const second = acquire("b") orelse return error.PoolUnexpectedlyFull;
    defer abandon(second);

    deliverJson(first, "\"stale\"");

    slots_mutex.lock();
    defer slots_mutex.unlock();
    try testing.expect(slots[second.index].json == null);
}

test "a reply that could not be shaped is flagged, not silently downgraded" {
    // Without the flag, a failure falls through to the BOOL wording and the
    // caller gets the string "denied" where it expected an array — a wrong
    // answer delivered as success. The flag is what makes deliverOnMain send
    // an error instead.
    request_context.push(3);
    const ticket = acquire("getPendingNotifications") orelse return error.PoolUnexpectedlyFull;
    request_context.pop();

    deliverError(ticket);

    slots_mutex.lock();
    defer slots_mutex.unlock();
    try testing.expect(slots[ticket.index].failed);
    try testing.expect(slots[ticket.index].json == null);

    // Drain by hand: no run loop here to service the dispatch hop.
    slots[ticket.index].failed = false;
    slots[ticket.index].in_use = false;
    slots[ticket.index].generation +%= 1;
}

test "a cancel reports being cancelled, not a native failure" {
    // The distinction matters to whoever reads the error. A user tapping
    // Cancel is not a native call failing — the call worked and the answer is
    // "no" — and reporting NativeCallFailed sends a reader looking for a bug
    // that is not there.
    request_context.push(11);
    const ticket = acquire("pickImage") orelse return error.PoolUnexpectedlyFull;
    request_context.pop();

    deliverErrorCode(ticket, bridge_error.BridgeError.Cancelled);

    slots_mutex.lock();
    defer slots_mutex.unlock();
    try testing.expect(slots[ticket.index].failed);
    try testing.expectEqual(bridge_error.BridgeError.Cancelled, slots[ticket.index].fail_code);

    slots[ticket.index].failed = false;
    slots[ticket.index].fail_code = bridge_error.BridgeError.NativeCallFailed;
    slots[ticket.index].in_use = false;
    slots[ticket.index].generation +%= 1;
}

test "the generic deliverError still means a native failure" {
    // deliverErrorCode must not have changed what deliverError says: a
    // shaping failure genuinely is a native call that did not produce an
    // answer, and that is the default a slot resets to.
    const ticket = acquire("x") orelse return error.PoolUnexpectedlyFull;
    deliverError(ticket);

    slots_mutex.lock();
    defer slots_mutex.unlock();
    try testing.expectEqual(bridge_error.BridgeError.NativeCallFailed, slots[ticket.index].fail_code);

    slots[ticket.index].failed = false;
    slots[ticket.index].in_use = false;
    slots[ticket.index].generation +%= 1;
}

test "a hop for a lease that has ended cannot answer the call that replaced it" {
    // The race #225 is about. Two deliver* calls for one ticket can both pass
    // their own generation check before the first hop runs: the first hop
    // answers and releases the slot, a new call leases it, and the second hop
    // then hands that call the first one's outcome.
    request_context.push(7);
    const first = acquire("pickImage") orelse return error.PoolUnexpectedlyFull;
    request_context.pop();

    deliverJson(first, "\"first\"");
    deliverOnMain(ticketContext(first));
    try testing.expect(!slots[first.index].in_use);

    const second = acquire("getContacts") orelse return error.PoolUnexpectedlyFull;
    defer abandon(second);
    // Not incidental: `acquire` hands out the lowest free slot, so the call
    // that follows a released one takes its place. That is the whole setup.
    try testing.expectEqual(first.index, second.index);

    // The stale hop arrives. It must find the lease gone and do nothing.
    deliverOnMain(ticketContext(first));
    try testing.expect(slots[second.index].in_use);
    try testing.expectEqualStrings(
        "getContacts",
        slots[second.index].action_buf[0..slots[second.index].action_len],
    );
}

test "abandoning a ticket that already has an answer takes the answer with it" {
    // A module can fill a ticket and then abandon it — a completion that
    // shaped its reply and then found the call already settled. `abandon`
    // only flipped the flags, so the payload leaked and the flags stayed for
    // whoever leased the slot next.
    const first = acquire("getPendingNotifications") orelse return error.PoolUnexpectedlyFull;
    deliverJson(first, "[{\"id\":\"orphan\"}]");
    deliverErrorCode(first, bridge_error.BridgeError.Cancelled);
    try testing.expect(slots[first.index].json != null);

    abandon(first);
    try testing.expect(slots[first.index].json == null);
    try testing.expect(!slots[first.index].failed);
    try testing.expectEqual(bridge_error.BridgeError.NativeCallFailed, slots[first.index].fail_code);

    // And the next lease of that slot sees none of it.
    const second = acquire("getContacts") orelse return error.PoolUnexpectedlyFull;
    defer abandon(second);
    try testing.expectEqual(first.index, second.index);
    try testing.expect(slots[second.index].json == null);
    try testing.expect(!slots[second.index].granted);
}

test "a completion that fires twice answers with the first outcome, once" {
    // One block per slot, not per lease, so the block cannot tell its own
    // second fire from its first. The arming can: it is consumed by the fire.
    const ticket = acquire("requestPermission") orelse return error.PoolUnexpectedlyFull;
    defer abandon(ticket);

    _ = boolBlock(ticket);
    try testing.expect(slots[ticket.index].completion_armed);

    completionFired(ticket.index, true, false);
    try testing.expect(!slots[ticket.index].completion_armed);
    try testing.expect(slots[ticket.index].granted);

    // The framework calls back again, with the opposite answer.
    completionFired(ticket.index, false, false);
    try testing.expect(slots[ticket.index].granted);
}

test "a fire for a lease that armed no block is not its answer to give" {
    // A module that shapes its own reply through deliverJson never arms a
    // pool block. A stray fire on its slot must not resolve it.
    const ticket = acquire("getContacts") orelse return error.PoolUnexpectedlyFull;
    defer abandon(ticket);

    try testing.expect(!slots[ticket.index].completion_armed);
    completionFired(ticket.index, true, false);
    try testing.expect(!slots[ticket.index].granted);
}

test "BOOL plus NSError completion rejects instead of reporting a denial" {
    const ticket = acquire("requestPermission") orelse return error.PoolUnexpectedlyFull;
    defer abandon(ticket);

    _ = boolErrorBlock(ticket);
    completionFired(ticket.index, false, true);
    try testing.expect(slots[ticket.index].failed);
    try testing.expectEqual(bridge_error.BridgeError.NativeCallFailed, slots[ticket.index].fail_code);
}

test "a deadline's context carries the complete ticket" {
    const original: Ticket = .{ .index = 31, .generation = 0xfedcba98 };
    const decoded = ticketFromDeadline(ticketContext(original));
    try testing.expectEqual(original.index, decoded.index);
    try testing.expectEqual(original.generation, decoded.generation);
}

test "acquire captures the originating window and webview, and abandon clears them" {
    window_context.resetForTesting();
    defer window_context.resetForTesting();

    window_context.push(0x4000, 0x4001);
    const ticket = acquire("requestPermission") orelse return error.PoolUnexpectedlyFull;
    window_context.pop();

    try testing.expectEqual(@as(window_context.Handle, 0x4000), slots[ticket.index].sender_window);
    try testing.expectEqual(@as(window_context.Handle, 0x4001), slots[ticket.index].sender_webview);

    abandon(ticket);
    try testing.expectEqual(@as(window_context.Handle, 0), slots[ticket.index].sender_window);
    try testing.expectEqual(@as(window_context.Handle, 0), slots[ticket.index].sender_webview);
}
