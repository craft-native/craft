//! Pushing an event to the page, from wherever the event happened.
//!
//! A reply answers a call the page made; an event is native talking first.
//! That difference decides everything about this file. There is no request id
//! to carry, so `ios_async`'s slot pool has nothing to hold — but the hard part
//! it solves is still here: a `CLLocationManager` delegate callback, a
//! `CMMotionManager` handler, a `SFSpeechRecognizer` result all arrive on
//! whatever queue the framework chose, and `evaluateJavaScript` is
//! main-thread-only.
//!
//! The desktop emits events by concatenating JavaScript by hand —
//! `bridge_iap.zig:362` builds `dispatchEvent(new CustomEvent('...', { detail:
//! { productId: '` and then appends a value with its own escaping. That works
//! until a value contains a quote. Here the detail is already JSON, so it is
//! inlined as an object literal and never escaped twice; the only thing
//! interpolated as a *name* comes from the `Channel` enum, which is a fixed
//! set of literals rather than anything a page or a device can influence.
//!
//! ## The event vocabulary is iOS's, not the desktop's
//!
//! This file was first written against `capabilities.Channel`, whose names are
//! all `craft:`-prefixed (`craft:location:update`) and whose own test enforces
//! that prefix. The iOS page contract is a different vocabulary: Swift's
//! `sendToWeb` dispatches `craftLocationUpdate`, `craftMotionUpdate`,
//! `craftSpeechResult` — camelCase, no colon. A `Channel` therefore cannot
//! *spell* the name an iOS page is listening for, and emitting the desktop
//! spelling would fire an event with no subscriber: a stream that looks
//! implemented and delivers nothing.
//!
//! So `Event` below is the iOS vocabulary, taken from the `sendToWeb` call
//! sites. Where a desktop channel means the same thing, `capabilityChannel`
//! maps to it, and emitting marks that channel live — so `craft.capabilities()`
//! still answers from the code that does the emitting rather than a
//! hand-maintained list. Where there is no desktop equivalent the mapping is
//! null, which is honest rather than approximate.

const std = @import("std");
const builtin = @import("builtin");
const capabilities = @import("capabilities.zig");
const compat_mutex = @import("compat_mutex.zig");

/// The events an iOS page subscribes to.
///
/// Every name here is copied from a `sendToWeb` call in
/// `packages/ios/templates/CraftApp.swift` — that is the contract, and a page
/// written against the Swift app must keep working when Zig serves the same
/// action. `eventName` is what lands in the `CustomEvent` constructor.
///
/// "Copied" was the whole of the guarantee until
/// `ios_conformance_test.zig`'s event scans landed. A wrong character here
/// costs nothing at compile time and produces a `CustomEvent` no page is
/// listening for: no rejected promise, no timeout, no log line — the stream
/// simply never starts, which from the page's side is what a device with
/// nothing to report looks like. That test now reads these arms and fails
/// the build for a name the spec does not dispatch, so the list is checked
/// against its source rather than trusted to have been transcribed once.
pub const Event = enum {
    location_update,
    location_error,
    motion_update,
    speech_start,
    speech_result,
    speech_error,
    speech_end,
    network_change,
    deep_link,
    push_token,
    notification_response,
    bluetooth_device,
    ar_plane,

    pub fn eventName(self: Event) []const u8 {
        return switch (self) {
            .location_update => "craftLocationUpdate",
            .location_error => "craftLocationError",
            .motion_update => "craftMotionUpdate",
            .speech_start => "craftSpeechStart",
            .speech_result => "craftSpeechResult",
            .speech_error => "craftSpeechError",
            .speech_end => "craftSpeechEnd",
            .network_change => "craftNetworkChange",
            .deep_link => "craftDeepLink",
            .push_token => "craftPushToken",
            .notification_response => "craftNotificationResponse",
            .bluetooth_device => "craftBluetoothDevice",
            .ar_plane => "craftARPlane",
        };
    }
};

