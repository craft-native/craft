import { afterEach, describe, expect, it } from 'bun:test'
import { app } from '../api/app'
import { clipboard, historySnapshot } from '../api/clipboard'
import { dialog, grantedFolders, requestFolderAccess, revokeFolderAccess } from '../api/dialog'
import {
  appendFile,
  appDataDir,
  copy,
  fs,
  homeDir,
  move,
  readDirEntries,
  readJson,
  rmdir,
  stat,
  tempDir,
  writeJson,
} from '../api/fs'

const g = globalThis as Record<string, any>
const origWindow = g.window
const origNavigator = g.navigator

afterEach(() => {
  if (origWindow === undefined)
    delete g.window
  else
    g.window = origWindow
  if (origNavigator === undefined)
    delete g.navigator
  else
    g.navigator = origNavigator
})

describe('desktop fs bridge alignment', () => {
  it('unwraps { data } from native readFile and { entries } from native readDir', async () => {
    const calls: Array<[string, ...any[]]> = []
    g.window = {
      craft: {
        fs: {
          readFile: async (path: string) => {
            calls.push(['readFile', path])
            return { data: '{"ok":true}' }
          },
          writeFile: async (path: string, data: string) => {
            calls.push(['writeFile', path, data])
          },
          appendFile: async (path: string, data: string) => {
            calls.push(['appendFile', path, data])
          },
          readDir: async (path: string) => {
            calls.push(['readDir', path])
            return {
              entries: [
                { name: '.', isDirectory: true },
                { name: '..', isDirectory: true },
                { name: 'src', isDirectory: true },
                { name: 'README.md', isDirectory: false },
              ],
            }
          },
          stat: async (path: string) => {
            calls.push(['stat', path])
            if (path.endsWith('/dir'))
              return { size: 0, isFile: false, isDirectory: true, modifiedAt: 1700000000000 }
            return { size: 42, isFile: true, isDirectory: false, modifiedAt: 1700000000000 }
          },
          deleteFile: async (path: string) => {
            calls.push(['deleteFile', path])
          },
          rmdir: async (path: string, opts?: any) => {
            calls.push(['rmdir', path, opts])
          },
          copy: async (from: string, to: string) => {
            calls.push(['copy', from, to])
          },
          move: async (from: string, to: string) => {
            calls.push(['move', from, to])
          },
          homeDir: async () => '/Users/tester',
          tempDir: async () => '/tmp',
          appDataDir: async () => '/Users/tester/Library/Application Support/Craft',
        },
      },
    }

    expect(await fs.readFile('/app/config.json')).toBe('{"ok":true}')
    expect(await readJson<{ ok: boolean }>('/app/config.json')).toEqual({ ok: true })

    await writeJson('/app/out.json', { hello: 'world' }, { spaces: 2 })
    expect(calls.find(c => c[0] === 'writeFile')?.[2]).toBe('{\n  "hello": "world"\n}\n')

    await appendFile('/app/log.txt', 'line\n')
    expect(calls.some(c => c[0] === 'appendFile' && c[1] === '/app/log.txt')).toBe(true)

    expect(await fs.readDir('/app')).toEqual(['src', 'README.md'])
    expect(await readDirEntries('/app')).toEqual([
      { name: 'src', isDirectory: true },
      { name: 'README.md', isDirectory: false },
    ])

    const fileStats = await stat('/app/file.txt')
    expect(fileStats.size).toBe(42)
    expect(fileStats.isFile).toBe(true)
    expect(Number.isNaN(fileStats.createdAt.getTime())).toBe(false)
    expect(fileStats.createdAt.getTime()).toBe(1700000000000)

    await fs.remove('/app/file.txt')
    expect(calls.some(c => c[0] === 'deleteFile' && c[1] === '/app/file.txt')).toBe(true)

    await fs.remove('/app/dir')
    expect(calls.some(c => c[0] === 'rmdir' && c[1] === '/app/dir')).toBe(true)

    await rmdir('/app/cache', { recursive: false })
    expect(calls.some(c => c[0] === 'rmdir' && c[1] === '/app/cache' && c[2]?.recursive === false)).toBe(true)

    await copy('/a', '/b')
    await move('/b', '/c')
    expect(calls.some(c => c[0] === 'copy' && c[1] === '/a' && c[2] === '/b')).toBe(true)
    expect(calls.some(c => c[0] === 'move' && c[1] === '/b' && c[2] === '/c')).toBe(true)

    expect(await homeDir()).toBe('/Users/tester')
    expect(await tempDir()).toBe('/tmp')
    expect(await appDataDir()).toBe('/Users/tester/Library/Application Support/Craft')
  })
})

