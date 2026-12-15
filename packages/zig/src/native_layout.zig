//! Host-neutral layout primitives for the native renderer.
//!
//! This is the host-neutral layout core for the native renderer. It owns the
//! pure single-line main-axis flex rule that can be shared by every host while
//! leaving intrinsic measurement (especially text) to a platform callback.

const std = @import("std");

pub const Axis = enum {
    row,
    column,
};

/// Main-axis free-space distribution for the host-neutral tree layout.
/// Platform bridges use the same numeric rule through the flat ABI below.
pub const JustifyContent = enum {
    flex_start,
    center,
    flex_end,
    space_between,
    space_around,
    space_evenly,
};

/// Cross-axis alignment for a flex tree. The default stretch behavior keeps
/// children without an explicit cross size filling the available line.
pub const AlignItems = enum {
    flex_start,
    center,
    flex_end,
    stretch,
    baseline,
};

/// Cross-axis distribution between wrapped flex lines. The order is the
/// hosts' wire code (5 stretch, 6 space-evenly), which the layout-tree ABI
/// decodes by position, as craft_native_flex_line_distribution and the grid
/// read it by number.
pub const AlignContent = enum {
    flex_start,
    center,
    flex_end,
    space_between,
    space_around,
    stretch,
    space_evenly,
};

pub const Size = struct {
    width: f32,
    height: f32,
};

/// C-compatible output frame shared by the iOS and Android grid bridges.
/// Keep this extern: hosts allocate a flat array and the exported ABI writes
/// these four floats directly into it.
pub const Frame = extern struct {
    x: f32,
    y: f32,
    width: f32,
    height: f32,
};

pub const Style = struct {
    direction: Axis = .row,
    reverse: bool = false,
    wrap_reverse: bool = false,
    width: ?f32 = null,
    height: ?f32 = null,
    /// Host-measured natural dimensions. These are deliberately plain numbers
    /// so UIKit and Android can provide font/image metrics without leaking
    /// platform types into the shared layout core.
    intrinsic_width: ?f32 = null,
    intrinsic_height: ?f32 = null,
    /// Host-measured distance from the child's top edge to its text baseline.
    /// A missing value falls back to the child's bottom edge.
    baseline: ?f32 = null,
    aspect_ratio: ?f32 = null,
    flex_basis: ?f32 = null,
    flex_grow: f32 = 0,
    flex_shrink: f32 = 0,
    min_width: ?f32 = null,
    max_width: ?f32 = null,
    min_height: ?f32 = null,
    max_height: ?f32 = null,
    gap: f32 = 0,
    justify_content: JustifyContent = .flex_start,
    align_items: AlignItems = .stretch,
    align_self: ?AlignItems = null,
    flex_wrap: bool = false,
    align_content: AlignContent = .stretch,
    margin_top: f32 = 0,
    margin_right: f32 = 0,
    margin_bottom: f32 = 0,
    margin_left: f32 = 0,
    padding_top: f32 = 0,
    padding_right: f32 = 0,
    padding_bottom: f32 = 0,
    padding_left: f32 = 0,
    grid: bool = false,
    grid_columns: u32 = 1,
    row_gap: f32 = 0,
    column_gap: f32 = 0,
    /// Minimum height for generated grid rows. This is optional in the tree
    /// ABI and remains host-neutral because hosts resolve percentages before
    /// serializing the style.
    grid_auto_rows: ?f32 = null,
    /// Explicit equal row-track count. Null means derive rows from children.
    grid_rows: ?u32 = null,
};

pub const Node = struct {
    style: Style = .{},
    children: []const Node = &.{},
};

pub const LayoutError = error{
    FrameBufferTooSmall,
};

/// C-compatible input for the host bridge's one-line flex distribution.
/// `min` and `max` use a negative value to mean "unset".
pub const FlexItem = extern struct {
    basis: f32,
    grow: f32,
    shrink: f32,
    min: f32,
    max: f32,
    margin_start: f32,
    margin_end: f32,
};

/// C-compatible input for shared flex line formation. Cross-axis measurement
/// stays on the host; line breaks depend only on these main-axis values.
pub const FlexLineItem = extern struct {
    basis: f32,
    margin_start: f32,
    margin_end: f32,
};

/// C-compatible input for equal-track native grids. A negative or NaN
/// dimension means "use intrinsic"; `stretch` is 1 for the host's stretch
/// alignment and `alignment` is 0=start, 1=center, or 2=end.
pub const GridItem = extern struct {
    intrinsic_width: f32,
    intrinsic_height: f32,
    explicit_width: f32,
    explicit_height: f32,
    min_width: f32,
    max_width: f32,
    min_height: f32,
    max_height: f32,
    margin_left: f32,
    margin_right: f32,
    margin_top: f32,
    margin_bottom: f32,
    stretch: u32,
    alignment: u32,
};

/// Flat, C-compatible input for the host-neutral tree layout entry point.
///
/// Optional lengths use NaN as their unset value. Enum fields intentionally
/// use the same zero-based values as the public `Style` enums, except for
/// `align_self`: zero means `auto` and values one through five map to the
/// corresponding `AlignItems` value. Children are a contiguous preorder slice
/// described by `first_child` and `child_count`, so a host can build the tree
/// without allocating platform objects in the shared core.
pub const LayoutStyleInput = extern struct {
    direction: u32,
    width: f32,
    height: f32,
    intrinsic_width: f32,
    intrinsic_height: f32,
    baseline: f32,
    aspect_ratio: f32,
    flex_basis: f32,
    flex_grow: f32,
    flex_shrink: f32,
    min_width: f32,
    max_width: f32,
    min_height: f32,
    max_height: f32,
    gap: f32,
    justify_content: u32,
    align_items: u32,
    align_self: u32,
    flex_wrap: u32,
    align_content: u32,
    margin_top: f32,
    margin_right: f32,
    margin_bottom: f32,
    margin_left: f32,
    padding_top: f32,
    padding_right: f32,
    padding_bottom: f32,
    padding_left: f32,
    grid: u32,
    grid_columns: u32,
    row_gap: f32,
    column_gap: f32,
};

pub const LayoutNodeInput = extern struct {
    style: LayoutStyleInput,
    first_child: u32,
    child_count: u32,
};

/// Versioned tree input used when a host needs reverse main-axis placement.
/// The original LayoutNodeInput remains unchanged so older runtimes can keep
/// consuming the v1 export without interpreting a different stride.
pub const LayoutStyleInputV2 = extern struct {
    direction: u32,
    width: f32,
    height: f32,
    intrinsic_width: f32,
    intrinsic_height: f32,
    baseline: f32,
    aspect_ratio: f32,
    flex_basis: f32,
    flex_grow: f32,
    flex_shrink: f32,
    min_width: f32,
    max_width: f32,
    min_height: f32,
    max_height: f32,
    gap: f32,
    justify_content: u32,
    align_items: u32,
    align_self: u32,
    flex_wrap: u32,
    align_content: u32,
    margin_top: f32,
    margin_right: f32,
    margin_bottom: f32,
    margin_left: f32,
    padding_top: f32,
    padding_right: f32,
    padding_bottom: f32,
    padding_left: f32,
    grid: u32,
    grid_columns: u32,
    row_gap: f32,
    column_gap: f32,
    reverse: u32,
};

pub const LayoutNodeInputV2 = extern struct {
    style: LayoutStyleInputV2,
    first_child: u32,
    child_count: u32,
};

/// Versioned tree input that carries the resolved `grid-auto-rows` minimum.
/// Appending the field keeps the v1/v2/v3 layouts ABI-compatible for older
/// hosts while allowing a native tree to use the same auto-row rule on every
/// platform.
pub const LayoutStyleInputV4 = extern struct {
    direction: u32,
    width: f32,
    height: f32,
    intrinsic_width: f32,
    intrinsic_height: f32,
    baseline: f32,
    aspect_ratio: f32,
    flex_basis: f32,
    flex_grow: f32,
    flex_shrink: f32,
    min_width: f32,
    max_width: f32,
    min_height: f32,
    max_height: f32,
    gap: f32,
    justify_content: u32,
    align_items: u32,
    align_self: u32,
    flex_wrap: u32,
    align_content: u32,
    margin_top: f32,
    margin_right: f32,
    margin_bottom: f32,
    margin_left: f32,
    padding_top: f32,
    padding_right: f32,
    padding_bottom: f32,
    padding_left: f32,
    grid: u32,
    grid_columns: u32,
    row_gap: f32,
    column_gap: f32,
    reverse: u32,
    grid_auto_rows: f32,
};

pub const LayoutNodeInputV4 = extern struct {
    style: LayoutStyleInputV4,
    first_child: u32,
    child_count: u32,
};

/// v5 appends the resolved explicit grid-row count to the v4 payload.
pub const LayoutStyleInputV5 = extern struct {
    direction: u32,
    width: f32,
    height: f32,
    intrinsic_width: f32,
    intrinsic_height: f32,
    baseline: f32,
    aspect_ratio: f32,
    flex_basis: f32,
    flex_grow: f32,
    flex_shrink: f32,
    min_width: f32,
    max_width: f32,
    min_height: f32,
    max_height: f32,
    gap: f32,
    justify_content: u32,
    align_items: u32,
    align_self: u32,
    flex_wrap: u32,
    align_content: u32,
    margin_top: f32,
    margin_right: f32,
    margin_bottom: f32,
    margin_left: f32,
    padding_top: f32,
    padding_right: f32,
    padding_bottom: f32,
    padding_left: f32,
    grid: u32,
    grid_columns: u32,
    row_gap: f32,
    column_gap: f32,
    reverse: u32,
    grid_auto_rows: f32,
    grid_rows: u32,
};

pub const LayoutNodeInputV5 = extern struct {
    style: LayoutStyleInputV5,
    first_child: u32,
    child_count: u32,
};

const max_layout_nodes: usize = 65_536;

/// Resolve an entire native view tree using the same layout rules used by the
/// host-neutral tests. Hosts may keep their platform measurement pass, flatten
/// the measured tree into `LayoutNodeInput`, and then apply these absolute
/// frames to UIKit or Android views. A non-zero result means the host should
/// retain its compatibility fallback; no partial frame array is considered
/// valid.
pub export fn craft_native_layout_tree(
    viewport_width: f32,
    viewport_height: f32,
    nodes: [*]const LayoutNodeInput,
    node_count: usize,
    frames: [*]Frame,
    frame_count: usize,
) callconv(.c) c_int {
    if (node_count == 0 or node_count > max_layout_nodes or frame_count < node_count) return -1;

    const input = nodes[0..node_count];
    const visited = std.heap.page_allocator.alloc(bool, node_count) catch return -1;
    defer std.heap.page_allocator.free(visited);
    @memset(visited, false);
    if (!validateLayoutTree(input, 0, visited)) return -1;

    var tree = std.heap.page_allocator.alloc(Node, node_count) catch return -1;
    defer std.heap.page_allocator.free(tree);
    for (input, 0..) |item, index| {
        const first = @as(usize, @intCast(item.first_child));
        const count = @as(usize, @intCast(item.child_count));
        tree[index] = .{
            .style = layoutStyle(item.style),
            .children = tree[first .. first + count],
        };
    }

    const result = layout(
        tree[0],
        .{ .width = finiteNonNegative(viewport_width), .height = finiteNonNegative(viewport_height) },
        frames[0..frame_count],
    ) catch return -1;
    return if (result == node_count) 0 else -1;
}

/// Versioned tree layout entry point with reverse main-axis support. Keep the
/// v1 symbol above for runtimes built before the reverse flag existed.
pub export fn craft_native_layout_tree_v2(
    viewport_width: f32,
    viewport_height: f32,
    nodes: [*]const LayoutNodeInputV2,
    node_count: usize,
    frames: [*]Frame,
    frame_count: usize,
) callconv(.c) c_int {
    if (node_count == 0 or node_count > max_layout_nodes or frame_count < node_count) return -1;

    const input = nodes[0..node_count];
    const visited = std.heap.page_allocator.alloc(bool, node_count) catch return -1;
    defer std.heap.page_allocator.free(visited);
    @memset(visited, false);
    if (!validateLayoutTreeV2(input, 0, visited)) return -1;

    var tree = std.heap.page_allocator.alloc(Node, node_count) catch return -1;
    defer std.heap.page_allocator.free(tree);
    for (input, 0..) |item, index| {
        const first = @as(usize, @intCast(item.first_child));
        const count = @as(usize, @intCast(item.child_count));
        tree[index] = .{
            .style = layoutStyleV2(item.style),
            .children = tree[first .. first + count],
        };
    }

    const result = layout(
        tree[0],
        .{ .width = finiteNonNegative(viewport_width), .height = finiteNonNegative(viewport_height) },
        frames[0..frame_count],
    ) catch return -1;
    return if (result == node_count) 0 else -1;
}

/// v3 tree layout entry point. It reuses the v2 payload shape but gives the
/// trailing reverse field a second bit for wrap-reverse cross-axis placement;
/// v2 keeps treating any non-zero value as main-axis reverse.
pub export fn craft_native_layout_tree_v3(
    viewport_width: f32,
    viewport_height: f32,
    nodes: [*]const LayoutNodeInputV2,
    node_count: usize,
    frames: [*]Frame,
    frame_count: usize,
) callconv(.c) c_int {
    if (node_count == 0 or node_count > max_layout_nodes or frame_count < node_count) return -1;

    const input = nodes[0..node_count];
    const visited = std.heap.page_allocator.alloc(bool, node_count) catch return -1;
    defer std.heap.page_allocator.free(visited);
    @memset(visited, false);
    if (!validateLayoutTreeV2(input, 0, visited)) return -1;

    var tree = std.heap.page_allocator.alloc(Node, node_count) catch return -1;
    defer std.heap.page_allocator.free(tree);
    for (input, 0..) |item, index| {
        const first = @as(usize, @intCast(item.first_child));
        const count = @as(usize, @intCast(item.child_count));
        tree[index] = .{
            .style = layoutStyleV3(item.style),
            .children = tree[first .. first + count],
        };
    }

    const result = layout(
        tree[0],
        .{ .width = finiteNonNegative(viewport_width), .height = finiteNonNegative(viewport_height) },
        frames[0..frame_count],
    ) catch return -1;
    return if (result == node_count) 0 else -1;
}

/// v4 tree layout entry point. It preserves v3's reverse/wrap-reverse bits
/// and adds one resolved `grid-auto-rows` minimum per node.
pub export fn craft_native_layout_tree_v4(
    viewport_width: f32,
    viewport_height: f32,
    nodes: [*]const LayoutNodeInputV4,
    node_count: usize,
    frames: [*]Frame,
    frame_count: usize,
) callconv(.c) c_int {
    if (node_count == 0 or node_count > max_layout_nodes or frame_count < node_count) return -1;

    const input = nodes[0..node_count];
    const visited = std.heap.page_allocator.alloc(bool, node_count) catch return -1;
    defer std.heap.page_allocator.free(visited);
    @memset(visited, false);
    if (!validateLayoutTreeV4(input, 0, visited)) return -1;

    var tree = std.heap.page_allocator.alloc(Node, node_count) catch return -1;
    defer std.heap.page_allocator.free(tree);
    for (input, 0..) |item, index| {
        const first = @as(usize, @intCast(item.first_child));
        const count = @as(usize, @intCast(item.child_count));
        tree[index] = .{
            .style = layoutStyleV4(item.style),
            .children = tree[first .. first + count],
        };
    }

    const result = layout(
        tree[0],
        .{ .width = finiteNonNegative(viewport_width), .height = finiteNonNegative(viewport_height) },
        frames[0..frame_count],
    ) catch return -1;
    return if (result == node_count) 0 else -1;
}

/// v5 tree layout entry point. It preserves v4's auto-row and reverse fields,
/// adding an explicit equal-track row count for gridTemplateRows.
pub export fn craft_native_layout_tree_v5(
    viewport_width: f32,
    viewport_height: f32,
    nodes: [*]const LayoutNodeInputV5,
    node_count: usize,
    frames: [*]Frame,
    frame_count: usize,
) callconv(.c) c_int {
    if (node_count == 0 or node_count > max_layout_nodes or frame_count < node_count) return -1;

    const input = nodes[0..node_count];
    const visited = std.heap.page_allocator.alloc(bool, node_count) catch return -1;
    defer std.heap.page_allocator.free(visited);
    @memset(visited, false);
    if (!validateLayoutTreeV5(input, 0, visited)) return -1;

    var tree = std.heap.page_allocator.alloc(Node, node_count) catch return -1;
    defer std.heap.page_allocator.free(tree);
    for (input, 0..) |item, index| {
        const first = @as(usize, @intCast(item.first_child));
        const count = @as(usize, @intCast(item.child_count));
        tree[index] = .{
            .style = layoutStyleV5(item.style),
            .children = tree[first .. first + count],
        };
    }

    const result = layout(
        tree[0],
        .{ .width = finiteNonNegative(viewport_width), .height = finiteNonNegative(viewport_height) },
        frames[0..frame_count],
    ) catch return -1;
    return if (result == node_count) 0 else -1;
}

fn validateLayoutTree(input: []const LayoutNodeInput, index: usize, visited: []bool) bool {
    if (index >= input.len or visited[index]) return false;
    visited[index] = true;
    const item = input[index];
    const first = @as(usize, @intCast(item.first_child));
    const count = @as(usize, @intCast(item.child_count));
    if (first > input.len or count > input.len - first or (count > 0 and first <= index)) return false;
    for (first..first + count) |child| {
        if (!validateLayoutTree(input, child, visited)) return false;
    }
    return true;
}

