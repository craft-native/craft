import { expect, test } from 'bun:test'
import { mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'

test.skipIf(process.platform !== 'darwin')('renders component layouts through AppKit and the shared Zig ABI', async () => {
  const root = resolve(import.meta.dir, '../../..')
  const temp = mkdtempSync(join(tmpdir(), 'craft-macos-layout-'))
  async function run(args: string[]) {
    const child = Bun.spawn(args, { cwd: root, stdout: 'pipe', stderr: 'pipe' })
    const [code, out, err] = await Promise.all([child.exited, new Response(child.stdout).text(), new Response(child.stderr).text()])
    expect({ code, error: code === 0 ? '' : err }).toEqual({ code: 0, error: '' })
    return out
  }
  try {
    const library = join(temp, 'liblayout.a')
    const zig = process.env.CRAFT_ZIG || 'zig'
    await run([zig, 'build-lib', 'packages/zig/src/native_layout.zig', '-O', 'ReleaseSafe', '-static', '-lc', `-femit-bin=${library}`])
    const executable = join(temp, 'checks')
    await run(['swiftc', '-swift-version', '5', '-framework', 'Cocoa', 'packages/macos/templates/CraftMacRenderer.swift', 'packages/macos/fixtures/LayoutChecks.swift', '-Xlinker', '-force_load', '-Xlinker', library, '-Xlinker', '-export_dynamic', '-o', executable])
    expect(await run([executable])).toContain('PASS native component sizing')
  }
  finally { rmSync(temp, { recursive: true, force: true }) }
}, 120_000)

test.skipIf(process.platform !== 'darwin')('draws Svg nodes, runs form controls and table-backed lists through AppKit', async () => {
  const root = resolve(import.meta.dir, '../../..')
  const temp = mkdtempSync(join(tmpdir(), 'craft-macos-controls-'))
  async function run(args: string[]) {
    const child = Bun.spawn(args, { cwd: root, stdout: 'pipe', stderr: 'pipe' })
    const [code, out, err] = await Promise.all([child.exited, new Response(child.stdout).text(), new Response(child.stderr).text()])
    expect({ code, error: code === 0 ? '' : err }).toEqual({ code: 0, error: '' })
    return out
  }
  try {
    const library = join(temp, 'liblayout.a')
    const zig = process.env.CRAFT_ZIG || 'zig'
    await run([zig, 'build-lib', 'packages/zig/src/native_layout.zig', '-O', 'ReleaseSafe', '-static', '-lc', `-femit-bin=${library}`])
    const executable = join(temp, 'control-checks')
    await run(['swiftc', '-swift-version', '5', '-framework', 'Cocoa', '-framework', 'AVKit', 'packages/macos/templates/CraftMacRenderer.swift', 'packages/macos/fixtures/ControlChecks.swift', '-Xlinker', '-force_load', '-Xlinker', library, '-Xlinker', '-export_dynamic', '-o', executable])
    expect(await run([executable])).toContain('PASS native drawings')
  }
  finally { rmSync(temp, { recursive: true, force: true }) }
}, 120_000)

test.skipIf(process.platform !== 'darwin')('shows tabs in a WebView through real WKWebViews when built with webkit', async () => {
  const root = resolve(import.meta.dir, '../../..')
  const temp = mkdtempSync(join(tmpdir(), 'craft-macos-web-'))
  async function run(args: string[]) {
    const child = Bun.spawn(args, { cwd: root, stdout: 'pipe', stderr: 'pipe' })
    const [code, out, err] = await Promise.all([child.exited, new Response(child.stdout).text(), new Response(child.stderr).text()])
    expect({ code, error: code === 0 ? '' : err }).toEqual({ code: 0, error: '' })
    return out
  }
  try {
    const library = join(temp, 'liblayout.a')
    const zig = process.env.CRAFT_ZIG || 'zig'
    await run([zig, 'build-lib', 'packages/zig/src/native_layout.zig', '-O', 'ReleaseSafe', '-static', '-lc', `-femit-bin=${library}`])
    const executable = join(temp, 'web-checks')
    await run(['swiftc', '-swift-version', '5', '-D', 'CRAFT_WEBKIT', '-framework', 'Cocoa', '-framework', 'WebKit', 'packages/macos/templates/CraftMacRenderer.swift', 'packages/macos/templates/CraftMacWebView.swift', 'packages/macos/fixtures/WebChecks.swift', '-Xlinker', '-force_load', '-Xlinker', library, '-Xlinker', '-export_dynamic', '-o', executable])
    expect(await run([executable])).toContain('PASS native web tabs')
  }
  finally { rmSync(temp, { recursive: true, force: true }) }
}, 180_000)

test.skipIf(process.platform !== 'darwin')('draws Map with markers, lines and polygons and moves its camera when built with maps', async () => {
  const root = resolve(import.meta.dir, '../../..')
  const temp = mkdtempSync(join(tmpdir(), 'craft-macos-map-'))
  async function run(args: string[]) {
    const child = Bun.spawn(args, { cwd: root, stdout: 'pipe', stderr: 'pipe' })
    const [code, out, err] = await Promise.all([child.exited, new Response(child.stdout).text(), new Response(child.stderr).text()])
    expect({ code, error: code === 0 ? '' : err }).toEqual({ code: 0, error: '' })
    return out
  }
  try {
    const library = join(temp, 'liblayout.a')
    const zig = process.env.CRAFT_ZIG || 'zig'
    await run([zig, 'build-lib', 'packages/zig/src/native_layout.zig', '-O', 'ReleaseSafe', '-static', '-lc', `-femit-bin=${library}`])
    const executable = join(temp, 'map-checks')
    await run(['swiftc', '-swift-version', '5', '-D', 'CRAFT_MAPS', '-framework', 'Cocoa', '-framework', 'MapKit', '-framework', 'CoreLocation', 'packages/macos/templates/CraftMacRenderer.swift', 'packages/macos/templates/CraftMacMap.swift', 'packages/macos/fixtures/MapChecks.swift', '-Xlinker', '-force_load', '-Xlinker', library, '-Xlinker', '-export_dynamic', '-o', executable])
    expect(await run([executable])).toContain('PASS native maps')
  }
  finally { rmSync(temp, { recursive: true, force: true }) }
}, 180_000)
