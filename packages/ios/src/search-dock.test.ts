import { describe, expect, test } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const ROOT = join(import.meta.dir, '..')

describe('Apple Mail-style Liquid Glass floating search bar dock (layout: searchBar)', () => {
  test('iOS CraftApp and CraftHybrid templates implement UIGlassEffect searchBar dock with leading/search/trailing controls', () => {
    const appSwift = readFileSync(join(ROOT, 'templates/CraftApp.swift'), 'utf8')
    expect(appSwift).toContain('var isSearchBar: Bool { accessoryLayout == "searchBar" }')
    expect(appSwift).toContain('var searchPlaceholder: String? = nil')
    expect(appSwift).toContain('var replacesTabBar = false')
    expect(appSwift).toContain('["vertical", "horizontal", "beside", "searchBar"]')

    const hybridSwift = readFileSync(join(ROOT, 'templates/CraftHybrid.swift'), 'utf8')
    expect(hybridSwift).toContain('craft-search-dock-search')
    expect(hybridSwift).toContain('craft-search-dock-leading')
    expect(hybridSwift).toContain('configureLiquidGlassCapsule')
    expect(hybridSwift).toContain('layoutSearchBarDock')
    expect(hybridSwift).toContain('UIGlassEffect()')
  })

  test('Android CraftNativeShell implements matching searchBar floating dock layout', () => {
    const kt = readFileSync(join(ROOT, '../android/templates/CraftNativeShell.kt.template'), 'utf8')
    expect(kt).toContain('val isSearchBar = accessorySpec?.optString("layout") == "searchBar"')
    expect(kt).toContain('searchDockPill')
    expect(kt).toContain('craft-search-dock')
    expect(kt).toContain('replacesTabBar')
  })

  test('macOS CraftMacRenderer supports native glass material', () => {
    const macSwift = readFileSync(join(ROOT, '../macos/templates/CraftMacRenderer.swift'), 'utf8')
    expect(macSwift).toContain('"glass": .hudWindow')
  })
})