fn validateLayoutTreeV2(input: []const LayoutNodeInputV2, index: usize, visited: []bool) bool {
    if (index >= input.len or visited[index]) return false;
    visited[index] = true;
    const item = input[index];
    const first = @as(usize, @intCast(item.first_child));
    const count = @as(usize, @intCast(item.child_count));
    if (first > input.len or count > input.len - first or (count > 0 and first <= index)) return false;
    for (first..first + count) |child| {
        if (!validateLayoutTreeV2(input, child, visited)) return false;
    }
    return true;
}

fn validateLayoutTreeV4(input: []const LayoutNodeInputV4, index: usize, visited: []bool) bool {
    if (index >= input.len or visited[index]) return false;
    visited[index] = true;
    const item = input[index];
    const first = @as(usize, @intCast(item.first_child));
    const count = @as(usize, @intCast(item.child_count));
    if (first > input.len or count > input.len - first or (count > 0 and first <= index)) return false;
    for (first..first + count) |child| {
        if (!validateLayoutTreeV4(input, child, visited)) return false;
    }
    return true;
}

fn validateLayoutTreeV5(input: []const LayoutNodeInputV5, index: usize, visited: []bool) bool {
    if (index >= input.len or visited[index]) return false;
    visited[index] = true;
    const item = input[index];
    const first = @as(usize, @intCast(item.first_child));
    const count = @as(usize, @intCast(item.child_count));
    if (first > input.len or count > input.len - first or (count > 0 and first <= index)) return false;
    for (first..first + count) |child| {
        if (!validateLayoutTreeV5(input, child, visited)) return false;
    }
    return true;
}

fn layoutStyle(input: LayoutStyleInput) Style {
    return .{
        .direction = if (input.direction == 1) .column else .row,
        .reverse = false,
        .width = optionalFinite(input.width),
        .height = optionalFinite(input.height),
        .intrinsic_width = optionalFinite(input.intrinsic_width),
        .intrinsic_height = optionalFinite(input.intrinsic_height),
        .baseline = optionalFinite(input.baseline),
        .aspect_ratio = optionalFinite(input.aspect_ratio),
        .flex_basis = optionalFinite(input.flex_basis),
        .flex_grow = finiteNonNegative(input.flex_grow),
        .flex_shrink = finiteNonNegative(input.flex_shrink),
        .min_width = optionalFinite(input.min_width),
        .max_width = optionalFinite(input.max_width),
        .min_height = optionalFinite(input.min_height),
        .max_height = optionalFinite(input.max_height),
        .gap = finiteNonNegative(input.gap),
        .justify_content = @fromBackingInt(@intCast(@min(input.justify_content, 5))),
        .align_items = @fromBackingInt(@intCast(@min(input.align_items, 4))),
        .align_self = if (input.align_self == 0) null else @fromBackingInt(@intCast(@min(input.align_self - 1, 4))),
        .flex_wrap = input.flex_wrap != 0,
        .align_content = @fromBackingInt(@intCast(@min(input.align_content, 6))),
        .margin_top = finiteNonNegative(input.margin_top),
        .margin_right = finiteNonNegative(input.margin_right),
        .margin_bottom = finiteNonNegative(input.margin_bottom),
        .margin_left = finiteNonNegative(input.margin_left),
        .padding_top = finiteNonNegative(input.padding_top),
        .padding_right = finiteNonNegative(input.padding_right),
        .padding_bottom = finiteNonNegative(input.padding_bottom),
        .padding_left = finiteNonNegative(input.padding_left),
        .grid = input.grid != 0,
        .grid_columns = @max(@as(u32, 1), input.grid_columns),
        .row_gap = finiteNonNegative(input.row_gap),
        .column_gap = finiteNonNegative(input.column_gap),
    };
}

fn layoutStyleV2(input: LayoutStyleInputV2) Style {
    return .{
        .direction = if (input.direction == 1) .column else .row,
        .reverse = input.reverse != 0,
        .width = optionalFinite(input.width),
        .height = optionalFinite(input.height),
        .intrinsic_width = optionalFinite(input.intrinsic_width),
        .intrinsic_height = optionalFinite(input.intrinsic_height),
        .baseline = optionalFinite(input.baseline),
        .aspect_ratio = optionalFinite(input.aspect_ratio),
        .flex_basis = optionalFinite(input.flex_basis),
        .flex_grow = finiteNonNegative(input.flex_grow),
        .flex_shrink = finiteNonNegative(input.flex_shrink),
        .min_width = optionalFinite(input.min_width),
        .max_width = optionalFinite(input.max_width),
        .min_height = optionalFinite(input.min_height),
        .max_height = optionalFinite(input.max_height),
        .gap = finiteNonNegative(input.gap),
        .justify_content = @fromBackingInt(@intCast(@min(input.justify_content, 5))),
        .align_items = @fromBackingInt(@intCast(@min(input.align_items, 4))),
        .align_self = if (input.align_self == 0) null else @fromBackingInt(@intCast(@min(input.align_self - 1, 4))),
        .flex_wrap = input.flex_wrap != 0,
        .align_content = @fromBackingInt(@intCast(@min(input.align_content, 6))),
        .margin_top = finiteNonNegative(input.margin_top),
        .margin_right = finiteNonNegative(input.margin_right),
        .margin_bottom = finiteNonNegative(input.margin_bottom),
        .margin_left = finiteNonNegative(input.margin_left),
        .padding_top = finiteNonNegative(input.padding_top),
        .padding_right = finiteNonNegative(input.padding_right),
        .padding_bottom = finiteNonNegative(input.padding_bottom),
        .padding_left = finiteNonNegative(input.padding_left),
        .grid = input.grid != 0,
        .grid_columns = @max(@as(u32, 1), input.grid_columns),
        .row_gap = finiteNonNegative(input.row_gap),
        .column_gap = finiteNonNegative(input.column_gap),
    };
}

fn layoutStyleV3(input: LayoutStyleInputV2) Style {
    var style = layoutStyleV2(input);
    style.reverse = (input.reverse & 1) != 0;
    style.wrap_reverse = (input.reverse & 2) != 0;
    return style;
}

fn layoutStyleV4(input: LayoutStyleInputV4) Style {
    return .{
        .direction = if (input.direction == 1) .column else .row,
        .reverse = (input.reverse & 1) != 0,
        .wrap_reverse = (input.reverse & 2) != 0,
        .width = optionalFinite(input.width),
        .height = optionalFinite(input.height),
        .intrinsic_width = optionalFinite(input.intrinsic_width),
        .intrinsic_height = optionalFinite(input.intrinsic_height),
        .baseline = optionalFinite(input.baseline),
        .aspect_ratio = optionalFinite(input.aspect_ratio),
        .flex_basis = optionalFinite(input.flex_basis),
        .flex_grow = finiteNonNegative(input.flex_grow),
        .flex_shrink = finiteNonNegative(input.flex_shrink),
        .min_width = optionalFinite(input.min_width),
        .max_width = optionalFinite(input.max_width),
        .min_height = optionalFinite(input.min_height),
        .max_height = optionalFinite(input.max_height),
        .gap = finiteNonNegative(input.gap),
        .justify_content = @fromBackingInt(@intCast(@min(input.justify_content, 5))),
        .align_items = @fromBackingInt(@intCast(@min(input.align_items, 4))),
        .align_self = if (input.align_self == 0) null else @fromBackingInt(@intCast(@min(input.align_self - 1, 4))),
        .flex_wrap = input.flex_wrap != 0,
        .align_content = @fromBackingInt(@intCast(@min(input.align_content, 6))),
        .margin_top = finiteNonNegative(input.margin_top),
        .margin_right = finiteNonNegative(input.margin_right),
        .margin_bottom = finiteNonNegative(input.margin_bottom),
        .margin_left = finiteNonNegative(input.margin_left),
        .padding_top = finiteNonNegative(input.padding_top),
        .padding_right = finiteNonNegative(input.padding_right),
        .padding_bottom = finiteNonNegative(input.padding_bottom),
        .padding_left = finiteNonNegative(input.padding_left),
        .grid = input.grid != 0,
        .grid_columns = @max(@as(u32, 1), input.grid_columns),
        .row_gap = finiteNonNegative(input.row_gap),
        .column_gap = finiteNonNegative(input.column_gap),
        .grid_auto_rows = optionalFinite(input.grid_auto_rows),
    };
}

fn layoutStyleV5(input: LayoutStyleInputV5) Style {
    return .{
        .direction = if (input.direction == 1) .column else .row,
        .reverse = (input.reverse & 1) != 0,
        .wrap_reverse = (input.reverse & 2) != 0,
        .width = optionalFinite(input.width),
        .height = optionalFinite(input.height),
        .intrinsic_width = optionalFinite(input.intrinsic_width),
        .intrinsic_height = optionalFinite(input.intrinsic_height),
        .baseline = optionalFinite(input.baseline),
        .aspect_ratio = optionalFinite(input.aspect_ratio),
        .flex_basis = optionalFinite(input.flex_basis),
        .flex_grow = finiteNonNegative(input.flex_grow),
        .flex_shrink = finiteNonNegative(input.flex_shrink),
        .min_width = optionalFinite(input.min_width),
        .max_width = optionalFinite(input.max_width),
        .min_height = optionalFinite(input.min_height),
        .max_height = optionalFinite(input.max_height),
        .gap = finiteNonNegative(input.gap),
        .justify_content = @fromBackingInt(@intCast(@min(input.justify_content, 5))),
        .align_items = @fromBackingInt(@intCast(@min(input.align_items, 4))),
        .align_self = if (input.align_self == 0) null else @fromBackingInt(@intCast(@min(input.align_self - 1, 4))),
        .flex_wrap = input.flex_wrap != 0,
        .align_content = @fromBackingInt(@intCast(@min(input.align_content, 6))),
        .margin_top = finiteNonNegative(input.margin_top),
        .margin_right = finiteNonNegative(input.margin_right),
        .margin_bottom = finiteNonNegative(input.margin_bottom),
        .margin_left = finiteNonNegative(input.margin_left),
        .padding_top = finiteNonNegative(input.padding_top),
        .padding_right = finiteNonNegative(input.padding_right),
        .padding_bottom = finiteNonNegative(input.padding_bottom),
        .padding_left = finiteNonNegative(input.padding_left),
        .grid = input.grid != 0,
        .grid_columns = @max(@as(u32, 1), input.grid_columns),
        .row_gap = finiteNonNegative(input.row_gap),
        .column_gap = finiteNonNegative(input.column_gap),
        .grid_auto_rows = optionalFinite(input.grid_auto_rows),
        .grid_rows = if (input.grid_rows == 0) null else input.grid_rows,
    };
}

fn optionalFinite(value: f32) ?f32 {
    return if (std.math.isFinite(value)) value else null;
}

/// Resolve an equal-track grid in content coordinates for native hosts.
pub export fn craft_native_grid(
    available_width: f32,
    available_height: f32,
    columns: u32,
    column_gap: f32,
    row_gap: f32,
    items: [*]const GridItem,
    item_count: usize,
    frames: [*]Frame,
) callconv(.c) c_int {
    return craftNativeGridWithAutoRows(available_width, available_height, columns, column_gap, row_gap, 0, std.math.nan(f32), items, item_count, frames);
}

/// Resolve equal-track grid frames while distributing leftover block-axis
/// space between the generated rows. The original symbol remains available
/// for older hosts and is equivalent to `align_content = 0`.
pub export fn craft_native_grid_aligned(
    available_width: f32,
    available_height: f32,
    columns: u32,
    column_gap: f32,
    row_gap: f32,
    align_content: u32,
    items: [*]const GridItem,
    item_count: usize,
    frames: [*]Frame,
) callconv(.c) c_int {
    return craftNativeGridWithAutoRows(available_width, available_height, columns, column_gap, row_gap, align_content, std.math.nan(f32), items, item_count, frames);
}

/// Resolve an equal-track grid with a host-provided `grid-auto-rows` minimum.
/// The separate symbol keeps the original ABI intact for runtimes that do not
/// ship this optional argument yet.
pub export fn craft_native_grid_auto_rows(
    available_width: f32,
    available_height: f32,
    columns: u32,
    column_gap: f32,
    row_gap: f32,
    auto_row_height: f32,
    items: [*]const GridItem,
    item_count: usize,
    frames: [*]Frame,
) callconv(.c) c_int {
    return craftNativeGridWithAutoRows(available_width, available_height, columns, column_gap, row_gap, 0, auto_row_height, items, item_count, frames);
}

/// Auto-row variant of `craft_native_grid_aligned`.
pub export fn craft_native_grid_auto_rows_aligned(
    available_width: f32,
    available_height: f32,
    columns: u32,
    column_gap: f32,
    row_gap: f32,
    align_content: u32,
    auto_row_height: f32,
    items: [*]const GridItem,
    item_count: usize,
    frames: [*]Frame,
) callconv(.c) c_int {
    return craftNativeGridWithAutoRows(available_width, available_height, columns, column_gap, row_gap, align_content, auto_row_height, items, item_count, frames);
}

fn craftNativeGridWithAutoRows(
    available_width: f32,
    available_height: f32,
    columns: u32,
    column_gap: f32,
    row_gap: f32,
    align_content: u32,
    auto_row_height: f32,
    items: [*]const GridItem,
    item_count: usize,
    frames: [*]Frame,
) c_int {
    if (item_count == 0) return 0;
    const column_count = @max(@as(usize, 1), @as(usize, @intCast(columns)));
    const width = finiteNonNegative(available_width);
    const height = finiteNonNegative(available_height);
    const safe_column_gap = finiteNonNegative(column_gap);
    const safe_row_gap = finiteNonNegative(row_gap);
    const safe_auto_row_height = finiteNonNegative(auto_row_height);
    const cell_width = @max(0, width - safe_column_gap * @as(f32, @floatFromInt(column_count - 1))) /
        @as(f32, @floatFromInt(column_count));

    const row_count = (item_count + column_count - 1) / column_count;
    var total_rows: f32 = 0;
    for (0..row_count) |row| {
        total_rows += gridItemRowHeight(items, item_count, column_count, row, safe_auto_row_height);
    }
    const gap_total = safe_row_gap * @as(f32, @floatFromInt(if (row_count > 1) row_count - 1 else 0));
    const free_rows = @max(0, height - total_rows - gap_total);
    var row_leading: f32 = 0;
    var row_between = safe_row_gap;
    var row_extra: f32 = 0;
    switch (align_content) {
        1 => row_leading = free_rows / 2,
        2 => row_leading = free_rows,
        3 => {
            if (row_count > 1) row_between += free_rows / @as(f32, @floatFromInt(row_count - 1));
        },
        4 => {
            row_leading = free_rows / @as(f32, @floatFromInt(row_count * 2));
            row_between += free_rows / @as(f32, @floatFromInt(row_count));
        },
        6 => {
            row_leading = free_rows / @as(f32, @floatFromInt(row_count + 1));
            row_between += free_rows / @as(f32, @floatFromInt(row_count + 1));
        },
        5 => row_extra = free_rows / @as(f32, @floatFromInt(row_count)),
        else => {},
    }
    var row_y = row_leading;
    for (0..row_count) |row| {
        const row_height = gridItemRowHeight(items, item_count, column_count, row, safe_auto_row_height) + row_extra;
        const start = row * column_count;
        const end = @min(item_count, start + column_count);
        for (items[start..end], start..) |item, index| {
            const column = index % column_count;
            const available_item_width = @max(0, cell_width - finiteNonNegative(item.margin_left) - finiteNonNegative(item.margin_right));
            const requested_width = optionalDimension(item.explicit_width, item.intrinsic_width);
            const item_width = clampBounds(@min(available_item_width, if (item.stretch == 1 and isUnset(item.explicit_width)) available_item_width else requested_width), item.min_width, item.max_width);
            const available_item_height = @max(0, row_height - finiteNonNegative(item.margin_top) - finiteNonNegative(item.margin_bottom));
            const requested_height = optionalDimension(item.explicit_height, item.intrinsic_height);
            const item_height = clampBounds(@min(available_item_height, if (item.stretch == 1 and isUnset(item.explicit_height)) available_item_height else requested_height), item.min_height, item.max_height);
            const horizontal_space = @max(0, available_item_width - item_width);
            const vertical_space = @max(0, available_item_height - item_height);
            const align_x = if (item.alignment == 1) horizontal_space / 2 else if (item.alignment == 2) horizontal_space else 0;
            const align_y = if (item.alignment == 1) vertical_space / 2 else if (item.alignment == 2) vertical_space else 0;
            frames[index] = .{
                .x = @as(f32, @floatFromInt(column)) * (cell_width + safe_column_gap) + finiteNonNegative(item.margin_left) + align_x,
                .y = row_y + finiteNonNegative(item.margin_top) + align_y,
                .width = item_width,
                .height = item_height,
            };
        }
        row_y += row_height + row_between;
    }
    return 0;
}

fn gridItemRowHeight(items: [*]const GridItem, item_count: usize, column_count: usize, row: usize, auto_row_height: f32) f32 {
    var row_height: f32 = 0;
    const start = row * column_count;
    const end = @min(item_count, start + column_count);
    for (items[start..end]) |item| {
        const intrinsic = optionalDimension(item.explicit_height, item.intrinsic_height);
        row_height = @max(row_height, auto_row_height, clampBounds(intrinsic, item.min_height, item.max_height) + finiteNonNegative(item.margin_top) + finiteNonNegative(item.margin_bottom));
    }
    return row_height;
}

/// Distribute one flex line in content coordinates for native hosts.
/// Margins and gaps consume space; free space follows grow or shrink*basis.
/// Bounds are solved as a water-fill rather than clamped after one pass: when
/// an item reaches min/max, the remaining free space is redistributed to the
/// still-flexible items. Return 0 for success.
pub export fn craft_native_flex_row(
    available: f32,
    gap: f32,
    items: [*]const FlexItem,
    item_count: usize,
    widths: [*]f32,
    positions: [*]f32,
) callconv(.c) c_int {
    return craftNativeFlexRow(available, gap, 0, items, item_count, widths, positions);
}