// There is deliberately no mapping from an `Event` to a
// `capabilities.Channel`.
//
// An earlier version had one, and emitting `craftLocationUpdate` registered
// `craft:location:update` as live. That reads as a small convenience and is a
// false claim: `Liveness.live` means "something in this build took out a
// permit to emit on it", and nothing in an iOS build ever dispatches the
// `craft:`-prefixed name. A page reading `craft.capabilities()` would be told
// a channel is live that it cannot receive — the overclaiming this manifest
// exists to prevent, committed by the manifest's own plumbing.
//
// `unknown` is the honest answer for a desktop channel on iOS. It also removed
// an unsynchronised write: `registerEmitter` sets `live_channels[...]` and
// `emit` is explicitly callable from any thread.
//
// When the capabilities vocabulary grows names an iOS page actually
// subscribes to, this becomes a real mapping rather than an approximate one.

/// A queued event, owned until the main queue drains it.
const Pending = struct {
    /// The channel, not its name: an enum is a fixed vocabulary, and the
    /// formatter reads the literal from it rather than accepting a string that
    /// could carry a quote into a JS source position.
    event: Event = .location_update,
    /// The `detail` payload as JSON. Owned; freed after delivery.
    detail: ?[]u8 = null,
};

/// Events can burst — a location subscription at high accuracy fires several
/// times a second, and a page that has stopped listening still costs a hop.
/// Sixteen deep matches the async pool; beyond that the oldest queued event is
/// dropped in favour of the newest, which is the right trade for a stream
/// whose consumer wants current state rather than history.
const max_queued = 16;

var queue: [max_queued]Pending = @splat(.{});
var queue_head: usize = 0;
var queue_count: usize = 0;
var drain_scheduled: bool = false;
var queue_mutex: compat_mutex.Mutex = .{};

/// How many events were dropped because the queue was full.
///
/// Counted rather than logged per-drop: a saturated stream would otherwise
/// produce a log line per event and drown the thing being diagnosed. Read it
/// when a page reports missing updates.
var dropped: usize = 0;

pub fn droppedCount() usize {
    queue_mutex.lock();
    defer queue_mutex.unlock();
    return dropped;
}

const dispatch_function_t = *const fn (?*anyopaque) callconv(.c) void;
extern "c" fn dispatch_async_f(queue_ref: *anyopaque, context: ?*anyopaque, work: dispatch_function_t) void;
extern var _dispatch_main_q: anyopaque;

/// Emit `channel` with `detail_json` as the event's `detail`.
///
/// Safe to call from any thread. `detail_json` must be a complete JSON value —
/// an object literal is the convention — and is copied, because the caller is
/// typically a delegate callback whose buffer dies on return.
///
/// A full ring drops the *oldest* pending event (`queue[queue_head]`) rather
/// than refusing the new one, and coalesces main-queue hops so a burst of
/// events schedules at most one active `dispatch_async_f` drain.
pub fn emit(event: Event, detail_json: []const u8) void {
    if (!builtin.target.os.tag.isDarwin()) return;

    const allocator = std.heap.c_allocator;
    const copy = allocator.dupe(u8, detail_json) catch {
        // Nothing to deliver and nobody to tell — an event has no promise
        // waiting on it. Counted so a page reporting gaps has something to
        // point at.
        queue_mutex.lock();
        defer queue_mutex.unlock();
        dropped += 1;
        return;
    };

    var should_schedule = false;
    var evicted: ?[]u8 = null;
    {
        queue_mutex.lock();
        defer queue_mutex.unlock();

        if (queue_count == max_queued) {
            evicted = queue[queue_head].detail;
            queue[queue_head] = .{};
            queue_head = (queue_head + 1) % max_queued;
            queue_count -= 1;
            dropped += 1;
        }

        const tail = (queue_head + queue_count) % max_queued;
        queue[tail] = .{ .event = event, .detail = copy };
        queue_count += 1;

        if (!drain_scheduled) {
            drain_scheduled = true;
            should_schedule = true;
        }
    }

    if (evicted) |old| allocator.free(old);
    if (should_schedule) {
        dispatch_async_f(&_dispatch_main_q, null, drainOnMain);
    }
}

fn popNextLocked() ?Pending {
    if (queue_count == 0) {
        drain_scheduled = false;
        return null;
    }
    const item = queue[queue_head];
    queue[queue_head] = .{};
    queue_head = (queue_head + 1) % max_queued;
    queue_count -= 1;
    return item;
}

