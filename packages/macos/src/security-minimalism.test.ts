import { describe, expect, it } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { macosFeatureSwiftFlags } from './index'

const templates = join(import.meta.dir, '../templates')
const webView = readFileSync(join(templates, 'CraftMacWebView.swift'), 'utf8')
const renderer = readFileSync(join(templates, 'CraftMacRenderer.swift'), 'utf8')
const application = readFileSync(join(templates, 'CraftMacApplication.swift'), 'utf8')

describe('macOS security and minimalism', () => {
  it('omits AVKit and UserNotifications unless explicitly enabled', () => {
    expect(macosFeatureSwiftFlags({}, templates)).toEqual([])
    expect(macosFeatureSwiftFlags({ media: true }, templates)).toEqual(['-D', 'CRAFT_MEDIA', '-framework', 'AVKit'])
    expect(macosFeatureSwiftFlags({ notifications: true }, templates)).toEqual(['-D', 'CRAFT_NOTIFICATIONS', '-framework', 'UserNotifications'])
    expect(macosFeatureSwiftFlags({ media: true, notifications: true, webkit: true, updater: true }, templates)).toContain('AVKit')
    expect(macosFeatureSwiftFlags({ media: true, notifications: true, webkit: true, updater: true }, templates)).toContain('UserNotifications')
  })

  it('guards AVKit and UserNotifications imports in macOS Swift templates', () => {
    expect(renderer).toContain('#if CRAFT_MEDIA\nimport AVKit\n#endif')
    expect(application).toContain('#if CRAFT_MEDIA\nimport AVKit\n#endif')
    expect(application).toContain('#if CRAFT_NOTIFICATIONS\nimport UserNotifications\n#endif')
  })

  it('defaults WKWebView isInspectable to false outside DEBUG and restricts external opens', () => {
    expect(webView).toContain('#if DEBUG\n    static let defaultInspectable = true\n    #else\n    static let defaultInspectable = false\n    #endif')
    expect(webView).not.toContain('options["inspectable"] as? Bool ?? true')
    expect(webView).not.toContain('args.dropFirst().first as? Bool ?? true')
    expect(webView).toContain('canOpenExternally(url: url, isMainFrame: isMainFrame, isUserGesture: isUserGesture)')
    expect(webView).toContain('if scheme == "javascript" || scheme == "file" { decisionHandler(.cancel); return }')
  })
})