describe('desktop dialog folder access & clipboard history', () => {
  it('routes folder access helpers through window.craft.dialog', async () => {
    g.window = {
      craft: {
        dialog: {
          requestFolderAccess: async () => ({
            canceled: false,
            path: '/Users/tester/Docs',
            paths: ['/Users/tester/Docs'],
            backendUrl: 'http://127.0.0.1:4321',
          }),
          grantedFolders: async () => ({ paths: ['/Users/tester/Docs'] }),
          revokeFolderAccess: async (path: string) => ({
            revoked: path === '/Users/tester/Docs',
            paths: [],
          }),
        },
      },
    }

    const granted = await requestFolderAccess({ title: 'Choose workspace' })
    expect(granted).toEqual({
      canceled: false,
      path: '/Users/tester/Docs',
      paths: ['/Users/tester/Docs'],
      backendUrl: 'http://127.0.0.1:4321',
    })
    expect(await grantedFolders()).toEqual(['/Users/tester/Docs'])
    expect(await revokeFolderAccess('/Users/tester/Docs')).toEqual({ revoked: true, paths: [] })
    expect(dialog.requestFolderAccess).toBe(requestFolderAccess)
  })

  it('reads clipboard history snapshots and falls back to navigator.clipboard outside Craft', async () => {
    g.window = {
      craft: {
        clipboard: {
          historySnapshot: async (since: number) => ({
            changeCount: since + 2,
            text: 'copied snippet',
            blocked: false,
            sourceBundleId: 'com.apple.Terminal',
          }),
        },
      },
    }

    const snap = await historySnapshot(10)
    expect(snap).toEqual({
      changeCount: 12,
      text: 'copied snippet',
      blocked: false,
      sourceBundleId: 'com.apple.Terminal',
    })

    // Browser fallback outside Craft
    let stored = ''
    g.window = {}
    g.navigator = {
      clipboard: {
        writeText: async (text: string) => {
          stored = text
        },
        readText: async () => stored,
      },
    }
    await clipboard.writeText('hello web')
    expect(await clipboard.readText()).toBe('hello web')
  })
})

describe('desktop app bridge delegation', () => {
  it('delegates displays, shortcuts, power blockers, and appearance to native namespaces', async () => {
    const calls: string[] = []
    g.window = {
      craft: {
        screen: {
          getDisplays: async () => [{ id: '1', name: 'Built-in', width: 1440, height: 900, scaleFactor: 2, isPrimary: true, bounds: { x: 0, y: 0, width: 1440, height: 900 }, workArea: { x: 0, y: 25, width: 1440, height: 875 } }],
          getPrimary: async () => ({ id: '1', name: 'Built-in', width: 1440, height: 900, scaleFactor: 2, isPrimary: true, bounds: { x: 0, y: 0, width: 1440, height: 900 }, workArea: { x: 0, y: 25, width: 1440, height: 875 } }),
        },
        shortcuts: {
          register: async (id: string, acc: string) => {
            calls.push(`register:${id}:${acc}`)
          },
          unregister: async (id: string) => {
            calls.push(`unregister:${id}`)
          },
          unregisterAll: async () => {
            calls.push('unregisterAll')
          },
          isRegistered: async (id: string) => id === 'CmdOrCtrl+K',
        },
        power: {
          preventSleep: async (reason: string) => {
            calls.push(`preventSleep:${reason}`)
          },
          allowSleep: async () => {
            calls.push('allowSleep')
          },
        },
        theme: {
          get: async () => ({ appearance: 'dark', dark: true }),
        },
        system: {
          accentColor: async () => '#007aff',
          locale: async () => 'en_US',
        },
      },
    }

    const displays = await app.getDisplays()
    expect(displays).toHaveLength(1)
    expect((await app.getPrimaryDisplay()).isPrimary).toBe(true)

    expect(await app.registerShortcut('CmdOrCtrl+K', () => {})).toBe(true)
    expect(await app.isShortcutRegistered('CmdOrCtrl+K')).toBe(true)
    await app.unregisterShortcut('CmdOrCtrl+K')
    await app.unregisterAllShortcuts()

    const blockerId = await app.startPowerSaveBlocker('prevent-display-sleep')
    expect(await app.isPowerSaveBlockerActive(blockerId)).toBe(true)
    await app.stopPowerSaveBlocker(blockerId)
    expect(await app.isPowerSaveBlockerActive(blockerId)).toBe(false)

    expect(await app.getAppearance()).toBe('dark')
    expect(await app.getAccentColor()).toBe('#007aff')
    expect(await app.getLocale()).toBe('en_US')

    expect(calls).toEqual([
      'register:CmdOrCtrl+K:CmdOrCtrl+K',
      'unregister:CmdOrCtrl+K',
      'unregisterAll',
      'preventSleep:prevent-display-sleep',
      'allowSleep',
    ])
  })
})
