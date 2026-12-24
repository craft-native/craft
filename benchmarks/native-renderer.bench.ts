#!/usr/bin/env bun

/**
 * Compiled Native Engine Benchmark (Swift + AppKit + Zig Layout ABI)
 *
 * Benchmarks the actual shipped native sources rather than JS simulations:
 *   1. CraftNativeMutationDocument (shared by iOS, macOS, and tvOS):
 *      - Full-tree replace(with:) import at 100, 1,000, and 5,000 nodes
 *      - Single-node O(1) updateNode mutation at 100, 1,000, and 5,000 nodes
 *      - Structural createNode + insertChild + removeNode round-trip
 *      - Targeted node(id) read vs full document materialization
 *   2. CraftMacRenderer (real AppKit view hierarchy + Zig layout ABI):
 *      - Full render(document) vs targeted single-leaf update([id]) at 100, 500, and 1,000 nodes
 *      - Batch multi-target update with duplicate/ancestor deduplication
 *
 * Skips cleanly on non-macOS hosts where AppKit / swiftc are unavailable.
 */
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import { header } from './utils'

const ROOT = resolve(import.meta.dir, '..')

header('Compiled Native Engine (CraftNativeMutation + CraftMacRenderer)')

if (process.platform !== 'darwin') {
  console.log('  Skipping: compiled Swift + AppKit benchmark requires macOS.\n')
  process.exit(0)
}

function commandExists(cmd: string): boolean {
  const probe = Bun.spawnSync({ cmd: ['which', cmd], stdout: 'pipe', stderr: 'pipe' })
  return probe.exitCode === 0
}

const zig = process.env.CRAFT_ZIG || 'zig'
if (!commandExists('swiftc') || !commandExists(zig)) {
  console.log(`  Skipping: requires both swiftc and ${zig} in PATH.\n`)
  process.exit(0)
}