/// Resolve one flex item's cross-axis offset. `alignment` is 0=start,
/// 1=center, 2=end, or 3=baseline. For baseline, `available` is the line's
/// baseline, `size` is the child's measured baseline, and `margin_start` is
/// the child's leading margin. Margins are part of the available cross-axis
/// space.
/// Keeping this calculation in the shared core prevents host-specific drift
/// when a child is larger than its flex line.
pub export fn craft_native_cross_axis_position(
    available: f32,
    size: f32,
    margin_start: f32,
    margin_end: f32,
    alignment: u32,
) callconv(.c) f32 {
    const safe_available = finiteNonNegative(available);
    const safe_size = finiteNonNegative(size);
    const safe_margin_start = finiteNonNegative(margin_start);
    const safe_margin_end = finiteNonNegative(margin_end);
    return switch (alignment) {
        1 => safe_margin_start + (safe_available - safe_margin_start - safe_margin_end - safe_size) / 2,
        2 => safe_available - safe_margin_end - safe_size,
        3 => @max(safe_margin_start, safe_available - safe_size),
        else => safe_margin_start,
    };
}

/// Form wrapped flex lines. `wrap` is 0 for one line or non-zero to break
/// before an item that would exceed `available`; the return value is the line
/// count, and `line_ids` receives one zero-based line id per item.
pub export fn craft_native_flex_line_breaks(
    available: f32,
    gap: f32,
    wrap: u32,
    items: [*]const FlexLineItem,
    item_count: usize,
    line_ids: [*]i32,
) callconv(.c) c_int {
    if (item_count == 0) return 0;
    const safe_available = finiteNonNegative(available);
    const safe_gap = finiteNonNegative(gap);
    var line_id: i32 = 0;
    var used: f32 = 0;
    for (items[0..item_count], 0..) |item, index| {
        const item_size = finiteNonNegative(item.basis) + finiteNonNegative(item.margin_start) + finiteNonNegative(item.margin_end);
        if (wrap != 0 and index > 0 and used + safe_gap + item_size > safe_available) {
            line_id += 1;
            used = item_size;
        } else {
            used = if (index == 0) item_size else used + safe_gap + item_size;
        }
        line_ids[index] = line_id;
    }
    return line_id + 1;
}

/// Distribute wrapped flex lines in the cross axis. `alignment` is 0=start,
/// 1=center, 2=end, 3=space-between, 4=space-around, 5=stretch, or
/// 6=space-evenly.
pub export fn craft_native_flex_line_distribution(
    available: f32,
    gap: f32,
    alignment: u32,
    line_crosses: [*]const f32,
    line_count: usize,
    offsets: [*]f32,
    sizes: [*]f32,
) callconv(.c) c_int {
    if (line_count == 0) return 0;
    const safe_available = finiteNonNegative(available);
    const safe_gap = finiteNonNegative(gap);
    var total: f32 = 0;
    for (line_crosses[0..line_count]) |line_cross| total += finiteNonNegative(line_cross);
    total += safe_gap * @as(f32, @floatFromInt(line_count - 1));
    const free = @max(0, safe_available - total);
    var leading: f32 = 0;
    var between = safe_gap;
    switch (alignment) {
        1 => leading = free / 2,
        2 => leading = free,
        3 => {
            if (line_count > 1) between = safe_gap + free / @as(f32, @floatFromInt(line_count - 1));
        },
        4 => {
            leading = free / @as(f32, @floatFromInt(line_count * 2));
            between = safe_gap + free / @as(f32, @floatFromInt(line_count));
        },
        5 => {
            const extra = free / @as(f32, @floatFromInt(line_count));
            for (line_crosses[0..line_count], 0..) |line_cross, index| sizes[index] = finiteNonNegative(line_cross) + extra;
        },
        6 => {
            leading = free / @as(f32, @floatFromInt(line_count + 1));
            between = safe_gap + free / @as(f32, @floatFromInt(line_count + 1));
        },
        else => {},
    }
    if (alignment != 5) {
        for (line_crosses[0..line_count], 0..) |line_cross, index| sizes[index] = finiteNonNegative(line_cross);
    }
    var offset = leading;
    for (0..line_count) |index| {
        offsets[index] = offset;
        offset += sizes[index];
        if (index + 1 < line_count) offset += between;
    }
    return 0;
}

/// ABI v2 flex row distribution. `justify` is 0=start, 1=center, 2=end,
/// 3=space-between, 4=space-around, or 5=space-evenly. The original export
/// remains available for older hosts and keeps start justification.
pub export fn craft_native_flex_row_justified(
    available: f32,
    gap: f32,
    justify: u32,
    items: [*]const FlexItem,
    item_count: usize,
    widths: [*]f32,
    positions: [*]f32,
) callconv(.c) c_int {
    return craftNativeFlexRow(available, gap, justify, items, item_count, widths, positions);
}

fn craftNativeFlexRow(
    available: f32,
    gap: f32,
    justify: u32,
    items: [*]const FlexItem,
    item_count: usize,
    widths: [*]f32,
    positions: [*]f32,
) c_int {
    if (item_count == 0) return 0;

    const safe_available = finiteNonNegative(available);
    const safe_gap = finiteNonNegative(gap);
    var basis_total = safe_gap * @as(f32, @floatFromInt(item_count - 1));
    var grow_total: f32 = 0;
    var shrink_total: f32 = 0;
    for (items[0..item_count]) |item| {
        const basis = finiteNonNegative(item.basis);
        basis_total += basis + finiteNonNegative(item.margin_start) + finiteNonNegative(item.margin_end);
        grow_total += positiveGrow(item.grow);
        shrink_total += positiveShrink(item.shrink) * basis;
    }

    const free = safe_available - basis_total;
    const mode: FlexMode = if (free > 0 and grow_total > 0)
        .grow
    else if (free < 0 and shrink_total > 0)
        .shrink
    else
        .none;
    const lambda = flexLambda(items[0..item_count], safe_available, safe_gap, mode);
    var used = safe_gap * @as(f32, @floatFromInt(item_count - 1));
    for (items[0..item_count], 0..) |item, index| {
        const basis = finiteNonNegative(item.basis);
        const width = clampBounds(flexRawSize(item, basis, lambda, mode), item.min, item.max);
        used += width + finiteNonNegative(item.margin_start) + finiteNonNegative(item.margin_end);
        widths[index] = width;
    }

    const remaining = @max(0, safe_available - used);
    var leading_space: f32 = 0;
    var between_space: f32 = 0;
    switch (justify) {
        1 => leading_space = remaining / 2,
        2 => leading_space = remaining,
        3 => {
            if (item_count > 1) between_space = remaining / @as(f32, @floatFromInt(item_count - 1));
        },
        4 => {
            leading_space = remaining / @as(f32, @floatFromInt(item_count * 2));
            between_space = remaining / @as(f32, @floatFromInt(item_count));
        },
        5 => {
            leading_space = remaining / @as(f32, @floatFromInt(item_count + 1));
            between_space = leading_space;
        },
        else => {},
    }

    var offset = leading_space;
    for (items[0..item_count], 0..) |item, index| {
        const leading = finiteNonNegative(item.margin_start);
        const trailing = finiteNonNegative(item.margin_end);
        positions[index] = offset + leading;
        offset += leading + widths[index] + trailing;
        if (index + 1 < item_count) offset += safe_gap + between_space;
    }
    return 0;
}

const FlexMode = enum { none, grow, shrink };

fn flexRawSize(item: FlexItem, basis: f32, lambda: f32, mode: FlexMode) f32 {
    return switch (mode) {
        .grow => basis + lambda * positiveGrow(item.grow),
        .shrink => basis - lambda * positiveShrink(item.shrink) * basis,
        .none => basis,
    };
}

fn flexUsed(items: []const FlexItem, gap: f32, lambda: f32, mode: FlexMode) f32 {
    var used = gap * @as(f32, @floatFromInt(if (items.len > 1) items.len - 1 else 0));
    for (items) |item| {
        const basis = finiteNonNegative(item.basis);
        used += clampBounds(flexRawSize(item, basis, lambda, mode), item.min, item.max);
        used += finiteNonNegative(item.margin_start) + finiteNonNegative(item.margin_end);
    }
    return used;
}

/// Find the scalar that fills (or, when bounds make that impossible, gets as
/// close as possible to) the available line. This is equivalent to freezing
/// bounded flex items one at a time, but does not allocate scratch buffers and
/// therefore remains safe across the C ABI.
fn flexLambda(items: []const FlexItem, available: f32, gap: f32, mode: FlexMode) f32 {
    if (mode == .none) return 0;
    var low: f32 = 0;
    var high: f32 = if (mode == .shrink) 1 else 1;
    if (mode == .grow) {
        var attempts: u8 = 0;
        while (flexUsed(items, gap, high, mode) < available and attempts < 31) : (attempts += 1) {
            high *= 2;
        }
    }
    for (0..32) |_| {
        const mid = (low + high) / 2;
        if ((mode == .grow and flexUsed(items, gap, mid, mode) < available) or
            (mode == .shrink and flexUsed(items, gap, mid, mode) > available))
            low = mid
        else
            high = mid;
    }
    return (low + high) / 2;
}

/// Computes a tree's absolute frames without importing any platform type.
///
/// The root uses its explicit size when present and otherwise the viewport.
/// A child consumes `flex_basis`, then its explicit main-axis size, then zero.
/// Positive remaining space is distributed by `flex_grow`; negative remaining
/// space is removed by `flex_shrink * basis`. Both results honor the child's
/// margins and min/max bounds. A grid parent uses equal columns and max-content
/// row tracks from explicit child heights; `row_gap` and `column_gap` are
/// independent.
/// Text and other intrinsic measurements are intentionally absent: a host
/// callback can provide those bases without leaking UIKit or Android concepts.
pub fn layout(root: Node, viewport: Size, frames: []Frame) LayoutError!usize {
    if (frames.len == 0) return error.FrameBufferTooSmall;
    return layoutNode(root, viewport, 0, 0, 0, frames);
}

fn layoutNode(
    node: Node,
    available: Size,
    x: f32,
    y: f32,
    frame_index: usize,
    frames: []Frame,
) LayoutError!usize {
    if (frame_index >= frames.len) return error.FrameBufferTooSmall;

    const width = if (frame_index == 0)
        finiteNonNegative(node.style.width orelse available.width)
    else
        finiteNonNegative(available.width);
    const height = if (frame_index == 0)
        finiteNonNegative(node.style.height orelse available.height)
    else
        finiteNonNegative(available.height);
    frames[frame_index] = .{ .x = x, .y = y, .width = width, .height = height };

    if (node.children.len == 0) return frame_index + 1;
    const padding_left = finiteNonNegative(node.style.padding_left);
    const padding_right = finiteNonNegative(node.style.padding_right);
    const padding_top = finiteNonNegative(node.style.padding_top);
    const padding_bottom = finiteNonNegative(node.style.padding_bottom);
    const content_width = @max(0, width - padding_left - padding_right);
    const content_height = @max(0, height - padding_top - padding_bottom);
    const content_x = x + padding_left;
    const content_y = y + padding_top;
    if (node.style.grid) return layoutGrid(node, content_width, content_height, content_x, content_y, frame_index, frames);

    const main_size = if (node.style.direction == .row) content_width else content_height;
    const main_gap = flexAxisGap(node.style, node.style.direction);
    const gap_count = if (node.children.len > 1) node.children.len - 1 else 0;
    const gap_total = main_gap * @as(f32, @floatFromInt(gap_count));
    if (node.style.flex_wrap) return layoutWrapped(node, content_width, content_height, content_x, content_y, frame_index, frames);
    const flex = resolveFlex(node.children, node.style.direction, main_size, gap_total);
    const line_baseline = baselineForChildren(node.children, node.style.direction, content_width, content_height, content_height, node.style.align_items);
    var used_main: f32 = gap_total;
    for (node.children) |child| {
        used_main += flex.size(child, childMainBasis(child, node.style.direction)) + mainMargins(child, node.style.direction);
    }
    const free_main = @max(0, main_size - used_main);
    var leading_space: f32 = 0;
    var between_space: f32 = main_gap;
    switch (node.style.justify_content) {
        .center => leading_space = free_main / 2,
        .flex_end => leading_space = free_main,
        .space_between => {
            if (gap_count > 0) between_space += free_main / @as(f32, @floatFromInt(gap_count));
        },
        .space_around => {
            leading_space = free_main / @as(f32, @floatFromInt(node.children.len * 2));
            between_space += free_main / @as(f32, @floatFromInt(node.children.len));
        },
        .space_evenly => {
            leading_space = free_main / @as(f32, @floatFromInt(node.children.len + 1));
            between_space += leading_space;
        },
        .flex_start => {},
    }
    var next_index = frame_index + 1;
    var main_offset: f32 = leading_space;
    for (node.children, 0..) |child, index| {
        const basis = childMainBasis(child, node.style.direction);
        const child_main = flex.size(child, basis);
        const child_cross = childCrossSize(child, node.style.direction, content_width, content_height, node.style.align_items);
        const child_cross_offset = crossOffset(
            child,
            node.style.direction,
            child_cross,
            content_width,
            content_height,
            node.style.align_items,
            line_baseline,
        );
        const leading_margin = mainFlowStartMargin(child, node.style.direction, node.style.reverse);
        const child_size = if (node.style.direction == .row)
            Size{ .width = child_main, .height = child_cross }
        else
            Size{ .width = child_cross, .height = child_main };
        const main_position = if (node.style.reverse)
            main_size - main_offset - leading_margin - child_main
        else
            main_offset + leading_margin;
        const child_x = if (node.style.direction == .row) content_x + main_position else content_x + child_cross_offset;
        const child_y = if (node.style.direction == .row) content_y + child_cross_offset else content_y + main_position;
        next_index = try layoutNode(child, child_size, child_x, child_y, next_index, frames);
        main_offset += mainMargins(child, node.style.direction) + child_main + if (index + 1 < node.children.len) between_space else 0;
    }
    return next_index;
}

fn layoutWrapped(
    node: Node,
    width: f32,
    height: f32,
    x: f32,
    y: f32,
    frame_index: usize,
    frames: []Frame,
) LayoutError!usize {
    const direction = node.style.direction;
    const main_size = if (direction == .row) width else height;
    const cross_size = if (direction == .row) height else width;
    const main_gap = flexAxisGap(node.style, direction);
    const cross_gap = crossAxisGap(node.style, direction);
    var line_count: usize = 0;
    var cross_total: f32 = 0;
    var start: usize = 0;
    while (start < node.children.len) {
        const end = wrappedLineEnd(node.children, start, direction, main_size, main_gap);
        cross_total += wrappedLineCross(node.children[start..end], direction);
        if (line_count > 0) cross_total += cross_gap;
        line_count += 1;
        start = end;
    }
    const free_cross = @max(0, cross_size - cross_total);
    var line_extra: f32 = 0;
    var cross_offset: f32 = 0;
    var cross_between = cross_gap;
    switch (node.style.align_content) {
        .center => cross_offset = free_cross / 2,
        .flex_end => cross_offset = free_cross,
        .space_between => {
            if (line_count > 1) cross_between += free_cross / @as(f32, @floatFromInt(line_count - 1));
        },
        .space_around => {
            cross_offset = free_cross / @as(f32, @floatFromInt(line_count * 2));
            cross_between += free_cross / @as(f32, @floatFromInt(line_count));
        },
        .space_evenly => {
            cross_offset = free_cross / @as(f32, @floatFromInt(line_count + 1));
            cross_between += free_cross / @as(f32, @floatFromInt(line_count + 1));
        },
        .stretch => line_extra = free_cross / @as(f32, @floatFromInt(line_count)),
        .flex_start => {},
    }
    var next_index = frame_index + 1;
    start = 0;
    while (start < node.children.len) {
        const end = wrappedLineEnd(node.children, start, direction, main_size, main_gap);
        const children = node.children[start..end];
        const line_cross = wrappedLineCross(children, direction) + line_extra;
        const flex = resolveFlex(children, direction, main_size, main_gap * @as(f32, @floatFromInt(if (children.len > 1) children.len - 1 else 0)));
        var used_main: f32 = main_gap * @as(f32, @floatFromInt(if (children.len > 1) children.len - 1 else 0));
        for (children) |child| used_main += flex.size(child, childMainBasis(child, direction)) + mainMargins(child, direction);
        const free_main = @max(0, main_size - used_main);
        var leading_space: f32 = 0;
        var between_space: f32 = main_gap;
        distributeJustify(node.style.justify_content, free_main, children.len, &leading_space, &between_space);
        const line_baseline = baselineForChildren(children, direction, width, height, line_cross, node.style.align_items);
        var main_offset = leading_space;
        for (children, 0..) |child, index| {
            const basis = childMainBasis(child, direction);
            const child_main = flex.size(child, basis);
            const child_cross = if (direction == .row)
                childCrossSize(child, direction, width, line_cross, node.style.align_items)
            else
                childCrossSize(child, direction, line_cross, height, node.style.align_items);
            const child_cross_offset = if (direction == .row)
                crossOffset(child, direction, child_cross, width, line_cross, node.style.align_items, line_baseline)
            else
                crossOffset(child, direction, child_cross, line_cross, height, node.style.align_items, null);
            const leading_margin = mainFlowStartMargin(child, direction, node.style.reverse);
            const child_size = if (direction == .row)
                Size{ .width = child_main, .height = child_cross }
            else
                Size{ .width = child_cross, .height = child_main };
            const main_position = if (node.style.reverse)
                main_size - main_offset - leading_margin - child_main
            else
                main_offset + leading_margin;
            const cross_position = if (node.style.wrap_reverse)
                cross_size - cross_offset - child_cross - child_cross_offset
            else
                cross_offset + child_cross_offset;
            const child_x = if (direction == .row) x + main_position else x + cross_position;
            const child_y = if (direction == .row) y + cross_position else y + main_position;
            next_index = try layoutNode(child, child_size, child_x, child_y, next_index, frames);
            main_offset += mainMargins(child, direction) + child_main;
            if (index + 1 < children.len) main_offset += between_space;
        }
        cross_offset += line_cross + cross_between;
        start = end;
    }
    return next_index;
}

