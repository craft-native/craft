import { describe, expect, test } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const templatesDir = join(import.meta.dir, '../templates')

describe('iOS tab bar VoiceOver selected traits (#694) and Find My-style Liquid Glass drag', () => {
  test('CraftApp.swift pairs accessibilityAddTraits with accessibilityRemoveTraits on tabs and tab accessories', () => {
    const appSwift = readFileSync(join(templatesDir, 'CraftApp.swift'), 'utf8')
    expect(appSwift).toContain('static func tabAccessibilityTraits(selected: Bool) -> (add: AccessibilityTraits, remove: AccessibilityTraits)')
    expect(appSwift).toContain('static func accessoryAccessibilityTraits(selected: Bool) -> (add: AccessibilityTraits, remove: AccessibilityTraits)')
    expect(appSwift).toContain('.accessibilityAddTraits(accessoryTraits.add)')
    expect(appSwift).toContain('.accessibilityRemoveTraits(accessoryTraits.remove)')
    expect(appSwift).toContain('.accessibilityAddTraits(tabTraits.add)')
    expect(appSwift).toContain('.accessibilityRemoveTraits(tabTraits.remove)')

    // No accessibilityAddTraits call in CraftApp.swift may conditionally add .isSelected without pairing removal.
    const rawAddMatches = appSwift.match(/\.accessibilityAddTraits\([^)]*\.isSelected[^)]*\)/g) ?? []
    expect(rawAddMatches).toEqual([])
  })

  test('CraftApp.swift implements Find My-style DragGesture glass-lens scrubbing respecting Reduce Motion and RTL', () => {
    const appSwift = readFileSync(join(templatesDir, 'CraftApp.swift'), 'utf8')
    expect(appSwift).toContain('static func tabBarScrubTarget(')
    expect(appSwift).toContain('func updateTabBarScrub(')
    expect(appSwift).toContain('func endTabBarScrub(')
    expect(appSwift).toContain('func cancelTabBarScrub(')
    expect(appSwift).toContain('.highPriorityGesture(tabBarScrubGesture)')
    expect(appSwift).toContain('isRightToLeft: layoutDirection == .rightToLeft')
    expect(appSwift).toContain('reduceMotion: reduceMotion')
    expect(appSwift).toContain('selectionFeedback.selectionChanged()')
  })

  test('CraftHybrid.swift lets UIKit commit ready native stacks cleanly on tab-bar drag and guards beside relayout mid-gesture', () => {
    const hybridSwift = readFileSync(join(templatesDir, 'CraftHybrid.swift'), 'utf8')
    expect(hybridSwift).toContain('private var appliedTabItems: [String: CraftChrome.Tab] = [:]')
    expect(hybridSwift).toContain('guard controllersChanged || appliedTabItems[id] != tab else { continue }')
    expect(hybridSwift).toContain('private weak var systemSelectingController: UIViewController?')
    expect(hybridSwift).toContain('let allowSystemSelect = readyStack && !needsWebWait')
    expect(hybridSwift).toContain('return commitNatively')
    expect(hybridSwift).toContain('func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController)')
    expect(hybridSwift).toContain('private static func hasActiveGesture(in view: UIView) -> Bool')
    expect(hybridSwift).toContain('if !frameDrifted && Self.hasActiveGesture(in: tabBar)')
  })
})
