import { afterAll, beforeAll, expect, test } from 'bun:test'
import { mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'

const root = resolve(import.meta.dir, '../../..')
let sharedTemp = ''
let sharedLayoutLibrary = ''

async function runCommand(args: string[]): Promise<string> {
  const child = Bun.spawn(args, { cwd: root, stdout: 'pipe', stderr: 'pipe' })
  const [code, out, err] = await Promise.all([child.exited, new Response(child.stdout).text(), new Response(child.stderr).text()])
  expect({ code, error: code === 0 ? '' : err }).toEqual({ code: 0, error: '' })
  return out
}

beforeAll(async () => {
  if (process.platform !== 'darwin') return
  sharedTemp = mkdtempSync(join(tmpdir(), 'craft-macos-renderer-'))
  sharedLayoutLibrary = join(sharedTemp, 'liblayout.a')
  const zig = process.env.CRAFT_ZIG || 'zig'
  await runCommand([zig, 'build-lib', 'packages/zig/src/native_layout.zig', '-O', 'ReleaseSafe', '-static', '-lc', `-femit-bin=${sharedLayoutLibrary}`])
}, 120_000)

afterAll(() => {
  if (sharedTemp) rmSync(sharedTemp, { recursive: true, force: true })
})

test.skipIf(process.platform !== 'darwin')('renders component layouts through AppKit and the shared Zig ABI', async () => {
  const executable = join(sharedTemp, 'checks')
  await runCommand(['swiftc', '-swift-version', '5', '-framework', 'Cocoa', 'packages/macos/templates/CraftMacRenderer.swift', 'packages/macos/templates/CraftMacTerminal.swift', 'packages/macos/fixtures/LayoutChecks.swift', '-Xlinker', '-force_load', '-Xlinker', sharedLayoutLibrary, '-Xlinker', '-export_dynamic', '-o', executable])
  expect(await runCommand([executable])).toContain('PASS native component sizing')
}, 120_000)

test.skipIf(process.platform !== 'darwin')('draws Svg nodes, runs form controls and table-backed lists through AppKit', async () => {
  const executable = join(sharedTemp, 'control-checks')
  await runCommand(['swiftc', '-swift-version', '5', '-framework', 'Cocoa', '-framework', 'AVKit', 'packages/macos/templates/CraftMacRenderer.swift', 'packages/macos/templates/CraftMacTerminal.swift', 'packages/macos/fixtures/ControlChecks.swift', '-Xlinker', '-force_load', '-Xlinker', sharedLayoutLibrary, '-Xlinker', '-export_dynamic', '-o', executable])
  expect(await runCommand([executable])).toContain('PASS native drawings')
}, 120_000)

test.skipIf(process.platform !== 'darwin')('shows tabs in a WebView through real WKWebViews when built with webkit', async () => {
  const executable = join(sharedTemp, 'web-checks')
  await runCommand(['swiftc', '-swift-version', '5', '-D', 'CRAFT_WEBKIT', '-framework', 'Cocoa', '-framework', 'WebKit', 'packages/macos/templates/CraftMacRenderer.swift', 'packages/macos/templates/CraftMacTerminal.swift', 'packages/macos/templates/CraftMacWebView.swift', 'packages/macos/fixtures/WebChecks.swift', '-Xlinker', '-force_load', '-Xlinker', sharedLayoutLibrary, '-Xlinker', '-export_dynamic', '-o', executable])
  expect(await runCommand([executable])).toContain('PASS native web tabs')
}, 180_000)

test.skipIf(process.platform !== 'darwin')('draws Map with markers, lines and polygons and moves its camera when built with maps', async () => {
  const executable = join(sharedTemp, 'map-checks')
  await runCommand(['swiftc', '-swift-version', '5', '-D', 'CRAFT_MAPS', '-framework', 'Cocoa', '-framework', 'MapKit', '-framework', 'CoreLocation', 'packages/macos/templates/CraftMacRenderer.swift', 'packages/macos/templates/CraftMacTerminal.swift', 'packages/ios/templates/CraftVectorTiles.swift', 'packages/ios/templates/CraftVectorMap.swift', 'packages/macos/templates/CraftMacMap.swift', 'packages/macos/fixtures/MapChecks.swift', '-Xlinker', '-force_load', '-Xlinker', sharedLayoutLibrary, '-Xlinker', '-export_dynamic', '-o', executable])
  expect(await runCommand([executable])).toContain('PASS native maps')
}, 180_000)

test.skipIf(process.platform !== 'darwin')('decodes vector tiles, reads a style and draws it', async () => {
  const executable = join(sharedTemp, 'vector-checks')
  await runCommand(['swiftc', '-swift-version', '5', '-parse-as-library', '-D', 'CRAFT_MAPS', 'packages/ios/templates/CraftVectorTiles.swift', 'packages/macos/fixtures/VectorChecks.swift', '-o', executable])
  expect(await runCommand([executable])).toContain('PASS vector tiles')
}, 120_000)