fn wrappedLineEnd(children: []const Node, start: usize, direction: Axis, available: f32, gap: f32) usize {
    var end = start;
    var used: f32 = 0;
    while (end < children.len) : (end += 1) {
        const child = children[end];
        const item = childMainBasis(child, direction) + mainMargins(child, direction);
        const candidate = if (end == start) item else used + gap + item;
        if (end > start and candidate > available) break;
        used = candidate;
    }
    return if (end == start) start + 1 else end;
}

fn wrappedLineCross(children: []const Node, direction: Axis) f32 {
    var cross: f32 = 0;
    for (children) |child| {
        const size = if (direction == .row)
            child.style.height orelse child.style.intrinsic_height
        else
            child.style.width orelse child.style.intrinsic_width;
        const margins = if (direction == .row) verticalMargins(child) else horizontalMargins(child);
        cross = @max(cross, (size orelse 0) + margins);
    }
    return cross;
}

fn distributeJustify(justify: JustifyContent, free: f32, item_count: usize, leading: *f32, between: *f32) void {
    switch (justify) {
        .center => leading.* = free / 2,
        .flex_end => leading.* = free,
        .space_between => {
            if (item_count > 1) between.* += free / @as(f32, @floatFromInt(item_count - 1));
        },
        .space_around => {
            leading.* = free / @as(f32, @floatFromInt(item_count * 2));
            between.* += free / @as(f32, @floatFromInt(item_count));
        },
        .space_evenly => {
            leading.* = free / @as(f32, @floatFromInt(item_count + 1));
            between.* += leading.*;
        },
        .flex_start => {},
    }
}

const NodeFlexMode = enum { none, grow, shrink };

const NodeFlexResolution = struct {
    mode: NodeFlexMode,
    lambda: f32,
    direction: Axis,

    fn size(self: NodeFlexResolution, child: Node, basis: f32) f32 {
        const raw = switch (self.mode) {
            .grow => basis + self.lambda * positiveGrow(child.style.flex_grow),
            .shrink => basis - self.lambda * positiveShrink(child.style.flex_shrink) * basis,
            .none => basis,
        };
        return clampMain(child, self.direction, raw);
    }
};

fn nodeFlexUsed(children: []const Node, direction: Axis, gap: f32, lambda: f32, mode: NodeFlexMode) f32 {
    var used = gap * @as(f32, @floatFromInt(if (children.len > 1) children.len - 1 else 0));
    for (children) |child| {
        const basis = childMainBasis(child, direction);
        const raw = switch (mode) {
            .grow => basis + lambda * positiveGrow(child.style.flex_grow),
            .shrink => basis - lambda * positiveShrink(child.style.flex_shrink) * basis,
            .none => basis,
        };
        used += clampMain(child, direction, raw) + mainMargins(child, direction);
    }
    return used;
}

fn resolveFlex(children: []const Node, direction: Axis, available: f32, gap: f32) NodeFlexResolution {
    var basis_total = gap * @as(f32, @floatFromInt(if (children.len > 1) children.len - 1 else 0));
    var grow_total: f32 = 0;
    var shrink_total: f32 = 0;
    for (children) |child| {
        const basis = childMainBasis(child, direction);
        basis_total += basis + mainMargins(child, direction);
        grow_total += positiveGrow(child.style.flex_grow);
        shrink_total += positiveShrink(child.style.flex_shrink) * basis;
    }
    const free = available - basis_total;
    const mode: NodeFlexMode = if (free > 0 and grow_total > 0)
        .grow
    else if (free < 0 and shrink_total > 0)
        .shrink
    else
        .none;
    if (mode == .none) return .{ .mode = .none, .lambda = 0, .direction = direction };

    var low: f32 = 0;
    var high: f32 = if (mode == .shrink) 1 else 1;
    if (mode == .grow) {
        var attempts: u8 = 0;
        while (nodeFlexUsed(children, direction, gap, high, mode) < available and attempts < 31) : (attempts += 1) {
            high *= 2;
        }
    }
    for (0..32) |_| {
        const mid = (low + high) / 2;
        if ((mode == .grow and nodeFlexUsed(children, direction, gap, mid, mode) < available) or
            (mode == .shrink and nodeFlexUsed(children, direction, gap, mid, mode) > available))
            low = mid
        else
            high = mid;
    }
    return .{ .mode = mode, .lambda = (low + high) / 2, .direction = direction };
}

fn layoutGrid(
    node: Node,
    width: f32,
    height: f32,
    x: f32,
    y: f32,
    frame_index: usize,
    frames: []Frame,
) LayoutError!usize {
    const columns = @max(@as(u32, 1), node.style.grid_columns);
    const column_count: usize = @intCast(columns);
    const column_gap = axisGap(node.style.column_gap, node.style.gap);
    const row_gap = axisGap(node.style.row_gap, node.style.gap);
    const available_width = @max(0, width - column_gap * @as(f32, @floatFromInt(column_count - 1)));
    const cell_width = available_width / @as(f32, @floatFromInt(column_count));
    const natural_rows = if (node.children.len == 0) 0 else (node.children.len + column_count - 1) / column_count;
    const row_count = @max(natural_rows, @as(usize, @intCast(node.style.grid_rows orelse 0)));
    const row_heights = std.heap.page_allocator.alloc(f32, row_count) catch return error.FrameBufferTooSmall;
    defer std.heap.page_allocator.free(row_heights);
    for (0..row_count) |row| {
        var track = gridRowHeight(node, row, column_count);
        if (node.style.grid_rows != null) {
            const gap_count = if (row_count > 1) row_count - 1 else 0;
            const gaps = row_gap * @as(f32, @floatFromInt(gap_count));
            const equal = @max(0, (height - gaps) / @as(f32, @floatFromInt(@max(row_count, 1))));
            track = @max(track, equal);
        }
        row_heights[row] = track;
    }
    var next_index = frame_index + 1;
    var row_y = y;
    for (node.children, 0..) |child, index| {
        const row = index / column_count;
        const column = index % column_count;
        const row_height = row_heights[row];
        const child_available_width = @max(0, cell_width - horizontalMargins(child));
        const ratio_width = if (validAspectRatio(child.style.aspect_ratio)) |ratio|
            if (child.style.width == null and child.style.height != null) child.style.height.? * ratio else null
        else
            null;
        const child_width = clampMain(child, .row, @min(child_available_width, child.style.width orelse ratio_width orelse child.style.intrinsic_width orelse child_available_width));
        const available_height = @max(0, row_height - verticalMargins(child));
        const alignment = effectiveAlignment(child, node.style.align_items);
        const ratio_height = if (validAspectRatio(child.style.aspect_ratio)) |ratio|
            if (child.style.height == null and child.style.width != null) child.style.width.? / ratio else null
        else
            null;
        const requested_height = child.style.height orelse ratio_height orelse child.style.intrinsic_height orelse child.style.flex_basis;
        const child_height = if (requested_height == null and alignment == .stretch)
            available_height
        else
            clamp(@min(available_height, requested_height orelse 0), child.style.min_height, child.style.max_height);
        const vertical_space = @max(0, available_height - child_height);
        const vertical_offset = switch (alignment) {
            .center => vertical_space / 2,
            .flex_end => vertical_space,
            else => 0,
        };
        const child_x = x + @as(f32, @floatFromInt(column)) * (cell_width + column_gap) + child.style.margin_left;
        const child_y = row_y + child.style.margin_top + vertical_offset;
        next_index = try layoutNode(child, .{ .width = child_width, .height = child_height }, child_x, child_y, next_index, frames);
        if (column + 1 == column_count or index + 1 == node.children.len) {
            row_y += row_height + row_gap;
        }
    }
    return next_index;
}

fn gridRowHeight(node: Node, row: usize, column_count: usize) f32 {
    const start = row * column_count;
    const end = @min(node.children.len, start + column_count);
    var height: f32 = 0;
    for (node.children[start..end]) |child| {
        const ratio_height = if (validAspectRatio(child.style.aspect_ratio)) |ratio|
            if (child.style.height == null and child.style.width != null) child.style.width.? / ratio else null
        else
            null;
        const child_height = child.style.height orelse ratio_height orelse child.style.intrinsic_height orelse child.style.flex_basis orelse 0;
        height = @max(height, clamp(child_height, child.style.min_height, child.style.max_height) + verticalMargins(child));
    }
    return @max(height, finiteNonNegative(node.style.grid_auto_rows orelse 0));
}

fn childMainBasis(node: Node, parent_direction: Axis) f32 {
    const explicit = if (parent_direction == .row) node.style.width else node.style.height;
    const ratio_size = if (validAspectRatio(node.style.aspect_ratio)) |ratio|
        if (parent_direction == .row and explicit == null and node.style.height != null)
            node.style.height.? * ratio
        else if (parent_direction == .column and explicit == null and node.style.width != null)
            node.style.width.? / ratio
        else
            null
    else
        null;
    const intrinsic = if (parent_direction == .row) node.style.intrinsic_width else node.style.intrinsic_height;
    return clampMain(node, parent_direction, node.style.flex_basis orelse explicit orelse ratio_size orelse intrinsic orelse 0);
}

fn childCrossSize(node: Node, parent_direction: Axis, parent_width: f32, parent_height: f32, parent_alignment: AlignItems) f32 {
    if (parent_direction == .row) {
        const available = @max(0, parent_height - verticalMargins(node));
        const ratio_size = if (validAspectRatio(node.style.aspect_ratio)) |ratio|
            if (node.style.height == null and node.style.width != null) node.style.width.? / ratio else null
        else
            null;
        return clampCross(node, parent_direction, node.style.height orelse ratio_size orelse node.style.intrinsic_height orelse if (effectiveAlignment(node, parent_alignment) == .stretch) available else 0);
    }
    const available = @max(0, parent_width - horizontalMargins(node));
    const ratio_size = if (validAspectRatio(node.style.aspect_ratio)) |ratio|
        if (node.style.width == null and node.style.height != null) node.style.height.? * ratio else null
    else
        null;
    return clampCross(node, parent_direction, node.style.width orelse ratio_size orelse node.style.intrinsic_width orelse if (effectiveAlignment(node, parent_alignment) == .stretch) available else 0);
}

fn validAspectRatio(ratio: ?f32) ?f32 {
    if (ratio) |value| {
        if (std.math.isFinite(value) and value > 0) return value;
    }
    return null;
}

fn effectiveAlignment(node: Node, parent_alignment: AlignItems) AlignItems {
    return node.style.align_self orelse parent_alignment;
}

fn crossOffset(
    node: Node,
    parent_direction: Axis,
    child_cross: f32,
    parent_width: f32,
    parent_height: f32,
    parent_alignment: AlignItems,
    line_baseline: ?f32,
) f32 {
    const available = if (parent_direction == .row) parent_height else parent_width;
    const margin_start = crossLeadingMargin(node, parent_direction);
    const margin_end = if (parent_direction == .row) node.style.margin_bottom else node.style.margin_right;
    const free = @max(0, available - margin_start - margin_end - child_cross);
    return switch (effectiveAlignment(node, parent_alignment)) {
        .center => margin_start + free / 2,
        .flex_end => available - margin_end - child_cross,
        .baseline => if (parent_direction == .row)
            @max(margin_start, (line_baseline orelse child_cross) - (node.style.baseline orelse child_cross))
        else
            margin_start,
        else => margin_start,
    };
}

fn baselineForChildren(
    children: []const Node,
    direction: Axis,
    parent_width: f32,
    parent_height: f32,
    line_cross: f32,
    parent_alignment: AlignItems,
) ?f32 {
    if (direction != .row) return null;
    var result: ?f32 = null;
    for (children) |child| {
        if (effectiveAlignment(child, parent_alignment) != .baseline) continue;
        const child_cross = childCrossSize(child, direction, parent_width, parent_height, parent_alignment);
        const measured = child.style.baseline orelse child_cross;
        const candidate = child.style.margin_top + @min(line_cross, measured);
        result = if (result) |current| @max(current, candidate) else candidate;
    }
    return result;
}

fn mainLeadingMargin(node: Node, direction: Axis) f32 {
    return if (direction == .row) node.style.margin_left else node.style.margin_top;
}

fn mainTrailingMargin(node: Node, direction: Axis) f32 {
    return if (direction == .row) node.style.margin_right else node.style.margin_bottom;
}

fn mainFlowStartMargin(node: Node, direction: Axis, reverse: bool) f32 {
    return if (reverse) mainTrailingMargin(node, direction) else mainLeadingMargin(node, direction);
}

fn crossLeadingMargin(node: Node, direction: Axis) f32 {
    return if (direction == .row) node.style.margin_top else node.style.margin_left;
}

fn mainMargins(node: Node, direction: Axis) f32 {
    return if (direction == .row)
        node.style.margin_left + node.style.margin_right
    else
        node.style.margin_top + node.style.margin_bottom;
}

fn horizontalMargins(node: Node) f32 {
    return node.style.margin_left + node.style.margin_right;
}

fn verticalMargins(node: Node) f32 {
    return node.style.margin_top + node.style.margin_bottom;
}

fn positiveGrow(value: f32) f32 {
    return @max(0, value);
}

fn positiveShrink(value: f32) f32 {
    return @max(0, value);
}

fn clampMain(node: Node, direction: Axis, value: f32) f32 {
    return if (direction == .row)
        clamp(value, node.style.min_width, node.style.max_width)
    else
        clamp(value, node.style.min_height, node.style.max_height);
}

fn clampCross(node: Node, direction: Axis, value: f32) f32 {
    return if (direction == .row)
        clamp(value, node.style.min_height, node.style.max_height)
    else
        clamp(value, node.style.min_width, node.style.max_width);
}

fn clamp(value: f32, lower: ?f32, upper: ?f32) f32 {
    var result = finiteNonNegative(value);
    if (lower) |minimum| {
        if (std.math.isFinite(minimum) and minimum >= 0) result = @max(result, minimum);
    }
    if (upper) |maximum| {
        if (std.math.isFinite(maximum) and maximum >= 0) result = @min(result, maximum);
    }
    return result;
}

fn finiteNonNegative(value: f32) f32 {
    return if (!std.math.isFinite(value) or value < 0) 0 else value;
}

/// `gap` is the shorthand fallback for an axis-specific gap. The flat ABI
/// uses zero for an omitted row/column value, so a positive axis value wins
/// while an unset value continues to inherit the shorthand.
fn axisGap(explicit: f32, shorthand: f32) f32 {
    const value = finiteNonNegative(explicit);
    return if (value > 0) value else finiteNonNegative(shorthand);
}

fn flexAxisGap(style: Style, direction: Axis) f32 {
    return if (direction == .row)
        axisGap(style.column_gap, style.gap)
    else
        axisGap(style.row_gap, style.gap);
}

fn crossAxisGap(style: Style, direction: Axis) f32 {
    return if (direction == .row)
        axisGap(style.row_gap, style.gap)
    else
        axisGap(style.column_gap, style.gap);
}

fn emptyLayoutStyleInput() LayoutStyleInput {
    const unset = std.math.nan(f32);
    return .{
        .direction = 0,
        .width = unset,
        .height = unset,
        .intrinsic_width = unset,
        .intrinsic_height = unset,
        .baseline = unset,
        .aspect_ratio = unset,
        .flex_basis = unset,
        .flex_grow = 0,
        .flex_shrink = 0,
        .min_width = unset,
        .max_width = unset,
        .min_height = unset,
        .max_height = unset,
        .gap = 0,
        .justify_content = 0,
        .align_items = 3,
        .align_self = 0,
        .flex_wrap = 0,
        .align_content = 5,
        .margin_top = 0,
        .margin_right = 0,
        .margin_bottom = 0,
        .margin_left = 0,
        .padding_top = 0,
        .padding_right = 0,
        .padding_bottom = 0,
        .padding_left = 0,
        .grid = 0,
        .grid_columns = 1,
        .row_gap = 0,
        .column_gap = 0,
    };
}

fn emptyLayoutStyleInputV2() LayoutStyleInputV2 {
    const unset = std.math.nan(f32);
    return .{
        .direction = 0,
        .width = unset,
        .height = unset,
        .intrinsic_width = unset,
        .intrinsic_height = unset,
        .baseline = unset,
        .aspect_ratio = unset,
        .flex_basis = unset,
        .flex_grow = 0,
        .flex_shrink = 0,
        .min_width = unset,
        .max_width = unset,
        .min_height = unset,
        .max_height = unset,
        .gap = 0,
        .justify_content = 0,
        .align_items = 3,
        .align_self = 0,
        .flex_wrap = 0,
        .align_content = 5,
        .margin_top = 0,
        .margin_right = 0,
        .margin_bottom = 0,
        .margin_left = 0,
        .padding_top = 0,
        .padding_right = 0,
        .padding_bottom = 0,
        .padding_left = 0,
        .grid = 0,
        .grid_columns = 1,
        .row_gap = 0,
        .column_gap = 0,
        .reverse = 0,
    };
}

