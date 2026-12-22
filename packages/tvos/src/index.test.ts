import { describe, expect, test } from 'bun:test'
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { build, init } from './index'

describe('@craft-native/tvos builder', () => {
  test('generates tvOS project, CraftLayout.xcframework, .brandassets, and compiles against AppleTVSimulator SDK', async () => {
    const temp = mkdtempSync(join(tmpdir(), 'craft-tvos-test-'))
    try {
      const dummyBundle = join(temp, 'native-screen.js')
      writeFileSync(dummyBundle, 'console.log("tvOS smoke boot");\n')

      const outDir = join(temp, 'tvos-proj')
      const { targetName } = await init({
        name: 'StacksDashboardTV',
        bundleId: 'com.stacksjs.dashboard.tv',
        output: outDir,
        simulatorOnly: true,
        config: {
          appName: 'Stacks Dashboard',
          bundleId: 'com.stacksjs.dashboard.tv',
          appearance: 'dark',
          keepAwake: true,
          appGroup: 'group.com.stacksjs.dashboard',
          topShelf: { enabled: true, style: 'sectioned' },
          initialScreen: 'TV',
        },
      })

      expect(targetName).toBe('StacksDashboardTV')
      expect(existsSync(join(outDir, 'Frameworks/CraftLayout.xcframework/Info.plist'))).toBe(true)
      expect(existsSync(join(outDir, 'Assets.xcassets/App Icon & Top Shelf Image.brandassets/Contents.json'))).toBe(true)
      expect(existsSync(join(outDir, 'TopShelf/CraftTVTopShelf.swift'))).toBe(true)

      const yml = readFileSync(join(outDir, 'project.yml'), 'utf8')
      expect(yml).toContain('platform: tvOS')
      expect(yml).toContain('TARGETED_DEVICE_FAMILY: "3"')
      expect(yml).toContain('CraftLayout.xcframework')

      const hasXcodegen = Bun.which('xcodegen') !== null
      if (process.platform === 'darwin' && hasXcodegen) {
        const built = await build({
          output: outDir,
          nativeBundlePath: dummyBundle,
          compile: 'simulator',
        })
        expect(built.appPath && existsSync(built.appPath)).toBe(true)
      }
    }
    finally {
      rmSync(temp, { recursive: true, force: true })
    }
  }, 120_000)
})
