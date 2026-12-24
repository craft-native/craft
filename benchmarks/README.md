# Craft Benchmarks

Hello World benchmarks comparing **Craft**, **Electron**, **Tauri**, **Electrobun**, and **React Native macOS** using [Bun](https://bun.sh) and [Mitata](https://github.com/evanwashere/mitata).

All five frameworks render the same Hello World content. No synthetic simulations — every measurement comes from real processes, real binaries, and real serialization.

## Quick Start

```bash
cd benchmarks
bun install

# Set up frameworks
bun run setup

# Run the full suite
bun run bench
```

## Results

Measured on Apple M3 Pro, macOS:

### Startup Time

`startup.bench.ts` reports **both** bare window creation (`--benchmark`) and realistic full-load timing (`--benchmark-load`, which installs the native bridge and waits for WebKit `didFinishNavigation` / first paint so it is directly comparable to Electron's `did-finish-load`):

| Framework | Mode | Method |
|-----------|------|--------|
| **Craft (window ready)** | `--benchmark` | Bare window creation, skips bridge setup, prints `"ready"`, exits immediately (~168 ms p50 baseline) |
| **Craft (full load)** | `--benchmark-load` | Full window + native bridge + HTML load, exits on `didFinishNavigation` / first paint |
| React Native | `BENCHMARK=1` | Auto-quit after `applicationDidFinishLaunching` + 100ms (~243 ms p50) |
| Electrobun | `BENCHMARK=1` | Auto-quit after window creation + 50ms (~246 ms p50) |
| Tauri | `BENCHMARK=1` | Auto-quit after setup + 50ms event loop (~259 ms p50) |
| Electron | `BENCHMARK=1` | Auto-quit after `did-finish-load` (~412 ms p50) |

> Run `bun run bench:startup` on your target machine to record live `--benchmark` vs `--benchmark-load` timings side by side.

### Bundle Size

`size.bench.ts` measures both the **bare Craft binary** and a **real single-binary bundled JS/TS app** (`craft.json` + HTML + minified `craft-native/client` bundle). Craft's binary size depends directly on the Zig optimization profile:

| Build / Framework | Optimization Profile | Typical Binary / Distributable Size | Notes |
|-------------------|----------------------|-------------------------------------|-------|
| **Craft (`ReleaseSmall`, lean)** | `zig build -Doptimize=ReleaseSmall -Djs-runtime=false` (stripped) | ~1.1 MB | Minimal production WebView/menubar binary without embedded `zig-js` |
| **Craft (`ReleaseSmall`, default)** | `zig build -Doptimize=ReleaseSmall` (stripped) | ~10.65 MB | Includes Craft's first-party `zig-js` runtime (`-Djs-runtime=true`, default) |
| **Craft (`ReleaseSafe`, default)** | `zig build -Doptimize=ReleaseSafe` (CI tracked) | ~13.9 MB | Includes runtime safety checks and `zig-js`; gated by `binary-size.yml` (<16 MB) |
| **Craft (bundled TS app)** | Native binary + `craft.json` + HTML + minified `craft-native/client` JS | Binary + ~13 KB tree-shaken JS | Real distributable JS/TS single-binary app |
| Tauri | `cargo build --release` | ~7.69 MB | Rust binary + frontend assets |
| React Native macOS | Xcode Release | ~21.63 MB | React Native macOS `.app` bundle |
| Electrobun | `electrobun build` | ~60.12 MB | 131 KB launcher + Bun runtime `.app` bundle |
| Electron | Production package | ~392.37 MB | Chromium + Node.js runtime + app |

> Historical reference numbers above reflect the macOS arm64 baseline; always run `bun run bench:size` after changing native bridge modules or `craft-native/client` exports to get exact measurements on your current commit.

### Process Memory (RSS)

Measured as total RSS across the entire process tree (parent + child processes).

| Framework | Median RSS |
|-----------|-----------|
| **Craft** | **86 MB** |
| Tauri | 106 MB |
| React Native | 109 MB |
| Electrobun | 148 MB |
| Electron | 369 MB |

Craft uses **1.2x** less memory than Tauri, **1.3x** less than React Native, **1.7x** less than Electrobun, and **4.3x** less than Electron.

### IPC Protocol Overhead

All four use JSON serialization — this measures the overhead of each framework's message envelope format.

| Framework | Single message | 1k messages |
|-----------|---------------|-------------|
| **Craft** | **532 ns** | **221 us** |
| Electrobun | 760 ns | 257 us |
| Tauri | 778 ns | 302 us |
| Electron | 837 ns | 333 us |

Craft's minimal envelope is **1.4x** faster than Electrobun, **1.5x** faster than Tauri, and **1.6x** faster than Electron.

### Compiled Native Engine & Shared Layout (Apple M2 Pro)

Real compiled benchmarks of Craft's shipped Swift mutation engine (`CraftNativeMutation.swift`), Android Kotlin mutation engine (`CraftNativeMutation.kt`), AppKit renderer (`CraftMacRenderer.swift`), and shared Zig flexbox/grid solver (`native_layout.zig`):

| Benchmark | Result (p50) | Notes |
|-----------|-------------|-------|
| `CraftNativeMutationDocument.apply(updateNode)` (Swift, 1 of 5,000 rows) | **5.96 µs** | Flat O(1) across 100 / 1,000 / 5,000 rows (**3,317x** faster than full `replace`) |
| `CraftNativeMutationDocument.apply(updateNode)` (Kotlin, 1 of 5,000 rows) | **0.21 µs** | Single-slot field-level CoW staging (**9,779x** faster than full `replace`) |
| `CraftNativeMutationDocument.apply(create+insert+remove)` (Kotlin, 1,000 rows) | **5.42 µs** | O(1) incremental reachability tracking (**32.7x** faster than full-tree DFS) |
| `CraftNativeMutationDocument.apply(replaceChildren)` (Kotlin, 1,000-row reorder) | **48.63 µs** | Zero-copy parent child swap + cached ancestor guard (**4.0x** faster) |
| `CraftMacRenderer.update` (1 of 1,000 rows, real AppKit) | **436.9 µs** | **179.4x** faster than full 1,000-row AppKit `render` (`78.4 ms`) |
| `native_layout.zig` `craft_native_layout_tree_v5` (32 / 1,000 flex nodes) | **3.0 µs / 52.0 µs** | Stack scratch buffers (zero `mmap` syscalls) + closed-form flex fast-path |
| `native_layout.zig` `craft_native_flex_row_justified` (1,000 items) | **10.0 µs** | Single-pass closed-form grow/shrink when unbounded |
| `native_layout.zig` `craft_native_grid_v2` (64 / 256 cells, 4 cols) | **1.0 µs / 4.0 µs** | Stack-allocated 2D occupancy grid solver |

## What's Measured

| Benchmark | File | What it measures | Method |
|-----------|------|-----------------|--------|
| **Bundle Size** | `size.bench.ts` | Bare binary (`ReleaseSmall` vs `ReleaseSafe`) + bundled JS/TS Craft app (`craft.json` + `craft-native/client`) + competitors | `fs.statSync` + `Bun.build --minify` + recursive `dirSize` |
| **IPC Overhead** | `ipc.bench.ts` | JSON serialization with each framework's message format | mitata micro-benchmark |
| **Native mutations** | `native-mutations.bench.ts` | Full-tree `RENDER` vs one-node `MUTATE` bridge work | JSON parsing + retained-tree reconciliation |
| **Shared native layout** | `native-layout.bench.ts` | Real Zig `native_layout.zig` flex tree, flex row, and 2D CSS Grid C ABI | `zig build-exe -O ReleaseFast` |
| **Compiled Android mutation** | `native-android.bench.ts` | Real Kotlin `CraftNativeMutationDocument` (`replace`, `updateNode`, `replaceChildren`, `create+insert+remove`, wrapper checks) | Gradle + Kotlin compiler (`org.json`) |
| **Compiled native engine** | `native-renderer.bench.ts` | Real Swift `CraftNativeMutationDocument` + AppKit `CraftMacRenderer` + Zig layout ABI (macOS) | `swiftc -O` + `zig build-lib -O ReleaseFast` |
| **Memory** | `memory.bench.ts` | RSS of entire process tree after 3s stabilization | `ps -o rss=` across all child PIDs |
| **Startup** | `startup.bench.ts` | Cold-start time for bare window creation (`--benchmark`) and full navigation/first-paint load (`--benchmark-load`) | `performance.now()` across 10 iterations |
| **Binary load** | `binary-load-ab.ts` | Process spawn, dynamic linking and argument parsing — **not** window startup | p50 of interleaved A/B runs of two binaries on one machine |

## Run Individual Benchmarks

```bash
bun run bench:size      # Bundle/binary size comparison (bare + bundled JS/TS app)
bun run bench:ipc       # IPC protocol micro-benchmarks
bun run bench:native-mutations # Native STX full-tree vs mutation updates
bun run bench:native-layout    # Shared Zig native_layout.zig flexbox & grid solver
bun run bench:native-android   # Compiled Kotlin CraftNativeMutation engine (Gradle)
bun run bench:native-renderer  # Compiled Swift mutation engine + AppKit renderer (macOS)
bun run bench:memory    # Process memory (RSS)
bun run bench:startup   # Startup time (--benchmark and --benchmark-load)
bun run bench:load --base <binary> --head <binary>   # A/B binary load time
```

The native-mutation benchmark compares the shared bridge work for a full
`RENDER` message against a versioned `MUTATE` batch that changes one retained
node. It reports wire bytes and measures JSON parsing plus retained-tree
reconciliation at 100, 1,000, and 10,000 nodes. The 10,000-node case complements
the platform tests that assert `UICollectionView` and `RecyclerView` recycle
rows rather than materializing the full list. Platform widget drawing is
intentionally excluded because UIKit and Android timings are not comparable on
one machine.

## What CI gates on

`binary-load-ab.ts`, and only that one. It needs no display, so it is the only
benchmark here that can run on a CI runner honestly.

It compares two binaries **interleaved on the same runner**, rather than a
measurement against a number recorded elsewhere. That matters more than it
sounds: on one unchanging binary this measurement reads p50 22.9ms, p95
38.8ms, max 65.6ms, and comparing a mean-of-5 against a stored baseline swung
22ms to 32ms — a 45% spread, through a gate that fired at 20%. Interleaving
brought the same experiment to 3.5% worst case.

`startup.bench.ts` measures the thing people actually mean by startup — window,
webview, first paint — and needs a display, so it is run by hand rather than
gated.

## Hello World Apps

Each framework runs the same minimal Hello World content:

```
apps/
├── hello.html                      # Shared HTML for Craft/Electron/Tauri
├── craft.ts                        # Craft: CraftApp + show()
├── electron/
│   ├── main.js                     # Electron: BrowserWindow + did-finish-load
│   └── package.json
├── tauri/
│   ├── src/index.html
│   └── src-tauri/
│       ├── src/main.rs             # Tauri: Builder + setup()
│       ├── Cargo.toml
│       └── tauri.conf.json
├── electrobun/
│   ├── src/bun/index.ts            # Electrobun: BrowserWindow + data URI
│   ├── electrobun.config.ts
│   └── package.json
└── react-native-macos/
    ├── App.tsx                     # React Native: View + Text
    └── macos/
        └── RNMacBench-macOS/
            └── AppDelegate.mm      # Benchmark auto-quit support
```

## Fairness Notes

- **IPC**: All benchmarks do `JSON.stringify` + `JSON.parse`. The only variable is the message envelope structure each framework uses. Craft does NOT get a free pass — it uses the same serialization mechanism. Electrobun uses `{type, id, method, params}` request / `{type, id, success, payload}` response envelopes.
- **Memory**: RSS is measured for the **entire process tree**, not just the main process. This is critical for Electron which spawns renderer + GPU helper processes, and Electrobun which also uses helper processes.
- **Startup**: Craft exposes two explicit modes so comparisons stay honest: `--benchmark` measures bare window creation (skipping bridge injection and page navigation wait), while `--benchmark-load` installs the bridge and waits for `didFinishNavigation` / first paint (comparable to Electron's `did-finish-load`). Tauri quits ~50ms after `setup()`, Electrobun quits ~50ms after window creation, and React Native quits ~100ms after `applicationDidFinishLaunching`.
- **Size**: Measures actual files on disk. Craft reports both the bare binary (`ReleaseSmall` vs `ReleaseSafe`) and a real bundled JS/TS app (`craft.json` + HTML + minified `craft-native/client` JS). Tauri uses `cargo build --release`. React Native uses xcodebuild Release configuration. Electron's size includes the full Chromium + Node.js runtime.

## Prerequisites

| Framework | Required | Install |
|-----------|----------|---------|
| **Craft** | Zig binary | `bun run setup` (builds automatically) |
| **Electron** | npm package | `cd benchmarks/apps/electron && bun install` |
| **Tauri** | Rust binary | `cd benchmarks/apps/tauri/src-tauri && cargo build --release` |
| **Electrobun** | Bun package | `cd benchmarks/apps/electrobun && bun install && npx electrobun build` |
| **React Native** | Xcode build | See setup instructions in `apps/react-native-macos/` |

Benchmarks gracefully skip any framework that isn't installed.