fn emptyLayoutStyleInputV4() LayoutStyleInputV4 {
    const unset = std.math.nan(f32);
    return .{
        .direction = 0,
        .width = unset,
        .height = unset,
        .intrinsic_width = unset,
        .intrinsic_height = unset,
        .baseline = unset,
        .aspect_ratio = unset,
        .flex_basis = unset,
        .flex_grow = 0,
        .flex_shrink = 0,
        .min_width = unset,
        .max_width = unset,
        .min_height = unset,
        .max_height = unset,
        .gap = 0,
        .justify_content = 0,
        .align_items = 3,
        .align_self = 0,
        .flex_wrap = 0,
        .align_content = 5,
        .margin_top = 0,
        .margin_right = 0,
        .margin_bottom = 0,
        .margin_left = 0,
        .padding_top = 0,
        .padding_right = 0,
        .padding_bottom = 0,
        .padding_left = 0,
        .grid = 0,
        .grid_columns = 1,
        .row_gap = 0,
        .column_gap = 0,
        .reverse = 0,
        .grid_auto_rows = unset,
    };
}

fn emptyLayoutStyleInputV5() LayoutStyleInputV5 {
    const unset = std.math.nan(f32);
    return .{
        .direction = 0,
        .width = unset,
        .height = unset,
        .intrinsic_width = unset,
        .intrinsic_height = unset,
        .baseline = unset,
        .aspect_ratio = unset,
        .flex_basis = unset,
        .flex_grow = 0,
        .flex_shrink = 0,
        .min_width = unset,
        .max_width = unset,
        .min_height = unset,
        .max_height = unset,
        .gap = 0,
        .justify_content = 0,
        .align_items = 3,
        .align_self = 0,
        .flex_wrap = 0,
        .align_content = 5,
        .margin_top = 0,
        .margin_right = 0,
        .margin_bottom = 0,
        .margin_left = 0,
        .padding_top = 0,
        .padding_right = 0,
        .padding_bottom = 0,
        .padding_left = 0,
        .grid = 0,
        .grid_columns = 1,
        .row_gap = 0,
        .column_gap = 0,
        .reverse = 0,
        .grid_auto_rows = unset,
        .grid_rows = 0,
    };
}

fn clampBounds(value: f32, lower: f32, upper: f32) f32 {
    var result = finiteNonNegative(value);
    if (std.math.isFinite(lower) and lower >= 0) result = @max(result, lower);
    if (std.math.isFinite(upper) and upper >= 0) result = @min(result, upper);
    return result;
}

fn isUnset(value: f32) bool {
    return std.math.isNan(value) or value < 0;
}

fn optionalDimension(explicit: f32, intrinsic: f32) f32 {
    return finiteNonNegative(if (isUnset(explicit)) intrinsic else explicit);
}

test "exports the host-neutral tree layout contract" {
    var root_style = emptyLayoutStyleInput();
    root_style.width = 100;
    root_style.height = 40;
    root_style.padding_left = 8;
    root_style.padding_top = 4;
    root_style.gap = 5;
    root_style.justify_content = 1;

    var child_style = emptyLayoutStyleInput();
    child_style.intrinsic_width = 20;
    child_style.intrinsic_height = 10;

    const nodes = [_]LayoutNodeInput{
        .{ .style = root_style, .first_child = 1, .child_count = 1 },
        .{ .style = child_style, .first_child = 0, .child_count = 0 },
    };
    var frames: [2]Frame = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_layout_tree(100, 40, &nodes, nodes.len, &frames, frames.len));
    try std.testing.expectEqual(@as(f32, 100), frames[0].width);
    try std.testing.expectEqual(@as(f32, 40), frames[0].height);
    try std.testing.expectEqual(@as(f32, 44), frames[1].x);
    try std.testing.expectEqual(@as(f32, 4), frames[1].y);
    try std.testing.expectEqual(@as(f32, 20), frames[1].width);
    try std.testing.expectEqual(@as(f32, 10), frames[1].height);
}

test "v4 tree layout applies a resolved grid auto-row minimum" {
    var root_style = emptyLayoutStyleInputV4();
    root_style.width = 100;
    root_style.height = 100;
    root_style.grid = 1;
    root_style.grid_columns = 2;
    root_style.grid_auto_rows = 20;

    var first_style = emptyLayoutStyleInputV4();
    first_style.intrinsic_width = 10;
    first_style.intrinsic_height = 5;
    var second_style = emptyLayoutStyleInputV4();
    second_style.intrinsic_width = 10;
    second_style.intrinsic_height = 7;
    var third_style = emptyLayoutStyleInputV4();
    third_style.intrinsic_width = 10;
    third_style.intrinsic_height = 4;

    const nodes = [_]LayoutNodeInputV4{
        .{ .style = root_style, .first_child = 1, .child_count = 3 },
        .{ .style = first_style, .first_child = 0, .child_count = 0 },
        .{ .style = second_style, .first_child = 0, .child_count = 0 },
        .{ .style = third_style, .first_child = 0, .child_count = 0 },
    };
    var frames: [4]Frame = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_layout_tree_v4(100, 100, &nodes, nodes.len, &frames, frames.len));
    try std.testing.expectEqual(@as(f32, 0), frames[1].y);
    try std.testing.expectEqual(@as(f32, 0), frames[2].y);
    try std.testing.expectEqual(@as(f32, 20), frames[3].y);
}

test "v4 tree layout carries auto rows through nested grids" {
    var root_style = emptyLayoutStyleInputV4();
    root_style.width = 100;
    root_style.height = 100;

    var grid_style = emptyLayoutStyleInputV4();
    grid_style.width = 100;
    grid_style.height = 100;
    grid_style.grid = 1;
    grid_style.grid_columns = 2;
    grid_style.grid_auto_rows = 18;

    var first_style = emptyLayoutStyleInputV4();
    first_style.intrinsic_width = 10;
    first_style.intrinsic_height = 4;
    var second_style = emptyLayoutStyleInputV4();
    second_style.intrinsic_width = 10;
    second_style.intrinsic_height = 6;
    var third_style = emptyLayoutStyleInputV4();
    third_style.intrinsic_width = 10;
    third_style.intrinsic_height = 5;

    const nodes = [_]LayoutNodeInputV4{
        .{ .style = root_style, .first_child = 1, .child_count = 1 },
        .{ .style = grid_style, .first_child = 2, .child_count = 3 },
        .{ .style = first_style, .first_child = 0, .child_count = 0 },
        .{ .style = second_style, .first_child = 0, .child_count = 0 },
        .{ .style = third_style, .first_child = 0, .child_count = 0 },
    };
    var frames: [5]Frame = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_layout_tree_v4(100, 100, &nodes, nodes.len, &frames, frames.len));
    try std.testing.expectEqual(@as(f32, 0), frames[1].x);
    try std.testing.expectEqual(@as(f32, 0), frames[2].y);
    try std.testing.expectEqual(@as(f32, 0), frames[3].y);
    try std.testing.expectEqual(@as(f32, 18), frames[4].y);
}

test "v5 tree layout carries explicit equal grid rows through the shared ABI" {
    var root_style = emptyLayoutStyleInputV5();
    root_style.width = 100;
    root_style.height = 100;
    root_style.grid = 1;
    root_style.grid_columns = 2;
    root_style.row_gap = 4;
    root_style.grid_rows = 2;

    var first_style = emptyLayoutStyleInputV5();
    first_style.intrinsic_width = 10;
    first_style.intrinsic_height = 6;
    var second_style = emptyLayoutStyleInputV5();
    second_style.intrinsic_width = 10;
    second_style.intrinsic_height = 7;
    var third_style = emptyLayoutStyleInputV5();
    third_style.intrinsic_width = 10;
    third_style.intrinsic_height = 5;

    const nodes = [_]LayoutNodeInputV5{
        .{ .style = root_style, .first_child = 1, .child_count = 3 },
        .{ .style = first_style, .first_child = 0, .child_count = 0 },
        .{ .style = second_style, .first_child = 0, .child_count = 0 },
        .{ .style = third_style, .first_child = 0, .child_count = 0 },
    };
    var frames: [4]Frame = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_layout_tree_v5(100, 100, &nodes, nodes.len, &frames, frames.len));
    try std.testing.expectEqual(@as(f32, 0), frames[1].y);
    try std.testing.expectEqual(@as(f32, 0), frames[2].y);
    try std.testing.expectEqual(@as(f32, 52), frames[3].y);
}

test "lays out nested flat trees with absolute descendant frames" {
    var root_style = emptyLayoutStyleInput();
    root_style.width = 200;
    root_style.height = 100;
    root_style.padding_left = 10;
    root_style.padding_top = 5;
    root_style.gap = 10;

    var column_style = emptyLayoutStyleInput();
    column_style.direction = 1;
    column_style.width = 80;
    column_style.height = 60;
    column_style.padding_left = 4;
    column_style.padding_top = 3;
    column_style.gap = 2;

    var first_style = emptyLayoutStyleInput();
    first_style.intrinsic_width = 20;
    first_style.intrinsic_height = 10;
    var second_style = emptyLayoutStyleInput();
    second_style.intrinsic_width = 30;
    second_style.intrinsic_height = 15;

    const nodes = [_]LayoutNodeInput{
        .{ .style = root_style, .first_child = 1, .child_count = 1 },
        .{ .style = column_style, .first_child = 2, .child_count = 2 },
        .{ .style = first_style, .first_child = 0, .child_count = 0 },
        .{ .style = second_style, .first_child = 0, .child_count = 0 },
    };
    var frames: [4]Frame = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_layout_tree(200, 100, &nodes, nodes.len, &frames, frames.len));
    try std.testing.expectEqual(@as(f32, 200), frames[0].width);
    try std.testing.expectEqual(@as(f32, 100), frames[0].height);
    try std.testing.expectEqual(@as(f32, 10), frames[1].x);
    try std.testing.expectEqual(@as(f32, 5), frames[1].y);
    try std.testing.expectEqual(@as(f32, 80), frames[1].width);
    try std.testing.expectEqual(@as(f32, 60), frames[1].height);
    try std.testing.expectEqual(@as(f32, 14), frames[2].x);
    try std.testing.expectEqual(@as(f32, 8), frames[2].y);
    try std.testing.expectEqual(@as(f32, 20), frames[2].width);
    try std.testing.expectEqual(@as(f32, 10), frames[2].height);
    try std.testing.expectEqual(@as(f32, 14), frames[3].x);
    try std.testing.expectEqual(@as(f32, 20), frames[3].y);
    try std.testing.expectEqual(@as(f32, 30), frames[3].width);
    try std.testing.expectEqual(@as(f32, 15), frames[3].height);
}

test "v2 tree layout mirrors reverse main-axis children" {
    var root_style = emptyLayoutStyleInputV2();
    root_style.width = 100;
    root_style.height = 40;
    root_style.gap = 5;
    root_style.reverse = 1;

    var first_style = emptyLayoutStyleInputV2();
    first_style.intrinsic_width = 20;
    first_style.intrinsic_height = 10;
    var second_style = emptyLayoutStyleInputV2();
    second_style.intrinsic_width = 10;
    second_style.intrinsic_height = 12;

    const nodes = [_]LayoutNodeInputV2{
        .{ .style = root_style, .first_child = 1, .child_count = 2 },
        .{ .style = first_style, .first_child = 0, .child_count = 0 },
        .{ .style = second_style, .first_child = 0, .child_count = 0 },
    };
    var frames: [3]Frame = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_layout_tree_v2(100, 40, &nodes, nodes.len, &frames, frames.len));
    try std.testing.expectEqual(@as(f32, 80), frames[1].x);
    try std.testing.expectEqual(@as(f32, 65), frames[2].x);
    try std.testing.expectEqual(@as(f32, 20), frames[1].width);
    try std.testing.expectEqual(@as(f32, 10), frames[2].width);
}

test "v3 tree layout mirrors wrapped cross-axis lines" {
    var root_style = emptyLayoutStyleInputV2();
    root_style.width = 60;
    root_style.height = 50;
    root_style.flex_wrap = 1;
    root_style.align_content = 0;
    root_style.reverse = 2;

    var first_style = emptyLayoutStyleInputV2();
    first_style.intrinsic_width = 40;
    first_style.intrinsic_height = 10;
    var second_style = emptyLayoutStyleInputV2();
    second_style.intrinsic_width = 40;
    second_style.intrinsic_height = 10;

    const nodes = [_]LayoutNodeInputV2{
        .{ .style = root_style, .first_child = 1, .child_count = 2 },
        .{ .style = first_style, .first_child = 0, .child_count = 0 },
        .{ .style = second_style, .first_child = 0, .child_count = 0 },
    };
    var frames: [3]Frame = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_layout_tree_v3(60, 50, &nodes, nodes.len, &frames, frames.len));
    try std.testing.expectEqual(@as(f32, 40), frames[1].y);
    try std.testing.expectEqual(@as(f32, 30), frames[2].y);
}

test "v3 tree layout reads the hosts' align-content codes" {
    // Two 40-wide items wrap into two 10-tall lines in a 60x70 box: 50 free.
    var first_style = emptyLayoutStyleInputV2();
    first_style.intrinsic_width = 40;
    first_style.intrinsic_height = 10;
    var second_style = first_style;
    second_style.intrinsic_width = 40;
    var root_style = emptyLayoutStyleInputV2();
    root_style.width = 60;
    root_style.height = 70;
    root_style.flex_wrap = 1;
    root_style.align_items = 0;

    // 6, space-evenly: 50 / 3 before, between and after the lines.
    root_style.align_content = 6;
    var nodes = [_]LayoutNodeInputV2{
        .{ .style = root_style, .first_child = 1, .child_count = 2 },
        .{ .style = first_style, .first_child = 0, .child_count = 0 },
        .{ .style = second_style, .first_child = 0, .child_count = 0 },
    };
    var frames: [3]Frame = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_layout_tree_v3(60, 70, &nodes, nodes.len, &frames, frames.len));
    try std.testing.expectApproxEqAbs(@as(f32, 16.666), frames[1].y, 0.01);
    try std.testing.expectApproxEqAbs(@as(f32, 43.333), frames[2].y, 0.01);
    try std.testing.expectApproxEqAbs(@as(f32, 10), frames[1].height, 0.001);

    // 5, stretch: each line grows by half the free space, from the top.
    nodes[0].style.align_content = 5;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_layout_tree_v3(60, 70, &nodes, nodes.len, &frames, frames.len));
    try std.testing.expectApproxEqAbs(@as(f32, 0), frames[1].y, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 35), frames[2].y, 0.001);
}

test "rejects malformed host-neutral layout trees without writing frames" {
    var style = emptyLayoutStyleInput();
    style.width = 20;
    style.height = 20;
    const nodes = [_]LayoutNodeInput{
        .{ .style = style, .first_child = 0, .child_count = 1 },
    };
    var frames = [_]Frame{.{ .x = 7, .y = 8, .width = 9, .height = 10 }};
    try std.testing.expectEqual(@as(c_int, -1), craft_native_layout_tree(20, 20, &nodes, nodes.len, &frames, frames.len));
    try std.testing.expectEqual(@as(f32, 7), frames[0].x);
}

test "distributes positive flex grow from a shared basis" {
    const children = [_]Node{
        .{ .style = .{ .flex_basis = 40, .flex_grow = 1 } },
        .{ .style = .{ .flex_basis = 20, .flex_grow = 2 } },
    };
    const root = Node{
        .style = .{ .direction = .row, .width = 180, .height = 48 },
        .children = &children,
    };
    var frames: [3]Frame = undefined;

    const count = try layout(root, .{ .width = 180, .height = 48 }, &frames);
    try std.testing.expectEqual(@as(usize, 3), count);
    try std.testing.expectEqual(@as(f32, 0), frames[1].x);
    try std.testing.expectApproxEqAbs(@as(f32, 80), frames[1].width, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 80), frames[2].x, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 100), frames[2].width, 0.001);
    try std.testing.expectEqual(@as(f32, 48), frames[1].height);
}

test "derives aspect ratio dimensions in flex and grid trees" {
    const flex_children = [_]Node{
        .{ .style = .{ .width = 40, .aspect_ratio = 2 } },
    };
    const flex_root = Node{
        .style = .{ .direction = .row, .width = 100, .height = 40, .align_items = .flex_start },
        .children = &flex_children,
    };
    var flex_frames: [2]Frame = undefined;
    _ = try layout(flex_root, .{ .width = 100, .height = 40 }, &flex_frames);
    try std.testing.expectApproxEqAbs(@as(f32, 40), flex_frames[1].width, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 20), flex_frames[1].height, 0.001);

    const grid_children = [_]Node{
        .{ .style = .{ .width = 40, .aspect_ratio = 2 } },
    };
    const grid_root = Node{
        .style = .{ .grid = true, .grid_columns = 1, .width = 100, .height = 60 },
        .children = &grid_children,
    };
    var grid_frames: [2]Frame = undefined;
    _ = try layout(grid_root, .{ .width = 100, .height = 60 }, &grid_frames);
    try std.testing.expectApproxEqAbs(@as(f32, 40), grid_frames[1].width, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 20), grid_frames[1].height, 0.001);
}

test "positions tree children with justify content" {
    const children = [_]Node{
        .{ .style = .{ .flex_basis = 20 } },
        .{ .style = .{ .flex_basis = 20 } },
    };
    const root = Node{
        .style = .{ .direction = .row, .width = 100, .height = 20, .justify_content = .space_evenly },
        .children = &children,
    };
    var frames: [3]Frame = undefined;

    _ = try layout(root, .{ .width = 100, .height = 20 }, &frames);
    try std.testing.expectApproxEqAbs(@as(f32, 20), frames[1].x, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 60), frames[2].x, 0.001);
}

test "aligns tree children across the cross axis" {
    const children = [_]Node{
        .{ .style = .{ .width = 20, .height = 10, .align_self = .center } },
        .{ .style = .{ .width = 20, .height = 10, .align_self = .flex_end } },
    };
    const root = Node{
        .style = .{ .direction = .row, .width = 100, .height = 40, .align_items = .flex_start },
        .children = &children,
    };
    var frames: [3]Frame = undefined;

    _ = try layout(root, .{ .width = 100, .height = 40 }, &frames);
    try std.testing.expectApproxEqAbs(@as(f32, 15), frames[1].y, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 30), frames[2].y, 0.001);
}