fn drainOnMain(_: ?*anyopaque) callconv(.c) void {
    const allocator = std.heap.c_allocator;

    while (true) {
        const item = blk: {
            queue_mutex.lock();
            defer queue_mutex.unlock();
            break :blk popNextLocked();
        } orelse return;

        const payload = item.detail orelse continue;
        defer allocator.free(payload);

        // The same native event reaches STX screens and a native app script even
        // when no WebView exists. The shim never repeats the page delivery below.
        const objc = @import("objc_runtime.zig").objc;
        if (objc.objc_getClass("CraftSwiftShim")) |shim| {
            _ = forwardNativeEventToShim(shim, allocator, item.event, payload) catch |err| blk: {
                std.log.warn("ios events: could not forward native {s}: {}", .{ item.event.eventName(), err });
                break :blk false;
            };
        }

        const js = formatEvent(allocator, item.event, payload) catch continue;
        defer allocator.free(js);

        const ios_dispatch = @import("ios_dispatch.zig");
        ios_dispatch.evalJS(js) catch |err| {
            std.log.warn("ios events: could not emit {s}: {}", .{ item.event.eventName(), err });
        };
    }
}

/// Optional host integration must not prevent the independent page delivery.
fn forwardNativeEventToShim(shim: @import("objc_runtime.zig").objc.id, allocator: std.mem.Allocator, event: Event, payload: []const u8) !bool {
    const objc = @import("objc_runtime.zig").objc;
    const selector = objc.sel_registerName("forwardNativeEvent:payload:") orelse return error.SelectorNotFound;
    const responds = objc.sel_registerName("respondsToSelector:") orelse return error.SelectorNotFound;
    const RespondsFn = *const fn (objc.id, objc.SEL, objc.SEL) callconv(.c) bool;
    const responds_fn: RespondsFn = @ptrCast(&objc.objc_msgSend);
    // Registering a selector does not establish that this host implements it.
    if (!responds_fn(shim, responds, selector)) return false;
    const name = try objc.createNSString(event.eventName(), allocator);
    const detail_json = try objc.createNSString(payload, allocator);
    const Fn = *const fn (objc.id, objc.SEL, objc.id, objc.id) callconv(.c) void;
    const send: Fn = @ptrCast(&objc.objc_msgSend);
    send(shim, selector, name, detail_json);
    return true;
}

/// The `dispatchEvent` call for one event.
///
/// The detail is inlined as a JSON literal, not as a quoted string: it is
/// already JSON, and wrapping it would make the page parse a string containing
/// an object. The `if (window.dispatchEvent)` guard mirrors the desktop's, for
/// a document torn down between the emit and the hop.
///
/// Split out from `deliverOnMain` so the exact bytes are testable without a
/// webview or a run loop.
fn formatEvent(
    allocator: std.mem.Allocator,
    event: Event,
    detail_json: []const u8,
) ![]u8 {
    return std.fmt.allocPrint(
        allocator,
        "if(window.dispatchEvent)window.dispatchEvent(new CustomEvent('{s}',{{detail:{s}}}));",
        .{ event.eventName(), detail_json },
    );
}

const testing = std.testing;

test "optional native event forwarding probes and invokes the actual class method" {
    if (!builtin.target.os.tag.isDarwin()) return error.SkipZigTest;
    const objc = @import("objc_runtime.zig").objc;
    const root = objc.objc_getClass("NSObject") orelse return error.ClassNotFound;
    try testing.expect(!try forwardNativeEventToShim(root, testing.allocator, .location_update, "{}"));

    const Probe = struct {
        var received_name = false;
        var received_payload = false;
        fn receive(_: objc.id, _: objc.SEL, name: objc.id, payload: objc.id) callconv(.c) void {
            received_name = if (objc.getNSStringUTF8(name)) |value| std.mem.eql(u8, std.mem.span(value), "craftLocationUpdate") else false;
            received_payload = if (objc.getNSStringUTF8(payload)) |value| std.mem.eql(u8, std.mem.span(value), "{\"value\":\"native\"}") else false;
        }
    };
    const host = objc.objc_allocateClassPair(root, "CraftOptionalEventForwardingTest", 0) orelse return error.ClassNotFound;
    const meta = objc.object_getClass(host) orelse return error.ClassNotFound;
    const selector = objc.sel_registerName("forwardNativeEvent:payload:") orelse return error.SelectorNotFound;
    try testing.expect(objc.class_addMethod(meta, selector, @ptrCast(&Probe.receive), "v@:@@"));
    objc.objc_registerClassPair(host);
    try testing.expect(try forwardNativeEventToShim(host, testing.allocator, .location_update, "{\"value\":\"native\"}"));
    try testing.expect(Probe.received_name);
    try testing.expect(Probe.received_payload);
}

