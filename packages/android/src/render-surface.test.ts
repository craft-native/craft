import { describe, expect, it } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const template = readFileSync(join(import.meta.dir, '../templates/MainActivityNative.kt.template'), 'utf8')

describe('Android RenderSurface parity', () => {
  it('advertises renderSurface capability and installs craft.renderSurface.present', () => {
    expect(template).toContain('put("renderSurface")')
    expect(template).toContain('globalThis.craft.renderSurface = {')
    expect(template).toContain("type: 'RENDER_SURFACE_PRESENT'")
    expect(template).toContain('"RENDER_SURFACE_PRESENT" ->')
    expect(template).toContain("type: 'RENDER_SURFACE_PRESENT_REGION'")
    expect(template).toContain('"RENDER_SURFACE_PRESENT_REGION" ->')
    expect(template).toContain('fun submitRegion(')
    expect(template).toContain('globalThis.craft.share = {')
    expect(template).toContain('"SHARE_SHEET" ->')
    expect(template).toContain('globalThis.craft.display = {')
    expect(template).toContain('"DISPLAY_KEEP_AWAKE" ->')
    expect(template).toContain('writeImage: function(imageBase64)')
    expect(template).toContain('"CLIPBOARD_WRITE_IMAGE" ->')
  })

  it('registers RenderSurface view factory with lifecycle and gesture handlers', () => {
    expect(template).toContain('"rendersurface", "render-surface" -> "RenderSurface"')
    expect(template).toContain('class CraftNativeRenderSurfaceView')
    expect(template).toContain('fire("onTap", p)')
    expect(template).toContain('fire("onPress", p)')
    expect(template).toContain('fire("onDoubleTap"')
    expect(template).toContain('fire("onLongPress"')
    expect(template).toContain('fire("onPan"')
    expect(template).toContain('.put("vx",')
    expect(template).toContain('.put("vy",')
    expect(template).toContain('override fun onFling(')
    expect(template).toContain('hasHandler("onDoubleTap")')
    expect(template).toContain('fire("onPinch"')
    expect(template).toContain('fire("onLost"')
    expect(template).toContain('fire("onRestored"')
  })
})
