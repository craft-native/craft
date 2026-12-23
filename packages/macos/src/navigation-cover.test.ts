import { describe, expect, test } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join, resolve } from 'node:path'

const templatesDir = resolve(import.meta.dir, '../templates')

describe('macOS native host navigation, browser/share capabilities, and image cover fit', () => {
  test('CraftMacRuntime advertises and dispatches Navigation, Browser, and Share capabilities', () => {
    const runtime = readFileSync(join(templatesDir, 'CraftMacRuntime.swift'), 'utf8')
    expect(runtime).toContain('"navigation"')
    expect(runtime).toContain('"browser"')
    expect(runtime).toContain('"share"')
    expect(runtime).toContain('case "Navigation":')
    expect(runtime).toContain('case "NAVIGATE", "NAVIGATE_REPLACE", "NAVIGATE_OPEN", "NAVIGATE_BACK", "NAVIGATE_POP_TO_ROOT", "NAVIGATION_SET_OPTIONS":')
    expect(runtime).toContain('case "Browser":')
    expect(runtime).toContain('case "Share":')
    expect(runtime).toContain('bridge["routeURL"] = routeURL')
  })

  test('CraftMacApplication supports routes matching and in-window back/forward navigation stack', () => {
    const app = readFileSync(join(templatesDir, 'CraftMacApplication.swift'), 'utf8')
    expect(app).toContain('var routes: [String: String] = [:]')
    expect(app).toContain('func matchRoute(_ rawPath: String)')
    expect(app).toContain('func navigate(_ method: String, args: [Any], scene: CraftMacScene?')
    expect(app).toContain('func swapScreen(_ entry: CraftMacNavigationEntry)')
    expect(app).toContain('func goBack() -> Bool')
    expect(app).toContain('func goForward() -> Bool')
    expect(app).toContain('application.routes = packaged["routes"] as? [String: String] ?? [:]')
  })

  test('a screen replaced in its window draws nothing more there (#673)', () => {
    const runtime = readFileSync(join(templatesDir, 'CraftMacRuntime.swift'), 'utf8')
    expect(runtime).toContain('private var drawingScene: CraftMacScene? { scene.flatMap { $0.runtime === self ? $0 : nil } }')
    expect(runtime).toContain('guard let self, !self.isDisposed, self.drawingScene != nil else { return }')
    expect(runtime).toContain('case "Map": CraftMacMapView.perform(method, options: options, renderer: drawingScene?.renderer')
    expect(runtime).not.toContain('scene?.renderer')
  })

  test('CraftMacRenderer applies resizeAspectFill layer clipping for objectFit/resizeMode cover', () => {
    const renderer = readFileSync(join(templatesDir, 'CraftMacRenderer.swift'), 'utf8')
    expect(renderer).toContain('private func applyImageContent(_ image: NSImageView, decoded: NSImage?)')
    expect(renderer).toContain('image.layer?.contentsGravity = .resizeAspectFill')
    expect(renderer).toContain('image.layer?.masksToBounds = true')
  })
})
