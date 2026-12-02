#!/usr/bin/env bun

/**
 * Bundle Size Benchmark
 *
 * Measures actual binary/bundle sizes on disk for each framework's
 * Hello World app. Reports both:
 *   - Bare native Craft binary (ReleaseSafe vs ReleaseSmall when available)
 *   - Real single-binary bundled JS/TS Craft app (`craft.json` + minified
 *     `craft-native/client` JS bundle + HTML)
 *   - Competitor distributables (Tauri, React Native macOS, Electrobun, Electron)
 *
 * This is NOT a mitata benchmark (sizes are static measurements).
 * It reports a formatted comparison table.
 */
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import {
  dirSize,
  fileSize,
  findCraftBinary,
  findElectrobunApp,
  findElectrobunAppBundle,
  findRNMacOSAppBundle,
  findRNMacOSBinary,
  findTauriBinary,
  formatBytes,
  header,
  reportTable,
} from './utils'

const ROOT = resolve(import.meta.dir, '..')
const APPS = join(import.meta.dir, 'apps')

header('Hello World Bundle Size')

interface SizeEntry {
  framework: string
  binarySize: number
  bundleSize: number
  details: string
}

const entries: SizeEntry[] = []

function isShellWrapper(filePath: string): boolean {
  try {
    const headerBytes = readFileSync(filePath).subarray(0, 2)
    return headerBytes.length >= 2 && headerBytes[0] === 0x23 && headerBytes[1] === 0x21
  }
  catch {
    return false
  }
}

function resolveCraftPath(craftBin: string | null): string | null {
  if (!craftBin) return null
  if (craftBin !== 'craft') return existsSync(craftBin) && !isShellWrapper(craftBin) ? craftBin : null
  const which = Bun.spawnSync({ cmd: ['which', 'craft'], stdout: 'pipe' })
  if (which.exitCode !== 0) return null
  const resolved = new TextDecoder().decode(which.stdout).trim()
  if (!resolved || !existsSync(resolved) || isShellWrapper(resolved)) return null
  return resolved
}

async function measureBundledCraftAppAssets(): Promise<{ assetsSize: number; jsSize: number } | null> {
  const clientEntry = join(ROOT, 'packages/typescript/src/client.ts')
  if (!existsSync(clientEntry)) return null

  const workDir = mkdtempSync(join(tmpdir(), 'craft-size-bench-'))
  try {
    const appSrc = join(workDir, 'app.ts')
    const outDir = join(workDir, 'dist')
    mkdirSync(outDir, { recursive: true })

    writeFileSync(
      appSrc,
      `import { runtime, win } from '${clientEntry.replace(/\\/g, '/')}'
const root = document.getElementById('app')
if (root) {
  const h1 = document.createElement('h1')
  h1.textContent = 'Hello from Craft (' + runtime.getHostPlatform() + ')'
  root.replaceChildren(h1)
}
void win.setTitle('Hello World')
`,
    )

    const build = await Bun.build({
      entrypoints: [appSrc],
      outdir: outDir,
      target: 'browser',
      format: 'esm',
      minify: true,
    })
    if (!build.success) return null

    const html = `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta http-equiv="Content-Security-Policy" content="default-src 'self'; script-src 'self'; style-src 'self'; object-src 'none'; base-uri 'none'">
  <title>Hello World</title>
</head>
<body>
  <div id="app"></div>
  <script type="module" src="./app.js"></script>
</body>
</html>
`
    writeFileSync(join(outDir, 'index.html'), html)
    writeFileSync(
      join(outDir, 'craft.json'),
      JSON.stringify({
        name: 'hello-world',
        version: '0.1.0',
        entry: './index.html',
        window: { title: 'Hello World', width: 400, height: 300, devTools: false },
        capabilities: {},
      }),
    )

    const jsSize = fileSize(join(outDir, 'app.js'))
    const assetsSize = dirSize(outDir)
    return { assetsSize, jsSize }
  }
  finally {
    rmSync(workDir, { recursive: true, force: true })
  }
}

// ---------------------------------------------------------------------------
// Craft (bare binary + real bundled JS/TS app)
// ---------------------------------------------------------------------------
const craftPath = resolveCraftPath(findCraftBinary())
if (craftPath) {
  const binSize = fileSize(craftPath)
  const profileHint = binSize < 1_500_000
    ? 'ReleaseSmall single native binary (Zig)'
    : 'ReleaseSafe/default native binary (Zig; pass -Doptimize=ReleaseSmall for minimal size)'

  entries.push({
    framework: 'Craft (bare binary)',
    binarySize: binSize,
    bundleSize: binSize,
    details: profileHint,
  })

  const bundled = await measureBundledCraftAppAssets()
  if (bundled) {
    entries.push({
      framework: 'Craft (bundled TS app)',
      binarySize: binSize,
      bundleSize: binSize + bundled.assetsSize,
      details: `Native binary + craft.json + HTML + minified craft-native/client JS (${formatBytes(bundled.jsSize)})`,
    })
  }
}
else {
  console.log('  Craft: binary not found (build with: cd packages/zig && zig build -Doptimize=ReleaseSmall)\n')
}

