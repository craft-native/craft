import { afterEach, describe, expect, it } from 'bun:test'
import { createHash } from 'node:crypto'
import { existsSync, mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { AutoUpdater } from '../updater'

const originalFetch = globalThis.fetch
const directories: string[] = []
afterEach(() => {
  globalThis.fetch = originalFetch
  for (const directory of directories.splice(0)) rmSync(directory, { recursive: true, force: true })
})

describe('an update file the platform cannot install', () => {
  for (const [platform, file] of [['linux', 'update.zip'], ['win32', 'update.tar.gz']] as const) {
    it(`is refused on ${platform}, not reported as installed`, async () => {
      const directory = mkdtempSync(join(tmpdir(), 'craft-update-unsupported-'))
      directories.push(directory)
      const payload = 'archive'
      let relaunches = 0
      const phases: string[] = []
      const updater = new AutoUpdater({
        updateUrl: 'https://example.com/update.json',
        currentVersion: '1.0.0',
        appPath: join(directory, 'Fixture'),
        downloadDir: directory,
        autoDownload: false,
        allowUnsignedUpdates: true,
        relaunch: () => { relaunches++ },
      })
      ;(updater as unknown as { getPlatform: () => string }).getPlatform = () => platform
      updater.on('error', () => {})
      updater.on('download-progress', progress => phases.push(progress.phase))
      globalThis.fetch = (async (url: string | URL | Request) => String(url).includes('update.json')
        ? Response.json({ version: '1.0.1', releaseDate: '2026-01-01', platforms: { [platform]: { url: `https://example.com/${file}`, size: payload.length, sha256: createHash('sha256').update(payload).digest('hex') } } })
        : new Response(payload)) as unknown as typeof fetch

      await updater.checkForUpdates()
      const path = await updater.downloadUpdate()
      expect(path).toEndWith(file)
      await expect(updater.installUpdate()).rejects.toThrow(`cannot install ${file}`)
      expect(relaunches).toBe(0)
      expect(phases).not.toContain('done')
      expect(existsSync(path!)).toBe(true)
    })
  }
})
