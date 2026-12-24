#!/usr/bin/env bun

/**
 * Shared Zig Native Layout Engine Benchmark
 *
 * Compiles and benchmarks the actual shipped `packages/zig/src/native_layout.zig`
 * solver (shared across iOS, Android, macOS, and tvOS) at `-O ReleaseFast`:
 *   - `craft_native_layout_tree_v5` full-tree layout (32, 256, and 1,000 nodes)
 *   - `craft_native_flex_row_justified` flex grow/shrink distribution (16, 100, 1,000 items)
 *   - `craft_native_grid_v2` 2D weighted CSS Grid solver (16, 64, 256 cells)
 *   - Tree-mode `layoutGrid` via `craft_native_layout_tree_v5` (16 and 128 cells)
 *
 * Works cross-platform on macOS, Linux, and Windows whenever Zig is available.
 */
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import { header } from './utils'

const ROOT = resolve(import.meta.dir, '..')

header('Shared Native Layout Engine (packages/zig/src/native_layout.zig)')

const zig = process.env.CRAFT_ZIG || 'zig'
if (!Bun.which(zig)) {
  console.log(`  Skipping: requires ${zig} in PATH.\n`)
  process.exit(0)
}

const zigDriver = String.raw`const std = @import("std");
const nl = @import("native_layout");

fn monotonicNs() i128 {
    var ts: std.c.timespec = undefined;
    _ = std.c.clock_gettime(.MONOTONIC, &ts);
    return @as(i128, ts.sec) * 1_000_000_000 + ts.nsec;
}

const Stats = struct {
    p50_ns: u64,
    avg_ns: u64,
    min_ns: u64,
};

fn measure(allocator: std.mem.Allocator, warmup: usize, iterations: usize, comptime body: anytype, ctx: anytype) !Stats {
    for (0..warmup) |_| body(ctx);
    const samples = try allocator.alloc(u64, iterations);
    defer allocator.free(samples);
    var total: u64 = 0;
    for (0..iterations) |i| {
        const start = monotonicNs();
        body(ctx);
        const diff = monotonicNs() - start;
        const ns: u64 = if (diff > 0) @intCast(diff) else 0;
        samples[i] = ns;
        total += ns;
    }
    std.mem.sort(u64, samples, {}, std.sort.asc(u64));
    return .{
        .p50_ns = samples[samples.len / 2],
        .avg_ns = total / iterations,
        .min_ns = samples[0],
    };
}

fn printRow(label: []const u8, s: Stats) void {
    const p50_us = @as(f64, @floatFromInt(s.p50_ns)) / 1000.0;
    const avg_us = @as(f64, @floatFromInt(s.avg_ns)) / 1000.0;
    const min_us = @as(f64, @floatFromInt(s.min_ns)) / 1000.0;
    std.debug.print("  {s: <44} p50 {d: >8.2} us   avg {d: >8.2} us   min {d: >8.2} us\n", .{ label, p50_us, avg_us, min_us });
}

fn defaultStyle() nl.LayoutStyleInputV5 {
    const nan = std.math.nan(f32);
    return .{
        .direction = 1, // column
        .width = nan,
        .height = nan,
        .intrinsic_width = nan,
        .intrinsic_height = nan,
        .baseline = nan,
        .aspect_ratio = nan,
        .flex_basis = nan,
        .flex_grow = 0,
        .flex_shrink = 0,
        .min_width = nan,
        .max_width = nan,
        .min_height = nan,
        .max_height = nan,
        .gap = 4,
        .justify_content = 0,
        .align_items = 3, // stretch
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
        .grid_auto_rows = nan,
        .grid_rows = 0,
    };
}

fn makeFlatTree(allocator: std.mem.Allocator, child_count: usize, is_grid: bool) ![]nl.LayoutNodeInputV5 {
    const total = child_count + 1;
    const nodes = try allocator.alloc(nl.LayoutNodeInputV5, total);
    var root_style = defaultStyle();
    root_style.padding_top = 8;
    root_style.padding_bottom = 8;
    root_style.padding_left = 12;
    root_style.padding_right = 12;
    if (is_grid) {
        root_style.grid = 1;
        root_style.grid_columns = 4;
        root_style.row_gap = 8;
        root_style.column_gap = 8;
    }
    nodes[0] = .{ .style = root_style, .first_child = 1, .child_count = @intCast(child_count) };
    for (0..child_count) |i| {
        var child = defaultStyle();
        child.height = 24;
        child.intrinsic_width = 120;
        child.intrinsic_height = 24;
        if (!is_grid) {
            child.flex_grow = if (i % 4 == 0) 1 else 0;
            child.flex_shrink = 1;
        }
        nodes[i + 1] = .{ .style = child, .first_child = 0, .child_count = 0 };
    }
    return nodes;
}

pub fn main() !void {
    const allocator = std.heap.c_allocator;
    var sink: f32 = 0;

    std.debug.print("1. craft_native_layout_tree_v5 (flex tree layout):\n", .{});
    inline for (.{
        .{ "tree_v5 32 nodes (flex)", 31, 4000 },
        .{ "tree_v5 256 nodes (flex)", 255, 1000 },
        .{ "tree_v5 1000 nodes (flex)", 999, 300 },
    }) |cfg| {
        const nodes = try makeFlatTree(allocator, cfg[1], false);
        defer allocator.free(nodes);
        const frames = try allocator.alloc(nl.Frame, nodes.len);
        defer allocator.free(frames);
        const Ctx = struct { nodes: []const nl.LayoutNodeInputV5, frames: []nl.Frame, sink: *f32 };
        const ctx = Ctx{ .nodes = nodes, .frames = frames, .sink = &sink };
        const stats = try measure(allocator, 20, cfg[2], struct {
            fn run(c: Ctx) void {
                const rc = nl.craft_native_layout_tree_v5(640, 800, c.nodes.ptr, c.nodes.len, c.frames.ptr, c.frames.len);
                if (rc != 0) @panic("tree layout failed");
                c.sink.* += c.frames[c.frames.len - 1].y;
            }
        }.run, ctx);
        printRow(cfg[0], stats);
    }

    std.debug.print("\n2. craft_native_layout_tree_v5 (equal-track grid layout):\n", .{});
    inline for (.{
        .{ "tree_v5 grid 16 cells", 16, 4000 },
        .{ "tree_v5 grid 128 cells", 128, 1500 },
    }) |cfg| {
        const nodes = try makeFlatTree(allocator, cfg[1], true);
        defer allocator.free(nodes);
        const frames = try allocator.alloc(nl.Frame, nodes.len);
        defer allocator.free(frames);
        const Ctx = struct { nodes: []const nl.LayoutNodeInputV5, frames: []nl.Frame, sink: *f32 };
        const ctx = Ctx{ .nodes = nodes, .frames = frames, .sink = &sink };
        const stats = try measure(allocator, 20, cfg[2], struct {
            fn run(c: Ctx) void {
                const rc = nl.craft_native_layout_tree_v5(640, 800, c.nodes.ptr, c.nodes.len, c.frames.ptr, c.frames.len);
                if (rc != 0) @panic("grid tree layout failed");
                c.sink.* += c.frames[c.frames.len - 1].y;
            }
        }.run, ctx);
        printRow(cfg[0], stats);
    }

    std.debug.print("\n3. craft_native_flex_row_justified (grow/shrink solver):\n", .{});
    inline for (.{
        .{ "flex_row_justified 16 items (grow)", 16, 10000, 1200.0 },
        .{ "flex_row_justified 100 items (grow)", 100, 3000, 8000.0 },
        .{ "flex_row_justified 1000 items (grow)", 1000, 400, 80000.0 },
        .{ "flex_row_justified 1000 items (shrink)", 1000, 400, 12000.0 },
    }) |cfg| {
        const items = try allocator.alloc(nl.FlexItem, cfg[1]);
        defer allocator.free(items);
        const widths = try allocator.alloc(f32, cfg[1]);
        defer allocator.free(widths);
        const positions = try allocator.alloc(f32, cfg[1]);
        defer allocator.free(positions);
        for (items, 0..) |*it, i| {
            it.* = .{
                .basis = 40,
                .grow = if (i % 2 == 0) 1 else 2,
                .shrink = 1,
                .min = -1,
                .max = -1,
                .margin_start = 2,
                .margin_end = 2,
            };
        }
        const Ctx = struct { items: []const nl.FlexItem, widths: []f32, positions: []f32, avail: f32, sink: *f32 };
        const ctx = Ctx{ .items = items, .widths = widths, .positions = positions, .avail = cfg[3], .sink = &sink };
        const stats = try measure(allocator, 30, cfg[2], struct {
            fn run(c: Ctx) void {
                const rc = nl.craft_native_flex_row_justified(c.avail, 4, 3, c.items.ptr, c.items.len, c.widths.ptr, c.positions.ptr);
                if (rc != 0) @panic("flex row failed");
                c.sink.* += c.positions[c.items.len - 1];
            }
        }.run, ctx);
        printRow(cfg[0], stats);
    }

    std.debug.print("\n4. craft_native_grid_v2 (2D CSS Grid solver):\n", .{});
    inline for (.{
        .{ "grid_v2 16 cells (4 cols)", 16, 4000 },
        .{ "grid_v2 64 cells (4 cols)", 64, 2000 },
        .{ "grid_v2 256 cells (4 cols)", 256, 600 },
    }) |cfg| {
        const tracks = [_]nl.GridTrackInput{
            .{ .kind = 0, .value = 1, .min_px = 0, .max_px = 0 },
            .{ .kind = 0, .value = 2, .min_px = 0, .max_px = 0 },
            .{ .kind = 1, .value = 120, .min_px = 0, .max_px = 0 },
            .{ .kind = 0, .value = 1, .min_px = 0, .max_px = 0 },
        };
        const cells = try allocator.alloc(nl.GridCellInput, cfg[1]);
        defer allocator.free(cells);
        const frames = try allocator.alloc(nl.Frame, cfg[1]);
        defer allocator.free(frames);
        for (cells, 0..) |*cell, i| {
            cell.* = .{
                .col_start = 0,
                .col_end = 0,
                .col_span = if (i % 9 == 0) 2 else 1,
                .row_start = 0,
                .row_end = 0,
                .row_span = 1,
                .intrinsic_width = 80,
                .intrinsic_height = 28,
                .margin_top = 0,
                .margin_right = 0,
                .margin_bottom = 0,
                .margin_left = 0,
                .justify_self = 0,
                .align_self = 0,
            };
        }
        const container = nl.GridContainerInput{
            .available_width = 800,
            .available_height = std.math.nan(f32),
            .padding_top = 8,
            .padding_right = 8,
            .padding_bottom = 8,
            .padding_left = 8,
            .column_gap = 8,
            .row_gap = 8,
            .auto_row_height = 32,
            .justify_items = 4,
            .align_items = 4,
            .dense = 0,
        };
        const Ctx = struct {
            container: *const nl.GridContainerInput,
            tracks: []const nl.GridTrackInput,
            cells: []const nl.GridCellInput,
            frames: []nl.Frame,
            sink: *f32,
        };
        const ctx = Ctx{ .container = &container, .tracks = &tracks, .cells = cells, .frames = frames, .sink = &sink };
        const stats = try measure(allocator, 20, cfg[2], struct {
            fn run(c: Ctx) void {
                var content: nl.Size = undefined;
                const rc = nl.craft_native_grid_v2(c.container, c.tracks.ptr, c.tracks.len, null, 0, c.cells.ptr, c.cells.len, c.frames.ptr, &content);
                if (rc != 0) @panic("grid_v2 failed");
                c.sink.* += content.height;
            }
        }.run, ctx);
        printRow(cfg[0], stats);
    }

    if (sink == -123456.789) std.debug.print("{d}\n", .{sink});
    std.debug.print("\n", .{});
}
`