test "wraps tree children into stretched cross-axis lines" {
    const children = [_]Node{
        .{ .style = .{ .width = 60, .height = 10 } },
        .{ .style = .{ .width = 60, .height = 20 } },
        .{ .style = .{ .width = 20, .height = 30 } },
    };
    const root = Node{
        .style = .{ .direction = .row, .width = 100, .height = 80, .gap = 4, .flex_wrap = true },
        .children = &children,
    };
    var frames: [4]Frame = undefined;

    _ = try layout(root, .{ .width = 100, .height = 80 }, &frames);
    try std.testing.expectApproxEqAbs(@as(f32, 0), frames[1].x, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 32), frames[2].y, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 64), frames[3].x, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 32), frames[3].y, 0.001);
}

test "distributes wrapped tree lines with align content" {
    const children = [_]Node{
        .{ .style = .{ .width = 60, .height = 10 } },
        .{ .style = .{ .width = 60, .height = 20 } },
        .{ .style = .{ .width = 20, .height = 30 } },
    };
    const root = Node{
        .style = .{ .direction = .row, .width = 100, .height = 100, .gap = 4, .flex_wrap = true, .align_content = .center },
        .children = &children,
    };
    var frames: [4]Frame = undefined;

    _ = try layout(root, .{ .width = 100, .height = 100 }, &frames);
    try std.testing.expectApproxEqAbs(@as(f32, 28), frames[1].y, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 42), frames[2].y, 0.001);
}

test "aligns wrapped children using align self" {
    const children = [_]Node{
        .{ .style = .{ .width = 60, .height = 10 } },
        .{ .style = .{ .width = 60, .height = 20 } },
        .{ .style = .{ .width = 20, .height = 10, .align_self = .flex_end } },
    };
    const root = Node{
        .style = .{ .direction = .row, .width = 100, .height = 80, .gap = 4, .flex_wrap = true, .align_items = .flex_start, .align_content = .flex_start },
        .children = &children,
    };
    var frames: [4]Frame = undefined;

    _ = try layout(root, .{ .width = 100, .height = 80 }, &frames);
    try std.testing.expectApproxEqAbs(@as(f32, 14), frames[2].y, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 24), frames[3].y, 0.001);
}

test "keeps independent row and column gaps in wrapped flex" {
    const children = [_]Node{
        .{ .style = .{ .width = 45, .height = 10 } },
        .{ .style = .{ .width = 45, .height = 10 } },
        .{ .style = .{ .width = 45, .height = 10 } },
    };
    const root = Node{
        .style = .{
            .direction = .row,
            .width = 100,
            .height = 80,
            .flex_wrap = true,
            .column_gap = 5,
            .row_gap = 12,
            .align_items = .flex_start,
            .align_content = .flex_start,
        },
        .children = &children,
    };
    var frames: [4]Frame = undefined;

    _ = try layout(root, .{ .width = 100, .height = 80 }, &frames);
    try std.testing.expectApproxEqAbs(@as(f32, 50), frames[2].x, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 22), frames[3].y, 0.001);
}

test "uses viewport size when the root is intrinsic" {
    var frames: [1]Frame = undefined;
    const count = try layout(.{}, .{ .width = 320, .height = 640 }, &frames);
    try std.testing.expectEqual(@as(usize, 1), count);
    try std.testing.expectEqual(@as(f32, 320), frames[0].width);
    try std.testing.expectEqual(@as(f32, 640), frames[0].height);
}

test "uses host-measured intrinsic dimensions in flex, wrap, and grid trees" {
    const flex_children = [_]Node{
        .{ .style = .{ .intrinsic_width = 42, .intrinsic_height = 12 } },
        .{ .style = .{ .intrinsic_width = 18, .intrinsic_height = 8 } },
    };
    const flex_root = Node{
        .style = .{ .direction = .row, .width = 100, .height = 40, .gap = 4, .align_items = .flex_start },
        .children = &flex_children,
    };
    var flex_frames: [3]Frame = undefined;
    _ = try layout(flex_root, .{ .width = 100, .height = 40 }, &flex_frames);
    try std.testing.expectApproxEqAbs(@as(f32, 42), flex_frames[1].width, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 12), flex_frames[1].height, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 46), flex_frames[2].x, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 18), flex_frames[2].width, 0.001);

    const wrapped_children = [_]Node{
        .{ .style = .{ .intrinsic_width = 40, .intrinsic_height = 10 } },
        .{ .style = .{ .intrinsic_width = 30, .intrinsic_height = 12 } },
    };
    const wrapped_root = Node{
        .style = .{ .direction = .row, .width = 60, .height = 40, .gap = 4, .flex_wrap = true, .align_items = .flex_start, .align_content = .flex_start },
        .children = &wrapped_children,
    };
    var wrapped_frames: [3]Frame = undefined;
    _ = try layout(wrapped_root, .{ .width = 60, .height = 40 }, &wrapped_frames);
    try std.testing.expectApproxEqAbs(@as(f32, 40), wrapped_frames[1].width, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 14), wrapped_frames[2].y, 0.001);

    const grid_children = [_]Node{
        .{ .style = .{ .intrinsic_width = 20, .intrinsic_height = 11 } },
        .{ .style = .{ .intrinsic_width = 30, .intrinsic_height = 15 } },
    };
    const grid_root = Node{
        .style = .{ .grid = true, .grid_columns = 2, .width = 100, .height = 60, .align_items = .flex_start },
        .children = &grid_children,
    };
    var grid_frames: [3]Frame = undefined;
    _ = try layout(grid_root, .{ .width = 100, .height = 60 }, &grid_frames);
    try std.testing.expectApproxEqAbs(@as(f32, 20), grid_frames[1].width, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 11), grid_frames[1].height, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 30), grid_frames[2].width, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 15), grid_frames[2].height, 0.001);
}

test "aligns baseline children from host measurements" {
    const children = [_]Node{
        .{ .style = .{ .intrinsic_width = 20, .intrinsic_height = 20, .baseline = 15 } },
        .{ .style = .{ .intrinsic_width = 20, .intrinsic_height = 10, .baseline = 7 } },
    };
    const root = Node{
        .style = .{ .direction = .row, .width = 100, .height = 40, .gap = 4, .align_items = .baseline },
        .children = &children,
    };
    var frames: [3]Frame = undefined;

    _ = try layout(root, .{ .width = 100, .height = 40 }, &frames);
    try std.testing.expectApproxEqAbs(@as(f32, 0), frames[1].y, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 8), frames[2].y, 0.001);
}

test "sanitizes non-finite tree dimensions" {
    const children = [_]Node{
        .{ .style = .{ .width = std.math.nan(f32), .height = std.math.inf(f32), .min_width = std.math.nan(f32), .max_height = std.math.inf(f32) } },
    };
    const root = Node{
        .style = .{ .width = std.math.nan(f32), .height = std.math.inf(f32) },
        .children = &children,
    };
    var frames: [2]Frame = undefined;

    _ = try layout(root, .{ .width = 320, .height = 640 }, &frames);
    for (frames) |frame| {
        try std.testing.expect(std.math.isFinite(frame.x));
        try std.testing.expect(std.math.isFinite(frame.y));
        try std.testing.expect(std.math.isFinite(frame.width));
        try std.testing.expect(std.math.isFinite(frame.height));
        try std.testing.expect(frame.width >= 0);
        try std.testing.expect(frame.height >= 0);
    }
}

test "sanitizes non-finite and negative tree padding" {
    const children = [_]Node{.{ .style = .{ .flex_basis = 10 } }};
    const root = Node{
        .style = .{
            .width = 100,
            .height = 40,
            .padding_left = -8,
            .padding_right = std.math.nan(f32),
            .padding_top = std.math.inf(f32),
            .padding_bottom = -4,
        },
        .children = &children,
    };
    var frames: [2]Frame = undefined;

    _ = try layout(root, .{ .width = 100, .height = 40 }, &frames);
    try std.testing.expectApproxEqAbs(@as(f32, 0), frames[1].x, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 0), frames[1].y, 0.001);
}

test "sanitizes non-finite tree flex and grid gaps" {
    const flex_children = [_]Node{
        .{ .style = .{ .flex_basis = 10 } },
        .{ .style = .{ .flex_basis = 10 } },
    };
    const flex_root = Node{
        .style = .{ .direction = .row, .width = 40, .height = 20, .gap = std.math.nan(f32) },
        .children = &flex_children,
    };
    var flex_frames: [3]Frame = undefined;
    _ = try layout(flex_root, .{ .width = 40, .height = 20 }, &flex_frames);
    try std.testing.expectApproxEqAbs(@as(f32, 10), flex_frames[2].x, 0.001);

    const grid_children = [_]Node{
        .{ .style = .{ .width = 10, .height = 10 } },
        .{ .style = .{ .width = 10, .height = 10 } },
    };
    const grid_root = Node{
        .style = .{ .grid = true, .grid_columns = 2, .width = 40, .height = 20, .column_gap = std.math.inf(f32), .row_gap = -4 },
        .children = &grid_children,
    };
    var grid_frames: [3]Frame = undefined;
    _ = try layout(grid_root, .{ .width = 40, .height = 20 }, &grid_frames);
    for (grid_frames) |frame| {
        try std.testing.expect(std.math.isFinite(frame.x));
        try std.testing.expect(std.math.isFinite(frame.y));
    }
}

test "recurses across row and column axes without host concepts" {
    const grandchildren = [_]Node{
        .{ .style = .{ .flex_basis = 10, .flex_grow = 1 } },
        .{ .style = .{ .flex_basis = 10, .flex_grow = 1 } },
    };
    const child = Node{
        .style = .{ .direction = .column, .width = 80, .height = 60 },
        .children = &grandchildren,
    };
    const children = [_]Node{child};
    const root = Node{
        .style = .{ .direction = .row, .width = 160, .height = 100 },
        .children = &children,
    };
    var frames: [4]Frame = undefined;

    const count = try layout(root, .{ .width = 160, .height = 100 }, &frames);
    try std.testing.expectEqual(@as(usize, 4), count);
    try std.testing.expectEqual(@as(f32, 80), frames[1].width);
    try std.testing.expectEqual(@as(f32, 30), frames[2].height);
    try std.testing.expectEqual(@as(f32, 30), frames[3].height);
    try std.testing.expectEqual(@as(f32, 30), frames[3].y);
}

test "applies gap and shrink without crossing minimum bounds" {
    const children = [_]Node{
        .{ .style = .{ .flex_basis = 80, .flex_shrink = 1, .min_width = 60 } },
        .{ .style = .{ .flex_basis = 80, .flex_shrink = 1 } },
    };
    const root = Node{
        .style = .{ .direction = .row, .width = 130, .height = 20, .gap = 10 },
        .children = &children,
    };
    var frames: [3]Frame = undefined;

    _ = try layout(root, .{ .width = 130, .height = 20 }, &frames);
    try std.testing.expectApproxEqAbs(@as(f32, 60), frames[1].width, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 60), frames[2].width, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 70), frames[2].x, 0.001);
}

test "clamps positive flex growth to a maximum" {
    const children = [_]Node{
        .{ .style = .{ .flex_basis = 20, .flex_grow = 1, .max_width = 40 } },
        .{ .style = .{ .flex_basis = 20, .flex_grow = 1 } },
    };
    const root = Node{
        .style = .{ .direction = .row, .width = 140, .height = 20 },
        .children = &children,
    };
    var frames: [3]Frame = undefined;

    _ = try layout(root, .{ .width = 140, .height = 20 }, &frames);
    try std.testing.expectApproxEqAbs(@as(f32, 40), frames[1].width, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 100), frames[2].width, 0.001);
}

test "redistributes shrink space after a minimum bound freezes" {
    const children = [_]Node{
        .{ .style = .{ .flex_basis = 80, .flex_shrink = 1, .min_width = 70 } },
        .{ .style = .{ .flex_basis = 80, .flex_shrink = 1 } },
    };
    const root = Node{
        .style = .{ .direction = .row, .width = 100, .height = 20 },
        .children = &children,
    };
    var frames: [3]Frame = undefined;

    _ = try layout(root, .{ .width = 100, .height = 20 }, &frames);
    try std.testing.expectApproxEqAbs(@as(f32, 70), frames[1].width, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 30), frames[2].width, 0.001);
}

test "places equal grid tracks and max-content rows" {
    const children = [_]Node{
        .{ .style = .{ .height = 20 } },
        .{ .style = .{ .height = 30 } },
        .{ .style = .{ .height = 10 } },
    };
    const root = Node{
        .style = .{ .grid = true, .grid_columns = 2, .width = 100, .height = 100, .column_gap = 10, .row_gap = 5 },
        .children = &children,
    };
    var frames: [4]Frame = undefined;

    _ = try layout(root, .{ .width = 100, .height = 100 }, &frames);
    try std.testing.expectEqual(@as(f32, 45), frames[1].width);
    try std.testing.expectEqual(@as(f32, 0), frames[1].x);
    try std.testing.expectEqual(@as(f32, 55), frames[2].x);
    try std.testing.expectEqual(@as(f32, 20), frames[1].height);
    try std.testing.expectEqual(@as(f32, 30), frames[2].height);
    try std.testing.expectEqual(@as(f32, 35), frames[3].y);
}

test "aligns shorter grid children inside intrinsic rows" {
    const children = [_]Node{
        .{ .style = .{ .height = 30 } },
        .{ .style = .{ .height = 10 } },
    };
    const root = Node{
        .style = .{ .grid = true, .grid_columns = 2, .width = 100, .height = 40, .align_items = .center },
        .children = &children,
    };
    var frames: [3]Frame = undefined;

    _ = try layout(root, .{ .width = 100, .height = 40 }, &frames);
    try std.testing.expectApproxEqAbs(@as(f32, 10), frames[2].y, 0.001);
}

test "accounts for per-edge margins in flex and grid frames" {
    const flex_children = [_]Node{
        .{ .style = .{ .flex_basis = 20, .margin_left = 5, .margin_right = 7, .margin_top = 3, .margin_bottom = 4 } },
        .{ .style = .{ .flex_basis = 20 } },
    };
    const flex_root = Node{
        .style = .{ .direction = .row, .width = 100, .height = 40 },
        .children = &flex_children,
    };
    var flex_frames: [3]Frame = undefined;
    _ = try layout(flex_root, .{ .width = 100, .height = 40 }, &flex_frames);
    try std.testing.expectEqual(@as(f32, 5), flex_frames[1].x);
    try std.testing.expectEqual(@as(f32, 3), flex_frames[1].y);
    try std.testing.expectEqual(@as(f32, 33), flex_frames[1].height);
    try std.testing.expectEqual(@as(f32, 32), flex_frames[2].x);

    const grid_children = [_]Node{
        .{ .style = .{ .width = 60, .height = 10, .margin_left = 2, .margin_right = 3, .margin_top = 4, .margin_bottom = 5 } },
    };
    const grid_root = Node{
        .style = .{ .grid = true, .grid_columns = 2, .width = 100, .height = 40, .column_gap = 10 },
        .children = &grid_children,
    };
    var grid_frames: [2]Frame = undefined;
    _ = try layout(grid_root, .{ .width = 100, .height = 40 }, &grid_frames);
    try std.testing.expectEqual(@as(f32, 2), grid_frames[1].x);
    try std.testing.expectEqual(@as(f32, 4), grid_frames[1].y);
    try std.testing.expectEqual(@as(f32, 40), grid_frames[1].width);
    try std.testing.expectEqual(@as(f32, 10), grid_frames[1].height);
}

test "insets flex and grid children by parent padding" {
    const children = [_]Node{
        .{ .style = .{ .flex_basis = 20 } },
        .{ .style = .{ .flex_basis = 20 } },
    };
    const flex_root = Node{
        .style = .{ .direction = .row, .width = 100, .height = 40, .padding_left = 8, .padding_top = 4, .padding_right = 12, .padding_bottom = 6 },
        .children = &children,
    };
    var flex_frames: [3]Frame = undefined;
    _ = try layout(flex_root, .{ .width = 100, .height = 40 }, &flex_frames);
    try std.testing.expectEqual(@as(f32, 8), flex_frames[1].x);
    try std.testing.expectEqual(@as(f32, 4), flex_frames[1].y);
    try std.testing.expectEqual(@as(f32, 30), flex_frames[1].height);

    const grid_children = [_]Node{.{ .style = .{ .height = 10 } }};
    const grid_root = Node{
        .style = .{ .grid = true, .grid_columns = 1, .width = 80, .height = 40, .padding_left = 5, .padding_top = 3, .padding_right = 7, .padding_bottom = 4 },
        .children = &grid_children,
    };
    var grid_frames: [2]Frame = undefined;
    _ = try layout(grid_root, .{ .width = 80, .height = 40 }, &grid_frames);
    try std.testing.expectEqual(@as(f32, 5), grid_frames[1].x);
    try std.testing.expectEqual(@as(f32, 3), grid_frames[1].y);
    try std.testing.expectEqual(@as(f32, 68), grid_frames[1].width);
}

test "exports the shared flex row contract with margins and bounds" {
    const items = [_]FlexItem{
        .{ .basis = 40, .grow = 1, .shrink = 1, .min = 30, .max = 70, .margin_start = 5, .margin_end = 7 },
        .{ .basis = 20, .grow = 2, .shrink = 1, .min = -1, .max = -1, .margin_start = 3, .margin_end = 4 },
    };
    var widths: [2]f32 = undefined;
    var positions: [2]f32 = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_flex_row(180, 10, &items, items.len, &widths, &positions));
    try std.testing.expectApproxEqAbs(@as(f32, 70), widths[0], 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 81), widths[1], 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 5), positions[0], 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 95), positions[1], 0.001);
}