const swiftDriver = String.raw`import AppKit
import Foundation

final class BenchNetwork: CraftMacImageTransport {
    let session = URLSession.shared
    func request(_ options: [String: Any]) -> URLRequest? { nil }
    func resume(_ task: URLSessionTask) {}
    func cleanupRedirectState(for taskIdentifier: Int) {}
}

final class CraftMacRuntime {
    var errors: [String] = []
    let network = BenchNetwork()
    func event(_ handler: String?, payload: [String: Any]) {}
    func send(_ type: String, _ payload: [String: Any], correlation: String? = nil) {}
}

@main struct NativeRendererBench {
    static func node(
        _ id: String,
        _ type: String = "View",
        _ style: [String: Any] = [:],
        _ children: [Any] = [],
        props: [String: Any] = [:]
    ) -> [String: Any] {
        ["id": id, "type": type, "style": style, "props": props, "children": children, "events": [String: String]()]
    }

    static func makeListTree(count: Int, rootId: String = "bench-root") -> [String: Any] {
        var rows: [Any] = []
        rows.reserveCapacity(count)
        for index in 0..<count {
            rows.append(node(
                "row-\(index)",
                "View",
                ["height": 24, "flexDirection": "row", "paddingHorizontal": 8],
                [node("row-\(index)-label", "Text", ["height": 20], ["Item \(index)"], props: ["text": "Item \(index)"])]
            ))
        }
        return node(rootId, "View", ["flexGrow": 1, "flexDirection": "column"], [
            node("list-root", "View", ["flexDirection": "column"], rows)
        ])
    }

    struct Stats {
        let p50Us: Double
        let avgUs: Double
        let minUs: Double
        let iterations: Int
    }

    static func measure(warmup: Int, iterations: Int, _ body: () -> Void) -> Stats {
        for _ in 0..<warmup { body() }
        var samples: [Double] = []
        samples.reserveCapacity(iterations)
        var total = 0.0
        for _ in 0..<iterations {
            let start = CFAbsoluteTimeGetCurrent()
            body()
            let us = (CFAbsoluteTimeGetCurrent() - start) * 1_000_000.0
            samples.append(us)
            total += us
        }
        samples.sort()
        let p50 = samples[samples.count / 2]
        return Stats(p50Us: p50, avgUs: total / Double(iterations), minUs: samples[0], iterations: iterations)
    }

    static func fmtUs(_ us: Double) -> String {
        if us >= 1000.0 { return String(format: "%8.2f ms", us / 1000.0) }
        return String(format: "%8.2f us", us)
    }

    static func printRow(_ label: String, _ stats: Stats, note: String = "") {
        let padded = label.padding(toLength: 42, withPad: " ", startingAt: 0)
        let suffix = note.isEmpty ? "" : "  (\(note))"
        print("  \(padded) p50 \(fmtUs(stats.p50Us))   avg \(fmtUs(stats.avgUs))   min \(fmtUs(stats.minUs))\(suffix)")
    }

    static func main() {
        _ = NSApplication.shared

        print("1. CraftNativeMutationDocument (shared iOS / macOS / tvOS engine):")
        for count in [100, 1000, 5000] {
            let tree = makeListTree(count: count)
            let replaceIters = count >= 5000 ? 8 : (count >= 1000 ? 20 : 80)
            let replaceStats = measure(warmup: 2, iterations: replaceIters) {
                let doc = CraftNativeMutationDocument()
                doc.replace(with: tree)
            }
            printRow("replace(with:) \(count) rows", replaceStats)

            let doc = CraftNativeMutationDocument()
            doc.replace(with: tree)
            var rev = 0
            let targetId = "row-\(count - 1)-label"
            let mutateStats = measure(warmup: 20, iterations: 400) {
                rev += 1
                let payload: [String: Any] = [
                    "version": 1,
                    "batchId": "b-\(rev)",
                    "baseRevision": rev - 1,
                    "revision": rev,
                    "operations": [[
                        "op": "updateNode",
                        "id": targetId,
                        "patch": ["props": ["text": "Updated \(rev)"], "children": ["Updated \(rev)"]],
                    ]],
                ]
                _ = try! doc.apply(payload)
            }
            let speedup = String(format: "%.0fx faster than replace", replaceStats.p50Us / max(mutateStats.p50Us, 0.01))
            printRow("apply(updateNode) 1 of \(count) rows", mutateStats, note: speedup)

            if count == 1000 {
                let structDoc = CraftNativeMutationDocument()
                structDoc.replace(with: tree)
                var sRev = 0
                let structStats = measure(warmup: 5, iterations: 40) {
                    sRev += 1
                    let addPayload: [String: Any] = [
                        "version": 1,
                        "batchId": "add-\(sRev)",
                        "baseRevision": sRev - 1,
                        "revision": sRev,
                        "operations": [
                            ["op": "createNode", "id": "ephemeral-\(sRev)", "node": ["type": "Text", "children": ["Temp"]]],
                            ["op": "insertChild", "parentId": "list-root", "childId": "ephemeral-\(sRev)", "index": count],
                        ],
                    ]
                    _ = try! structDoc.apply(addPayload)
                    sRev += 1
                    let removePayload: [String: Any] = [
                        "version": 1,
                        "batchId": "rm-\(sRev)",
                        "baseRevision": sRev - 1,
                        "revision": sRev,
                        "operations": [
                            ["op": "removeNode", "id": "ephemeral-\(sRev - 1)"],
                        ],
                    ]
                    _ = try! structDoc.apply(removePayload)
                }
                printRow("apply(create+insert+remove) 1000 rows", structStats)

                let leafRead = measure(warmup: 20, iterations: 500) {
                    _ = doc.node(targetId)
                }
                let fullRead = measure(warmup: 3, iterations: 20) {
                    _ = doc.document
                }
                let matSpeedup = String(format: "%.0fx faster than full document", fullRead.p50Us / max(leafRead.p50Us, 0.01))
                printRow("node(leaf) vs document (1000 rows)", leafRead, note: matSpeedup)
            }
        }

        print("")
        print("2. CraftMacRenderer (real AppKit views + Zig layout ABI):")
        let runtime = CraftMacRuntime()
        let renderer = CraftMacRenderer(runtime: runtime)
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 640, height: 600),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = renderer.root
        renderer.window = window
        renderer.root.frame = CGRect(x: 0, y: 0, width: 640, height: 600)

        for count in [100, 500, 1000] {
            let doc = CraftNativeMutationDocument()
            let tree = makeListTree(count: count)
            doc.replace(with: tree)
            guard let committed = doc.document else { fatalError("missing committed tree") }

            let renderIters = count >= 1000 ? 5 : (count >= 500 ? 10 : 25)
            let renderStats = measure(warmup: 2, iterations: renderIters) {
                renderer.render(committed)
            }
            printRow("AppKit render(\(count) rows)", renderStats)

            let leafId = "row-\(count - 1)-label"
            var rev = 0
            let updateIters = count >= 1000 ? 40 : 80
            let updateStats = measure(warmup: 5, iterations: updateIters) {
                rev += 1
                let result = try! doc.apply([
                    "version": 1,
                    "batchId": "mac-\(rev)",
                    "baseRevision": rev - 1,
                    "revision": rev,
                    "operations": [[
                        "op": "updateNode",
                        "id": leafId,
                        "patch": ["props": ["text": "Tick \(rev)"], "children": ["Tick \(rev)"]],
                    ]],
                ])
                let ok = renderer.update(result.affectedNodeIds, parentOf: doc.parentId(of:), node: doc.node)
                if !ok { fatalError("targeted update unexpectedly fell back to full render") }
            }
            let speedup = String(format: "%.1fx faster than full render", renderStats.p50Us / max(updateStats.p50Us, 0.01))
            printRow("AppKit update(1 of \(count) rows)", updateStats, note: speedup)

            if count == 500 {
                var batchStep = 0
                let batchStats = measure(warmup: 5, iterations: 40) {
                    batchStep += 1
                    rev += 1
                    let result = try! doc.apply([
                        "version": 1,
                        "batchId": "batch-\(rev)",
                        "baseRevision": rev - 1,
                        "revision": rev,
                        "operations": [
                            ["op": "updateNode", "id": "row-10", "patch": ["style": ["paddingHorizontal": 8 + (batchStep % 2)]]],
                            ["op": "updateNode", "id": "row-10-label", "patch": ["props": ["text": "Row 10 \(batchStep)"]]],
                            ["op": "updateNode", "id": "row-20-label", "patch": ["props": ["text": "Row 20 \(batchStep)"]]],
                        ],
                    ])
                    let ok = renderer.update(result.affectedNodeIds, parentOf: doc.parentId(of:), node: doc.node)
                    if !ok { fatalError("batch targeted update unexpectedly fell back to full render") }
                }
                printRow("AppKit batch update (dedup, 500 rows)", batchStats)
            }
        }
        print("")
    }
}
`

