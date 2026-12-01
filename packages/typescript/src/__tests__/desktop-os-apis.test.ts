import { afterEach, describe, expect, it } from 'bun:test'
import { pdf, printing } from '../api/printing'
import { autoLaunch, deepLink, dragDrop, localServer, shell, system } from '../api/shell'

const g = globalThis as Record<string, any>
const origWindow = g.window

afterEach(() => {
  if (origWindow === undefined)
    delete g.window
  else
    g.window = origWindow
})

describe('shell, dragDrop, deepLink, autoLaunch, localServer, and system APIs', () => {
  it('delegates OS integration calls cleanly to window.craft namespaces', async () => {
    const calls: Array<[string, ...any[]]> = []
    let dropCb: ((e: any) => void) | null = null
    let urlCb: ((e: any) => void) | null = null
    let reqCb: ((e: any) => void) | null = null

    g.window = {
      craft: {
        shell: {
          openExternal: async (url: string) => calls.push(['openExternal', url]),
          openPath: async (p: string) => calls.push(['openPath', p]),
          showInFinder: async (p: string) => calls.push(['showInFinder', p]),
          getEnv: async (k: string) => (k === 'HOME' ? '/Users/tester' : undefined),
          setEnv: async (k: string, v: string) => calls.push(['setEnv', k, v]),
        },
        dragOut: {
          start: async (paths: string[], opts?: any) => calls.push(['dragOut', paths, opts]),
        },
        onFileDrop: (cb: (e: any) => void) => {
          dropCb = cb
          return () => {
            dropCb = null
          }
        },
        deepLink: {
          getInitialUrl: () => 'myapp://open/42',
          onUrl: (cb: (e: any) => void) => {
            urlCb = cb
            return () => {
              urlCb = null
            }
          },
        },
        autoLaunch: {
          enable: async () => true,
          disable: async () => true,
          isEnabled: async () => true,
        },
        localServer: {
          start: async (port: number, host: string) => ({ port: port || 54321, host }),
          stop: async () => calls.push(['localServer.stop']),
          respond: async (opts: any) => calls.push(['localServer.respond', opts]),
          onRequest: (cb: (e: any) => void) => {
            reqCb = cb
            return () => {
              reqCb = null
            }
          },
        },
        system: {
          accentColor: async () => '#007aff',
          highlightColor: async () => '#b3d7ff',
          language: async () => 'en',
          locale: async () => 'en_US',
          timezone: async () => 'America/Los_Angeles',
          is24HourTime: async () => false,
          reduceMotion: async () => true,
          reduceTransparency: async () => false,
          increaseContrast: async () => true,
          systemVersion: async () => '15.3',
          hostname: async () => 'studio.local',
          username: async () => 'chris',
          openPreferences: async () => calls.push(['openPreferences']),
        },
      },
    }

    await shell.openExternal('https://craft.dev')
    await shell.openPath('/tmp/report.pdf')
    await shell.showInFinder('/tmp/report.pdf')
    expect(await shell.getEnv('HOME')).toBe('/Users/tester')
    await shell.setEnv('CRAFT_MODE', 'native')

    await dragDrop.startDragOut('/tmp/export.png')
    const dropped: string[][] = []
    const offDrop = dragDrop.onFileDrop(e => dropped.push(e.paths))
    dropCb!({ paths: ['/tmp/a.png', '/tmp/b.png'] })
    offDrop()
    expect(dropped).toEqual([['/tmp/a.png', '/tmp/b.png']])

    expect(await deepLink.getInitialUrl()).toBe('myapp://open/42')
    const urls: string[] = []
    const offUrl = deepLink.onUrl(e => urls.push(e.url))
    urlCb!({ url: 'myapp://settings' })
    offUrl()
    expect(urls).toEqual(['myapp://settings'])

    expect(await autoLaunch.enable()).toBe(true)
    expect(await autoLaunch.isEnabled()).toBe(true)
    expect(await autoLaunch.disable()).toBe(true)

    const srv = await localServer.start(0, '127.0.0.1')
    expect(srv.port).toBe(54321)
    const reqs: string[] = []
    const offReq = localServer.onRequest(e => reqs.push(e.path ?? ''))
    reqCb!({ method: 'GET', path: '/callback?code=abc' })
    offReq()
    expect(reqs).toEqual(['/callback?code=abc'])
    await localServer.respond({ status: 200, body: 'Signed in!' })
    await localServer.stop()

    expect(await system.accentColor()).toBe('#007aff')
    expect(await system.timezone()).toBe('America/Los_Angeles')
    expect(await system.reduceMotion()).toBe(true)
    expect(await system.increaseContrast()).toBe(true)
    expect(await system.username()).toBe('chris')
    await system.openPreferences()

    expect(calls.some(c => c[0] === 'openExternal' && c[1] === 'https://craft.dev')).toBe(true)
    expect(calls.some(c => c[0] === 'dragOut')).toBe(true)
    expect(calls.some(c => c[0] === 'localServer.stop')).toBe(true)
    expect(calls.some(c => c[0] === 'openPreferences')).toBe(true)
  })

  it('rejects dragDrop.startDragOut when given no valid paths', async () => {
    await expect(dragDrop.startDragOut([])).rejects.toThrow(/at least one file path/)
  })
})

describe('printing and pdf APIs', () => {
  it('delegates print, printToPDF, countPages, and extractText', async () => {
    let printed = false
    g.window = {
      craft: {
        printing: {
          print: async () => {
            printed = true
          },
          printToPDF: async (path: string) => ({ ok: true, path }),
        },
        pdf: {
          countPages: async () => 5,
          extractText: async () => 'Invoice #1042',
        },
      },
    }

    await printing.print()
    expect(printed).toBe(true)
    expect(await printing.printToPDF('/tmp/out.pdf')).toEqual({ ok: true, path: '/tmp/out.pdf' })
    expect(await pdf.countPages('/tmp/out.pdf')).toBe(5)
    expect(await pdf.extractText('/tmp/out.pdf')).toBe('Invoice #1042')
  })
})