test "exports justified flex positions" {
    const items = [_]FlexItem{
        .{ .basis = 20, .grow = 0, .shrink = 0, .min = -1, .max = -1, .margin_start = 0, .margin_end = 0 },
        .{ .basis = 20, .grow = 0, .shrink = 0, .min = -1, .max = -1, .margin_start = 0, .margin_end = 0 },
    };
    var widths: [2]f32 = undefined;
    var positions: [2]f32 = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_flex_row_justified(100, 10, 1, &items, items.len, &widths, &positions));
    try std.testing.expectApproxEqAbs(@as(f32, 20), widths[0], 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 25), positions[0], 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 55), positions[1], 0.001);
}

test "shared flex ABI redistributes after a bound freezes" {
    const items = [_]FlexItem{
        .{ .basis = 20, .grow = 1, .shrink = 1, .min = -1, .max = 40, .margin_start = 0, .margin_end = 0 },
        .{ .basis = 20, .grow = 1, .shrink = 1, .min = -1, .max = -1, .margin_start = 0, .margin_end = 0 },
    };
    var widths: [2]f32 = undefined;
    var positions: [2]f32 = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_flex_row_justified(140, 0, 0, &items, items.len, &widths, &positions));
    try std.testing.expectApproxEqAbs(@as(f32, 40), widths[0], 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 100), widths[1], 0.001);
}

test "exports shared cross-axis alignment positions" {
    try std.testing.expectApproxEqAbs(@as(f32, 7), craft_native_cross_axis_position(100, 30, 7, 9, 0), 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 34), craft_native_cross_axis_position(100, 30, 7, 9, 1), 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 61), craft_native_cross_axis_position(100, 30, 7, 9, 2), 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 11), craft_native_cross_axis_position(24, 13, 4, 0, 3), 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 4), craft_native_cross_axis_position(10, 13, 4, 0, 3), 0.001);
    try std.testing.expect(std.math.isFinite(craft_native_cross_axis_position(std.math.inf(f32), std.math.nan(f32), -1, std.math.inf(f32), 1)));
}

test "exports wrapped flex line breaks" {
    const items = [_]FlexLineItem{
        .{ .basis = 40, .margin_start = 2, .margin_end = 2 },
        .{ .basis = 50, .margin_start = 0, .margin_end = 0 },
        .{ .basis = 20, .margin_start = 1, .margin_end = 1 },
    };
    var line_ids: [3]i32 = undefined;
    try std.testing.expectEqual(@as(c_int, 2), craft_native_flex_line_breaks(100, 5, 1, &items, items.len, &line_ids));
    try std.testing.expectEqual(@as(i32, 0), line_ids[0]);
    try std.testing.expectEqual(@as(i32, 0), line_ids[1]);
    try std.testing.expectEqual(@as(i32, 1), line_ids[2]);
    try std.testing.expectEqual(@as(c_int, 1), craft_native_flex_line_breaks(100, 5, 0, &items, items.len, &line_ids));
    try std.testing.expectEqual(@as(i32, 0), line_ids[2]);
}

test "exports wrapped flex line distribution" {
    const line_crosses = [_]f32{ 20, 30 };
    var offsets: [2]f32 = undefined;
    var sizes: [2]f32 = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_flex_line_distribution(100, 5, 3, &line_crosses, line_crosses.len, &offsets, &sizes));
    try std.testing.expectApproxEqAbs(@as(f32, 0), offsets[0], 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 70), offsets[1], 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 20), sizes[0], 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 30), sizes[1], 0.001);
    try std.testing.expectEqual(@as(c_int, 0), craft_native_flex_line_distribution(100, 5, 5, &line_crosses, line_crosses.len, &offsets, &sizes));
    try std.testing.expectApproxEqAbs(@as(f32, 42.5), sizes[0], 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 52.5), sizes[1], 0.001);
}

test "exports evenly distributed wrapped flex lines" {
    const line_crosses = [_]f32{ 10, 10 };
    var offsets: [2]f32 = undefined;
    var sizes: [2]f32 = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_flex_line_distribution(70, 0, 6, &line_crosses, line_crosses.len, &offsets, &sizes));
    try std.testing.expectApproxEqAbs(@as(f32, 16.666), offsets[0], 0.01);
    try std.testing.expectApproxEqAbs(@as(f32, 43.333), offsets[1], 0.01);
    try std.testing.expectApproxEqAbs(@as(f32, 10), sizes[0], 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 10), sizes[1], 0.001);
}

test "sanitizes non-finite flex inputs" {
    const items = [_]FlexItem{
        .{ .basis = std.math.inf(f32), .grow = 0, .shrink = 0, .min = -1, .max = -1, .margin_start = 0, .margin_end = 0 },
        .{ .basis = 20, .grow = 0, .shrink = 0, .min = -1, .max = -1, .margin_start = 0, .margin_end = 0 },
    };
    var widths: [2]f32 = undefined;
    var positions: [2]f32 = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_flex_row_justified(std.math.inf(f32), std.math.inf(f32), 3, &items, items.len, &widths, &positions));
    try std.testing.expectEqual(@as(f32, 0), widths[0]);
    try std.testing.expectEqual(@as(f32, 20), widths[1]);
    try std.testing.expect(std.math.isFinite(positions[0]));
    try std.testing.expect(std.math.isFinite(positions[1]));
}

test "exports equal-track grid frames with intrinsic rows and alignment" {
    const items = [_]GridItem{
        .{ .intrinsic_width = 20, .intrinsic_height = 12, .explicit_width = std.math.nan(f32), .explicit_height = std.math.nan(f32), .min_width = std.math.nan(f32), .max_width = std.math.nan(f32), .min_height = std.math.nan(f32), .max_height = std.math.nan(f32), .margin_left = 2, .margin_right = 3, .margin_top = 1, .margin_bottom = 2, .stretch = 0, .alignment = 1 },
        .{ .intrinsic_width = 10, .intrinsic_height = 20, .explicit_width = std.math.nan(f32), .explicit_height = std.math.nan(f32), .min_width = std.math.nan(f32), .max_width = std.math.nan(f32), .min_height = std.math.nan(f32), .max_height = std.math.nan(f32), .margin_left = 0, .margin_right = 0, .margin_top = 0, .margin_bottom = 0, .stretch = 1, .alignment = 0 },
        .{ .intrinsic_width = 30, .intrinsic_height = 10, .explicit_width = 40, .explicit_height = 10, .min_width = std.math.nan(f32), .max_width = std.math.nan(f32), .min_height = std.math.nan(f32), .max_height = std.math.nan(f32), .margin_left = 0, .margin_right = 0, .margin_top = 0, .margin_bottom = 0, .stretch = 0, .alignment = 2 },
    };
    var frames: [3]Frame = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_grid(100, 80, 2, 10, 5, &items, items.len, &frames));
    try std.testing.expectApproxEqAbs(@as(f32, 12), frames[0].x, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 20), frames[0].width, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 55), frames[1].x, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 45), frames[1].width, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 25), frames[2].y, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 40), frames[2].width, 0.001);
}

test "distributes leftover grid rows with align content" {
    const items = [_]GridItem{
        .{ .intrinsic_width = 20, .intrinsic_height = 10, .explicit_width = std.math.nan(f32), .explicit_height = std.math.nan(f32), .min_width = std.math.nan(f32), .max_width = std.math.nan(f32), .min_height = std.math.nan(f32), .max_height = std.math.nan(f32), .margin_left = 0, .margin_right = 0, .margin_top = 0, .margin_bottom = 0, .stretch = 0, .alignment = 0 },
        .{ .intrinsic_width = 20, .intrinsic_height = 10, .explicit_width = std.math.nan(f32), .explicit_height = std.math.nan(f32), .min_width = std.math.nan(f32), .max_width = std.math.nan(f32), .min_height = std.math.nan(f32), .max_height = std.math.nan(f32), .margin_left = 0, .margin_right = 0, .margin_top = 0, .margin_bottom = 0, .stretch = 0, .alignment = 0 },
    };
    var frames: [2]Frame = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_grid_aligned(100, 100, 1, 0, 4, 1, &items, items.len, &frames));
    try std.testing.expectApproxEqAbs(@as(f32, 38), frames[0].y, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 52), frames[1].y, 0.001);
}

test "distributes grid rows evenly with align content" {
    const items = [_]GridItem{
        .{ .intrinsic_width = 20, .intrinsic_height = 10, .explicit_width = std.math.nan(f32), .explicit_height = std.math.nan(f32), .min_width = std.math.nan(f32), .max_width = std.math.nan(f32), .min_height = std.math.nan(f32), .max_height = std.math.nan(f32), .margin_left = 0, .margin_right = 0, .margin_top = 0, .margin_bottom = 0, .stretch = 0, .alignment = 0 },
        .{ .intrinsic_width = 20, .intrinsic_height = 10, .explicit_width = std.math.nan(f32), .explicit_height = std.math.nan(f32), .min_width = std.math.nan(f32), .max_width = std.math.nan(f32), .min_height = std.math.nan(f32), .max_height = std.math.nan(f32), .margin_left = 0, .margin_right = 0, .margin_top = 0, .margin_bottom = 0, .stretch = 0, .alignment = 0 },
    };
    var frames: [2]Frame = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_grid_aligned(100, 70, 1, 0, 0, 6, &items, items.len, &frames));
    try std.testing.expectApproxEqAbs(@as(f32, 16.666), frames[0].y, 0.01);
    try std.testing.expectApproxEqAbs(@as(f32, 43.333), frames[1].y, 0.01);
}

test "distributes auto rows with grid align content" {
    const items = [_]GridItem{
        .{ .intrinsic_width = 20, .intrinsic_height = 4, .explicit_width = std.math.nan(f32), .explicit_height = std.math.nan(f32), .min_width = std.math.nan(f32), .max_width = std.math.nan(f32), .min_height = std.math.nan(f32), .max_height = std.math.nan(f32), .margin_left = 0, .margin_right = 0, .margin_top = 0, .margin_bottom = 0, .stretch = 0, .alignment = 0 },
        .{ .intrinsic_width = 20, .intrinsic_height = 4, .explicit_width = std.math.nan(f32), .explicit_height = std.math.nan(f32), .min_width = std.math.nan(f32), .max_width = std.math.nan(f32), .min_height = std.math.nan(f32), .max_height = std.math.nan(f32), .margin_left = 0, .margin_right = 0, .margin_top = 0, .margin_bottom = 0, .stretch = 0, .alignment = 0 },
    };
    var frames: [2]Frame = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_grid_auto_rows_aligned(100, 100, 1, 0, 4, 1, 16, &items, items.len, &frames));
    try std.testing.expectApproxEqAbs(@as(f32, 32), frames[0].y, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 52), frames[1].y, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 4), frames[0].height, 0.001);
}

test "sanitizes non-finite grid bounds" {
    const items = [_]GridItem{
        .{ .intrinsic_width = 12, .intrinsic_height = 8, .explicit_width = std.math.nan(f32), .explicit_height = std.math.nan(f32), .min_width = std.math.inf(f32), .max_width = std.math.nan(f32), .min_height = std.math.nan(f32), .max_height = std.math.nan(f32), .margin_left = 0, .margin_right = 0, .margin_top = 0, .margin_bottom = 0, .stretch = 0, .alignment = 0 },
    };
    var frames: [1]Frame = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_grid(100, 40, 1, 0, 0, &items, items.len, &frames));
    try std.testing.expect(std.math.isFinite(frames[0].width));
    try std.testing.expect(std.math.isFinite(frames[0].height));
}

test "applies a shared minimum to every grid auto row" {
    const items = [_]GridItem{
        .{ .intrinsic_width = 12, .intrinsic_height = 8, .explicit_width = std.math.nan(f32), .explicit_height = std.math.nan(f32), .min_width = std.math.nan(f32), .max_width = std.math.nan(f32), .min_height = std.math.nan(f32), .max_height = std.math.nan(f32), .margin_left = 0, .margin_right = 0, .margin_top = 0, .margin_bottom = 0, .stretch = 1, .alignment = 0 },
        .{ .intrinsic_width = 12, .intrinsic_height = 10, .explicit_width = std.math.nan(f32), .explicit_height = std.math.nan(f32), .min_width = std.math.nan(f32), .max_width = std.math.nan(f32), .min_height = std.math.nan(f32), .max_height = std.math.nan(f32), .margin_left = 0, .margin_right = 0, .margin_top = 0, .margin_bottom = 0, .stretch = 1, .alignment = 0 },
    };
    var frames: [2]Frame = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_grid_auto_rows(100, 100, 1, 0, 5, 24, &items, items.len, &frames));
    try std.testing.expectApproxEqAbs(@as(f32, 24), frames[0].height, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 29), frames[1].y, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 24), frames[1].height, 0.001);
}

// ============================================================================
// 2D Weighted CSS Grid Level 1 Subset (Shared C ABI for macOS / iOS / tvOS / Android)
// ============================================================================

pub const GridTrackKind = enum(u32) {
    fr = 0,
    px = 1,
    auto = 2,
};

pub const GridTrackInput = extern struct {
    kind: u32 = 0, // GridTrackKind: 0=fr, 1=px, 2=auto
    value: f32 = 1.0,
    min_px: f32 = 0.0, // <= 0 or NaN means unset
    max_px: f32 = 0.0, // <= 0 or NaN means unbounded
};

pub const GridCellInput = extern struct {
    col_start: u32 = 0, // 1-based CSS line, 0 = auto
    col_end: u32 = 0, // 1-based exclusive CSS line, 0 = auto, 0xFFFFFFFF = full end (-1)
    col_span: u32 = 1, // >= 1
    row_start: u32 = 0, // 1-based CSS line, 0 = auto
    row_end: u32 = 0, // 1-based exclusive CSS line, 0 = auto, 0xFFFFFFFF = full end (-1)
    row_span: u32 = 1, // >= 1
    intrinsic_width: f32 = 0.0,
    intrinsic_height: f32 = 0.0,
    margin_top: f32 = 0.0,
    margin_right: f32 = 0.0,
    margin_bottom: f32 = 0.0,
    margin_left: f32 = 0.0,
    justify_self: u32 = 0, // 0=auto, 1=start, 2=center, 3=end, 4=stretch
    align_self: u32 = 0, // 0=auto, 1=start, 2=center, 3=end, 4=stretch
};

pub const GridContainerInput = extern struct {
    available_width: f32,
    available_height: f32, // NaN or < 0 means intrinsic height (scrollable)
    padding_top: f32 = 0.0,
    padding_right: f32 = 0.0,
    padding_bottom: f32 = 0.0,
    padding_left: f32 = 0.0,
    column_gap: f32 = 0.0,
    row_gap: f32 = 0.0,
    auto_row_height: f32 = 0.0, // <= 0 or NaN means intrinsic
    justify_items: u32 = 4, // 1=start, 2=center, 3=end, 4=stretch
    align_items: u32 = 4, // 1=start, 2=center, 3=end, 4=stretch
    dense: u32 = 0, // 0=sparse, 1=dense auto-placement
};

const max_grid_tracks: usize = 32;
const max_grid_rows: usize = 128;
const max_grid_cells: usize = 1024;
const full_end_sentinel: u32 = 0xFFFFFFFF;

fn optionalPositiveBound(v: f32) ?f32 {
    if (!std.math.isFinite(v) or v <= 0) return null;
    return v;
}

fn clampTrackValue(size: f32, track: GridTrackInput) f32 {
    var out = finiteNonNegative(size);
    if (optionalPositiveBound(track.min_px)) |min_px| out = @max(out, min_px);
    if (optionalPositiveBound(track.max_px)) |max_px| out = @min(out, max_px);
    return out;
}

const PlacedCell = struct {
    col: usize,
    col_span: usize,
    row: usize,
    row_span: usize,
};

fn isRegionFree(occupied: *const [max_grid_rows]u32, col: usize, col_span: usize, row: usize, row_span: usize) bool {
    if (row + row_span > max_grid_rows) return false;
    var mask: u32 = 0;
    var c: usize = col;
    while (c < col + col_span and c < max_grid_tracks) : (c += 1) {
        mask |= (@as(u32, 1) << @intCast(c));
    }
    var r: usize = row;
    while (r < row + row_span) : (r += 1) {
        if ((occupied[r] & mask) != 0) return false;
    }
    return true;
}

fn markRegion(occupied: *[max_grid_rows]u32, col: usize, col_span: usize, row: usize, row_span: usize) void {
    var mask: u32 = 0;
    var c: usize = col;
    while (c < col + col_span and c < max_grid_tracks) : (c += 1) {
        mask |= (@as(u32, 1) << @intCast(c));
    }
    var r: usize = row;
    while (r < row + row_span and r < max_grid_rows) : (r += 1) {
        occupied[r] |= mask;
    }
}

