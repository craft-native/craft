import { describe, expect, it } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const templates = join(import.meta.dir, '../templates')
const renderer = readFileSync(join(templates, 'CraftMacRenderer.swift'), 'utf8')
const runtime = readFileSync(join(templates, 'CraftMacRuntime.swift'), 'utf8')

describe('macOS native RenderSurface', () => {
  it('advertises renderSurface capability and installs craft.renderSurface bridge in ZigJS', () => {
    expect(runtime).toContain('"renderSurface"')
    expect(runtime).toContain('craftNativeRenderSurfacePresent')
    expect(runtime).toContain('craftNativeRenderSurfacePresentRegion')
    expect(runtime).toContain('craft.renderSurface = {')
    expect(runtime).toContain('globalThis.requestAnimationFrame')
  })

  it('registers RenderSurface control in CraftMacRenderer with frame presentation and pointer gestures', () => {
    expect(renderer).toContain('case "RenderSurface": control = CraftMacRenderSurfaceView(box: self)')
    expect(renderer).toContain('final class CraftMacRenderSurfaces')
    expect(renderer).toContain('final class CraftMacRenderSurfaceView: NSView')
    expect(renderer).toContain('func submit(_ frame: Frame) -> Bool')
    expect(renderer).toContain('func submitRegion(_ region: Data, x: Int, y: Int, width: Int, height: Int) -> Bool')
    expect(renderer).toContain('fire("onPan", payload)')
    expect(renderer).toContain('fire("onPinch", payload)')
    expect(renderer).toContain('fire("onDoubleTap", payload)')
    expect(renderer).toContain('fire("onLongPress", payload)')
    expect(renderer).toContain('(control as? CraftMacRenderSurfaceView)?.teardown()')
  })
})