// Optional explicit ReleaseSafe / ReleaseSmall side-by-side binaries if built
const releaseSmallBin = join(ROOT, 'packages/zig/zig-out/bin/craft-small')
if (existsSync(releaseSmallBin)) {
  const size = fileSize(releaseSmallBin)
  entries.push({
    framework: 'Craft (ReleaseSmall)',
    binarySize: size,
    bundleSize: size,
    details: 'zig build -Doptimize=ReleaseSmall (stripped)',
  })
}

const releaseSafeBin = join(ROOT, 'packages/zig/zig-out/bin/craft-safe')
if (existsSync(releaseSafeBin)) {
  const size = fileSize(releaseSafeBin)
  entries.push({
    framework: 'Craft (ReleaseSafe)',
    binarySize: size,
    bundleSize: size,
    details: 'zig build -Doptimize=ReleaseSafe',
  })
}

// ---------------------------------------------------------------------------
// Electron
// ---------------------------------------------------------------------------
const electronModules = join(APPS, 'electron/node_modules')
if (existsSync(electronModules)) {
  const electronPkg = join(electronModules, 'electron')

  // Electron's real size = electron package + app code
  const electronPkgSize = dirSize(electronPkg)
  const appCodeSize = fileSize(join(APPS, 'electron/main.js'))
    + fileSize(join(APPS, 'hello.html'))

  entries.push({
    framework: 'Electron',
    binarySize: electronPkgSize,
    bundleSize: electronPkgSize + appCodeSize,
    details: 'Chromium + Node.js runtime + app',
  })
}
else {
  console.log('  Electron: not installed (run: cd benchmarks/apps/electron && bun install)\n')
}

// ---------------------------------------------------------------------------
// Tauri
// ---------------------------------------------------------------------------
const tauriBin = findTauriBinary()
if (tauriBin) {
  const binSize = fileSize(tauriBin)
  const frontendSize = dirSize(join(APPS, 'tauri/src'))
  entries.push({
    framework: 'Tauri',
    binarySize: binSize,
    bundleSize: binSize + frontendSize,
    details: 'Rust binary + frontend assets',
  })
}
else {
  console.log('  Tauri: binary not found (build with: cd benchmarks/apps/tauri/src-tauri && cargo build --release)\n')
}

// ---------------------------------------------------------------------------
// Electrobun
// ---------------------------------------------------------------------------
const electrobunBin = findElectrobunApp()
const electrobunBundle = findElectrobunAppBundle()
if (electrobunBin && electrobunBundle) {
  const bundleSize = dirSize(electrobunBundle)
  entries.push({
    framework: 'Electrobun',
    binarySize: fileSize(electrobunBin),
    bundleSize,
    details: 'Bun + native WebView .app bundle',
  })
}
else {
  console.log('  Electrobun: app not found (build with: cd benchmarks/apps/electrobun && bun install && npx electrobun build)\n')
}

// ---------------------------------------------------------------------------
// React Native macOS
// ---------------------------------------------------------------------------
const rnBin = findRNMacOSBinary()
const rnBundle = findRNMacOSAppBundle()
if (rnBin && rnBundle) {
  const bundleSize = dirSize(rnBundle)
  entries.push({
    framework: 'React Native',
    binarySize: fileSize(rnBin),
    bundleSize,
    details: 'React Native macOS .app bundle',
  })
}
else {
  console.log('  React Native macOS: app not found (build with xcodebuild)\n')
}

// ---------------------------------------------------------------------------
// Report
// ---------------------------------------------------------------------------
if (entries.length > 0) {
  console.log('Binary Size (standalone executable):')
  reportTable(
    entries.map(e => ({
      label: e.framework,
      value: formatBytes(e.binarySize),
      note: e.details,
    })),
  )

  console.log()
  console.log('Total Bundle Size (distributable):')
  reportTable(
    entries.map(e => ({
      label: e.framework,
      value: formatBytes(e.bundleSize),
    })),
  )

  // Comparison ratios
  if (entries.length >= 2) {
    console.log()
    console.log('Comparison:')
    const smallest = entries.reduce((a, b) => (a.bundleSize < b.bundleSize ? a : b))
    for (const entry of entries) {
      if (entry === smallest) continue
      const ratio = (entry.bundleSize / smallest.bundleSize).toFixed(1)
      console.log(`  ${smallest.framework} is ${ratio}x smaller than ${entry.framework}`)
    }
  }
}

console.log()