const workDir = mkdtempSync(join(tmpdir(), 'craft-native-bench-'))
try {
  const layoutLib = join(workDir, 'liblayout.a')
  const driverPath = join(workDir, 'NativeRendererBench.swift')
  const executable = join(workDir, 'native-renderer-bench')
  writeFileSync(driverPath, swiftDriver)

  console.log('  Compiling Zig layout ABI (ReleaseFast) + Swift native engine (-O)...\n')

  const zigBuild = Bun.spawnSync({
    cmd: [
      zig,
      'build-lib',
      join(ROOT, 'packages/zig/src/native_layout.zig'),
      '-O',
      'ReleaseFast',
      '-static',
      '-lc',
      `-femit-bin=${layoutLib}`,
    ],
    cwd: ROOT,
    stdout: 'pipe',
    stderr: 'pipe',
  })
  if (zigBuild.exitCode !== 0) {
    console.error('Failed to compile native_layout.zig:')
    console.error(new TextDecoder().decode(zigBuild.stderr))
    process.exit(1)
  }

  const swiftBuild = Bun.spawnSync({
    cmd: [
      'swiftc',
      '-O',
      '-swift-version',
      '5',
      '-framework',
      'Cocoa',
      '-framework',
      'AVKit',
      join(ROOT, 'packages/ios/templates/CraftNativeMutation.swift'),
      join(ROOT, 'packages/macos/templates/CraftMacRenderer.swift'),
      driverPath,
      '-Xlinker',
      '-force_load',
      '-Xlinker',
      layoutLib,
      '-Xlinker',
      '-export_dynamic',
      '-o',
      executable,
    ],
    cwd: ROOT,
    stdout: 'pipe',
    stderr: 'pipe',
  })
  if (swiftBuild.exitCode !== 0) {
    console.error('Failed to compile Swift native benchmark:')
    console.error(new TextDecoder().decode(swiftBuild.stderr))
    process.exit(1)
  }

  const runResult = Bun.spawnSync({
    cmd: [executable],
    cwd: ROOT,
    stdout: 'inherit',
    stderr: 'inherit',
  })
  if (runResult.exitCode !== 0) {
    process.exit(runResult.exitCode)
  }
}
finally {
  rmSync(workDir, { recursive: true, force: true })
}