fn solveTracks(
    tracks: []const GridTrackInput,
    count: usize,
    available: ?f32,
    gap: f32,
    intrinsic_needs: []const f32,
    default_auto_size: f32,
    out_sizes: []f32,
) void {
    if (count == 0) return;
    var fixed_sum: f32 = 0;
    var total_fr: f32 = 0;

    for (0..count) |i| {
        const track = if (i < tracks.len) tracks[i] else GridTrackInput{ .kind = @intFromEnum(GridTrackKind.fr), .value = 1.0 };
        switch (track.kind) {
            @intFromEnum(GridTrackKind.px) => {
                out_sizes[i] = clampTrackValue(track.value, track);
                fixed_sum += out_sizes[i];
            },
            @intFromEnum(GridTrackKind.auto) => {
                const need = @max(finiteNonNegative(intrinsic_needs[i]), default_auto_size);
                out_sizes[i] = clampTrackValue(need, track);
                fixed_sum += out_sizes[i];
            },
            else => {
                const weight = if (std.math.isFinite(track.value) and track.value > 0) track.value else 1.0;
                total_fr += weight;
                out_sizes[i] = 0;
            },
        }
    }

    const total_gap = if (count > 1) gap * @as(f32, @floatFromInt(count - 1)) else 0;

    if (total_fr > 0) {
        if (available) |avail| {
            var remaining = @max(@as(f32, 0), avail - fixed_sum - total_gap);
            var frozen: [max_grid_rows]bool = @splat(false);
            var iter: usize = 0;
            while (iter < 4) : (iter += 1) {
                var active_fr: f32 = 0;
                for (0..count) |i| {
                    const track = if (i < tracks.len) tracks[i] else GridTrackInput{ .kind = 0, .value = 1.0 };
                    if (track.kind == @intFromEnum(GridTrackKind.fr) and !frozen[i]) {
                        active_fr += if (std.math.isFinite(track.value) and track.value > 0) track.value else 1.0;
                    }
                }
                if (active_fr <= 0) break;
                const unit = remaining / active_fr;
                var newly_frozen = false;
                for (0..count) |i| {
                    const track = if (i < tracks.len) tracks[i] else GridTrackInput{ .kind = 0, .value = 1.0 };
                    if (track.kind != @intFromEnum(GridTrackKind.fr) or frozen[i]) continue;
                    const weight = if (std.math.isFinite(track.value) and track.value > 0) track.value else 1.0;
                    const proposed = unit * weight;
                    const clamped = clampTrackValue(proposed, track);
                    out_sizes[i] = clamped;
                    if (@abs(clamped - proposed) > 0.001) {
                        frozen[i] = true;
                        remaining = @max(@as(f32, 0), remaining - clamped);
                        newly_frozen = true;
                    }
                }
                if (!newly_frozen) break;
            }
        } else {
            for (0..count) |i| {
                const track = if (i < tracks.len) tracks[i] else GridTrackInput{ .kind = 0, .value = 1.0 };
                if (track.kind != @intFromEnum(GridTrackKind.fr)) continue;
                const need = @max(finiteNonNegative(intrinsic_needs[i]), default_auto_size);
                out_sizes[i] = clampTrackValue(need, track);
            }
        }
    }
}

/// Solves a 2D weighted CSS Grid with explicit cell placement (`col_start/end`,
/// `row_start/end`, `col_span/row_span`), 2D occupancy auto-placement, and `fr`/`px`/`auto` tracks.
/// Returns 0 on success or -1 on invalid input.
pub export fn craft_native_grid_v2(
    container_ptr: ?*const GridContainerInput,
    col_tracks_ptr: ?[*]const GridTrackInput,
    col_track_count: usize,
    row_tracks_ptr: ?[*]const GridTrackInput,
    row_track_count: usize,
    cells_ptr: ?[*]const GridCellInput,
    cell_count: usize,
    out_frames_ptr: ?[*]Frame,
    out_content_size_ptr: ?*Size,
) c_int {
    const container = container_ptr orelse return -1;
    const out_content = out_content_size_ptr orelse return -1;
    if (cell_count > max_grid_cells or col_track_count > max_grid_tracks or row_track_count > max_grid_rows) return -1;
    if (cell_count > 0 and (cells_ptr == null or out_frames_ptr == null)) return -1;

    const pad_top = finiteNonNegative(container.padding_top);
    const pad_right = finiteNonNegative(container.padding_right);
    const pad_bottom = finiteNonNegative(container.padding_bottom);
    const pad_left = finiteNonNegative(container.padding_left);
    const col_gap = finiteNonNegative(container.column_gap);
    const row_gap = finiteNonNegative(container.row_gap);
    const auto_row_h = finiteNonNegative(container.auto_row_height);

    const avail_w = finiteNonNegative(container.available_width);
    const inner_w = @max(@as(f32, 0), avail_w - pad_left - pad_right);
    const definite_h: ?f32 = if (std.math.isFinite(container.available_height) and container.available_height >= 0)
        @max(@as(f32, 0), container.available_height - pad_top - pad_bottom)
    else
        null;

    const col_count: usize = @max(@as(usize, 1), col_track_count);
    const col_tracks: []const GridTrackInput = if (col_tracks_ptr != null and col_track_count > 0)
        col_tracks_ptr.?[0..col_track_count]
    else
        &[_]GridTrackInput{};
    const row_tracks: []const GridTrackInput = if (row_tracks_ptr != null and row_track_count > 0)
        row_tracks_ptr.?[0..row_track_count]
    else
        &[_]GridTrackInput{};

    if (cell_count == 0) {
        out_content.* = .{ .width = avail_w, .height = pad_top + pad_bottom };
        return 0;
    }

    const cells = cells_ptr.?[0..cell_count];
    const frames = out_frames_ptr.?[0..cell_count];

    var occupied: [max_grid_rows]u32 = @splat(0);
    var placed: [max_grid_cells]PlacedCell = undefined;
    var is_explicit: [max_grid_cells]bool = @splat(false);
    var resolved_rows: usize = row_track_count;

    // Pass 1: Explicit 2D placement (Spatie a1:b2 or col-start/row-start)
    for (cells, 0..) |cell, idx| {
        const has_col = cell.col_start > 0 or cell.col_end > 0;
        const has_row = cell.row_start > 0 or cell.row_end > 0;
        if (!has_col and !has_row) continue;

        is_explicit[idx] = true;
        var c_start: usize = if (cell.col_start > 0) @min(@as(usize, cell.col_start - 1), col_count - 1) else 0;
        var c_span: usize = @max(@as(usize, 1), @as(usize, cell.col_span));
        if (cell.col_end == full_end_sentinel) {
            c_span = col_count - c_start;
        } else if (cell.col_end > 0) {
            const end_idx = @min(@as(usize, cell.col_end - 1), col_count);
            if (cell.col_start == 0) {
                c_start = if (end_idx > c_span) end_idx - c_span else 0;
            } else if (end_idx > c_start) {
                c_span = end_idx - c_start;
            }
        }
        c_span = @min(c_span, col_count - c_start);

        var r_start: usize = if (cell.row_start > 0) @min(@as(usize, cell.row_start - 1), max_grid_rows - 1) else 0;
        var r_span: usize = @max(@as(usize, 1), @as(usize, cell.row_span));
        if (cell.row_end == full_end_sentinel) {
            const target_rows = @max(@as(usize, 1), resolved_rows);
            r_span = if (target_rows > r_start) target_rows - r_start else 1;
        } else if (cell.row_end > 0) {
            const end_idx = @min(@as(usize, cell.row_end - 1), max_grid_rows);
            if (cell.row_start == 0) {
                r_start = if (end_idx > r_span) end_idx - r_span else 0;
            } else if (end_idx > r_start) {
                r_span = end_idx - r_start;
            }
        }
        r_span = @min(r_span, max_grid_rows - r_start);

        placed[idx] = .{ .col = c_start, .col_span = c_span, .row = r_start, .row_span = r_span };
        markRegion(&occupied, c_start, c_span, r_start, r_span);
        resolved_rows = @max(resolved_rows, r_start + r_span);
    }

    // Pass 2: Auto-placement into first free rectangle
    var cursor_row: usize = 0;
    var cursor_col: usize = 0;
    for (cells, 0..) |cell, idx| {
        if (is_explicit[idx]) continue;
        const c_span = @min(@max(@as(usize, 1), @as(usize, cell.col_span)), col_count);
        const r_span = @min(@max(@as(usize, 1), @as(usize, cell.row_span)), max_grid_rows);
        var r: usize = if (container.dense != 0) 0 else cursor_row;
        var c: usize = if (container.dense != 0) 0 else cursor_col;
        var found = false;
        while (r + r_span <= max_grid_rows) : (r += 1) {
            while (c + c_span <= col_count) : (c += 1) {
                if (isRegionFree(&occupied, c, c_span, r, r_span)) {
                    found = true;
                    break;
                }
            }
            if (found) break;
            c = 0;
        }
        if (!found) {
            r = @min(resolved_rows, max_grid_rows - r_span);
            c = 0;
        }
        placed[idx] = .{ .col = c, .col_span = c_span, .row = r, .row_span = r_span };
        markRegion(&occupied, c, c_span, r, r_span);
        resolved_rows = @max(resolved_rows, r + r_span);
        if (container.dense == 0) {
            cursor_row = r;
            cursor_col = c + c_span;
            if (cursor_col >= col_count) {
                cursor_col = 0;
                cursor_row += 1;
            }
        }
    }

    resolved_rows = @max(@as(usize, 1), @min(resolved_rows, max_grid_rows));

    // Pass 3: Measure intrinsic track needs for `auto` tracks
    var col_needs: [max_grid_tracks]f32 = @splat(0);
    var row_needs: [max_grid_rows]f32 = @splat(0);
    for (cells, 0..) |cell, idx| {
        const p = placed[idx];
        const iw = finiteNonNegative(cell.intrinsic_width) + finiteNonNegative(cell.margin_left) + finiteNonNegative(cell.margin_right);
        const ih = finiteNonNegative(cell.intrinsic_height) + finiteNonNegative(cell.margin_top) + finiteNonNegative(cell.margin_bottom);
        if (p.col_span == 1) col_needs[p.col] = @max(col_needs[p.col], iw);
        if (p.row_span == 1) row_needs[p.row] = @max(row_needs[p.row], ih);
    }

    // Pass 4: Solve column and row track sizes
    var col_sizes: [max_grid_tracks]f32 = @splat(0);
    var row_sizes: [max_grid_rows]f32 = @splat(0);
    solveTracks(col_tracks, col_count, inner_w, col_gap, col_needs[0..col_count], 0, col_sizes[0..col_count]);
    solveTracks(row_tracks, resolved_rows, definite_h, row_gap, row_needs[0..resolved_rows], auto_row_h, row_sizes[0..resolved_rows]);

    var col_offsets: [max_grid_tracks]f32 = @splat(0);
    var x_acc: f32 = pad_left;
    for (0..col_count) |c| {
        col_offsets[c] = x_acc;
        x_acc += col_sizes[c] + col_gap;
    }

    var row_offsets: [max_grid_rows]f32 = @splat(0);
    var y_acc: f32 = pad_top;
    for (0..resolved_rows) |r| {
        row_offsets[r] = y_acc;
        y_acc += row_sizes[r] + row_gap;
    }

    // Pass 5: Emit exact bounding frames
    for (cells, 0..) |cell, idx| {
        const p = placed[idx];
        var box_w: f32 = 0;
        for (p.col .. p.col + p.col_span) |c| box_w += col_sizes[c];
        if (p.col_span > 1) box_w += col_gap * @as(f32, @floatFromInt(p.col_span - 1));

        var box_h: f32 = 0;
        for (p.row .. p.row + p.row_span) |r| box_h += row_sizes[r];
        if (p.row_span > 1) box_h += row_gap * @as(f32, @floatFromInt(p.row_span - 1));

        const ml = finiteNonNegative(cell.margin_left);
        const mr = finiteNonNegative(cell.margin_right);
        const mt = finiteNonNegative(cell.margin_top);
        const mb = finiteNonNegative(cell.margin_bottom);
        const avail_cell_w = @max(@as(f32, 0), box_w - ml - mr);
        const avail_cell_h = @max(@as(f32, 0), box_h - mt - mb);

        const j_mode = if (cell.justify_self != 0) cell.justify_self else container.justify_items;
        const a_mode = if (cell.align_self != 0) cell.align_self else container.align_items;

        const w = if (j_mode == 4 or cell.intrinsic_width <= 0) avail_cell_w else @min(avail_cell_w, finiteNonNegative(cell.intrinsic_width));
        const h = if (a_mode == 4 or cell.intrinsic_height <= 0) avail_cell_h else @min(avail_cell_h, finiteNonNegative(cell.intrinsic_height));

        const dx: f32 = switch (j_mode) {
            2 => (avail_cell_w - w) * 0.5,
            3 => avail_cell_w - w,
            else => 0,
        };
        const dy: f32 = switch (a_mode) {
            2 => (avail_cell_h - h) * 0.5,
            3 => avail_cell_h - h,
            else => 0,
        };

        frames[idx] = .{
            .x = col_offsets[p.col] + ml + dx,
            .y = row_offsets[p.row] + mt + dy,
            .width = w,
            .height = h,
        };
    }

    const total_w = if (col_count > 0) (x_acc - col_gap + pad_right) else pad_left + pad_right;
    const total_h = if (resolved_rows > 0) (y_acc - row_gap + pad_bottom) else pad_top + pad_bottom;
    out_content.* = .{ .width = total_w, .height = total_h };
    return 0;
}

test "craft_native_grid_v2 solves Spatie 5x4 bento dashboard coordinates with gaps" {
    const col_tracks: [5]GridTrackInput = @splat(.{});
    const row_tracks: [4]GridTrackInput = @splat(.{});
    // 1920x1080 TV canvas with 80pt H / 60pt V overscan padding and 16pt gaps
    // Inner: 1760x960 -> 5 cols: (1760 - 64)/5 = 339.2; 4 rows: (960 - 48)/4 = 228.0
    const container = GridContainerInput{
        .available_width = 1920,
        .available_height = 1080,
        .padding_top = 60,
        .padding_bottom = 60,
        .padding_left = 80,
        .padding_right = 80,
        .column_gap = 16,
        .row_gap = 16,
    };
    const cells = [_]GridCellInput{
        // a1:b1 -> col 1..3, row 1..2
        .{ .col_start = 1, .col_end = 3, .row_start = 1, .row_end = 2 },
        // c1:e2 -> col 3..6, row 1..3
        .{ .col_start = 3, .col_end = 6, .row_start = 1, .row_end = 3 },
        // a2:b3 -> col 1..3, row 2..4
        .{ .col_start = 1, .col_end = 3, .row_start = 2, .row_end = 4 },
        // e3:e4 -> col 5..6, row 3..5
        .{ .col_start = 5, .col_end = 6, .row_start = 3, .row_end = 5 },
    };
    var frames: [4]Frame = undefined;
    var content_size: Size = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_grid_v2(&container, &col_tracks, col_tracks.len, &row_tracks, row_tracks.len, &cells, cells.len, &frames, &content_size));

    // a1:b1 spans 2 cols + 1 gap = 339.2*2 + 16 = 694.4, height = 228
    try std.testing.expectApproxEqAbs(@as(f32, 80.0), frames[0].x, 0.01);
    try std.testing.expectApproxEqAbs(@as(f32, 60.0), frames[0].y, 0.01);
    try std.testing.expectApproxEqAbs(@as(f32, 694.4), frames[0].width, 0.05);
    try std.testing.expectApproxEqAbs(@as(f32, 228.0), frames[0].height, 0.05);

    // c1:e2 spans 3 cols + 2 gaps = 1049.6, 2 rows + 1 gap = 472.0
    try std.testing.expectApproxEqAbs(@as(f32, 80.0 + 2 * (339.2 + 16.0)), frames[1].x, 0.05);
    try std.testing.expectApproxEqAbs(@as(f32, 1049.6), frames[1].width, 0.05);
    try std.testing.expectApproxEqAbs(@as(f32, 472.0), frames[1].height, 0.05);

    // e3:e4 starts at col 5, row 3
    try std.testing.expectApproxEqAbs(@as(f32, 60.0 + 2 * (228.0 + 16.0)), frames[3].y, 0.05);
    try std.testing.expectApproxEqAbs(@as(f32, 472.0), frames[3].height, 0.05);
}

test "craft_native_grid_v2 solves mixed px, fr, and auto tracks with auto-placement around explicit cells" {
    const col_tracks = [_]GridTrackInput{
        .{ .kind = @intFromEnum(GridTrackKind.px), .value = 200 },
        .{ .kind = @intFromEnum(GridTrackKind.fr), .value = 2 },
        .{ .kind = @intFromEnum(GridTrackKind.fr), .value = 1 },
    };
    const row_tracks = [_]GridTrackInput{
        .{ .kind = @intFromEnum(GridTrackKind.auto), .value = 0 },
        .{ .kind = @intFromEnum(GridTrackKind.fr), .value = 1 },
    };
    const container = GridContainerInput{
        .available_width = 820, // 820 - 20 gaps = 800 -> 200px, 400px (2fr), 200px (1fr)
        .available_height = 510, // 510 - 10 gap = 500 -> row0=80 (auto), row1=420 (1fr)
        .column_gap = 10,
        .row_gap = 10,
    };
    const cells = [_]GridCellInput{
        // Explicit top-left cell with intrinsic height 80
        .{ .col_start = 1, .col_end = 2, .row_start = 1, .row_end = 2, .intrinsic_height = 80 },
        // Auto-placed -> should land in col 2, row 1 (width 400, height 80)
        .{ .intrinsic_height = 40 },
        // Full-row span -> should land on row 2 spanning all 3 cols
        .{ .col_start = 1, .col_end = full_end_sentinel, .row_start = 2, .row_end = 3 },
    };
    var frames: [3]Frame = undefined;
    var content_size: Size = undefined;
    try std.testing.expectEqual(@as(c_int, 0), craft_native_grid_v2(&container, &col_tracks, col_tracks.len, &row_tracks, row_tracks.len, &cells, cells.len, &frames, &content_size));

    try std.testing.expectApproxEqAbs(@as(f32, 200.0), frames[0].width, 0.01);
    try std.testing.expectApproxEqAbs(@as(f32, 80.0), frames[0].height, 0.01);
    try std.testing.expectApproxEqAbs(@as(f32, 210.0), frames[1].x, 0.01);
    try std.testing.expectApproxEqAbs(@as(f32, 400.0), frames[1].width, 0.01);
    try std.testing.expectApproxEqAbs(@as(f32, 90.0), frames[2].y, 0.01);
    try std.testing.expectApproxEqAbs(@as(f32, 820.0), frames[2].width, 0.01);
    try std.testing.expectApproxEqAbs(@as(f32, 420.0), frames[2].height, 0.01);
}