const workDir = mkdtempSync(join(tmpdir(), 'craft-layout-bench-'))
try {
  const driverPath = join(workDir, 'bench.zig')
  const exePath = join(workDir, process.platform === 'win32' ? 'layout-bench.exe' : 'layout-bench')
  writeFileSync(driverPath, zigDriver)

  console.log('  Compiling packages/zig/src/native_layout.zig (-O ReleaseFast)...\n')

  const build = Bun.spawnSync({
    cmd: [
      zig,
      'build-exe',
      '-O',
      'ReleaseFast',
      '-lc',
      '--dep',
      'native_layout',
      `-Mroot=${driverPath}`,
      `-Mnative_layout=${join(ROOT, 'packages/zig/src/native_layout.zig')}`,
      `-femit-bin=${exePath}`,
    ],
    cwd: ROOT,
    stdout: 'pipe',
    stderr: 'pipe',
  })
  if (build.exitCode !== 0) {
    console.error('Failed to compile native_layout benchmark:')
    console.error(new TextDecoder().decode(build.stderr))
    process.exit(1)
  }

  const run = Bun.spawnSync({
    cmd: [exePath],
    cwd: ROOT,
    stdout: 'inherit',
    stderr: 'inherit',
  })
  if (run.exitCode !== 0) {
    process.exit(run.exitCode)
  }
}
finally {
  rmSync(workDir, { recursive: true, force: true })
}