test "an event inlines its detail as JSON, not as a quoted string" {
    // Quoting it would hand the page a string that happens to contain an
    // object, so `e.detail.latitude` would be undefined and the subscriber
    // would read it as a missing reading rather than a bug.
    const js = try formatEvent(testing.allocator, .location_update, "{\"latitude\":1.5}");
    defer testing.allocator.free(js);

    try testing.expectEqualStrings(
        "if(window.dispatchEvent)window.dispatchEvent(new CustomEvent('craftLocationUpdate',{detail:{\"latitude\":1.5}}));",
        js,
    );
}

test "every event name is one an iOS page actually subscribes to" {
    // The names come from Swift's sendToWeb call sites, NOT from
    // capabilities.Channel — whose names are all `craft:`-prefixed and which
    // therefore cannot spell any of these. Emitting the desktop spelling would
    // fire an event with no listener: a stream that looks implemented and
    // delivers nothing. This is the check that keeps the two vocabularies from
    // being confused again.
    try testing.expectEqualStrings("craftLocationUpdate", Event.location_update.eventName());
    try testing.expectEqualStrings("craftMotionUpdate", Event.motion_update.eventName());
    try testing.expectEqualStrings("craftSpeechResult", Event.speech_result.eventName());

    inline for (std.enums.values(Event)) |e| {
        // camelCase, no colon — the iOS convention.
        try testing.expect(std.mem.startsWith(u8, e.eventName(), "craft"));
        try testing.expect(std.mem.indexOfScalar(u8, e.eventName(), ':') == null);
    }
}

test "emitting claims nothing about the desktop channel vocabulary" {
    // The iOS names and the `craft:` names are different vocabularies. An
    // earlier version registered a desktop channel on emit, which made
    // craft.capabilities() report `craft:location:update` live on a platform
    // that never dispatches it. A manifest whose own plumbing overclaims is
    // worse than no manifest, so the mapping is gone — and this fails if it
    // comes back.
    try testing.expect(!@hasDecl(Event, "capabilityChannel"));
}

test "a full queue drops the oldest event and counts it" {
    // A stream's consumer wants current state. Refusing the newest reading to
    // preserve a stale one is the wrong trade, but a silent drop is worse than
    // a counted one.
    if (!builtin.target.os.tag.isDarwin()) return error.SkipZigTest;

    const before = droppedCount();

    queue_mutex.lock();
    queue_head = 0;
    queue_count = max_queued;
    // Mark drain_scheduled so emit() does not schedule a live main-queue drain during the test.
    drain_scheduled = true;
    for (&queue, 0..) |*slot, i| {
        slot.* = .{
            .event = if (i == 0) .location_error else .location_update,
            .detail = null,
        };
    }
    queue_mutex.unlock();

    emit(.speech_result, "{\"n\":1}");
    try testing.expectEqual(before + 1, droppedCount());

    queue_mutex.lock();
    defer queue_mutex.unlock();
    // FIFO ring: oldest entry (index 0, .location_error) was evicted and head advanced to 1.
    try testing.expectEqual(@as(usize, 1), queue_head);
    try testing.expectEqual(@as(usize, max_queued), queue_count);
    try testing.expectEqual(Event.location_update, queue[queue_head].event);
    try testing.expectEqual(Event.speech_result, queue[0].event);
    for (&queue) |*slot| {
        if (slot.detail) |owned| std.heap.c_allocator.free(owned);
        slot.* = .{};
    }
    queue_head = 0;
    queue_count = 0;
    drain_scheduled = false;
}
