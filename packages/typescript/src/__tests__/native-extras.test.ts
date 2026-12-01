import { afterEach, describe, expect, it } from 'bun:test'
import {
  bluetooth,
  bonjour,
  fileAssociations,
  focus,
  iap,
  nativeLog,
  tags,
  updater,
} from '../api/native-extras'

const g = globalThis as Record<string, any>
const origWindow = g.window

afterEach(() => {
  if (origWindow === undefined)
    delete g.window
  else
    g.window = origWindow
})

describe('native platform extras APIs', () => {
  it('delegates focus, bluetooth, bonjour, updater, iap, nativeLog, tags, and fileAssociations cleanly', async () => {
    const logs: string[] = []
    let foundCb: ((svc: any) => void) | null = null
    let btCb: ((dev: any) => void) | null = null

    g.window = {
      craft: {
        focus: {
          getStatus: async () => ({ focused: true }),
          requestAuthorization: async () => 'authorized',
          setEnabled: async (on: boolean) => ({ ok: on }),
          runShortcut: async (name: string) => ({ ran: name }),
          listShortcuts: async () => ['Work Mode'],
          listShortcutsResult: async () => ({ shortcuts: ['Work Mode'], canList: true }),
        },
        bluetooth: {
          isEnabled: async () => true,
          powerState: async () => 'poweredOn',
          connectedDevices: async () => [{ id: 'dev-1', name: 'AirPods' }],
          pairedDevices: async () => [{ id: 'dev-1', name: 'AirPods', paired: true }],
          startDiscovery: async () => {},
          stopDiscovery: async () => {},
          isDiscovering: async () => true,
          connect: async () => {},
          disconnect: async () => {},
          openPreferences: async () => {},
          onDeviceFound: (cb: (dev: any) => void) => {
            btCb = cb
            return () => {
              btCb = null
            }
          },
        },
        bonjour: {
          browse: async (type: string) => ({ type }),
          stop: async () => {},
          onFound: (cb: (svc: any) => void) => {
            foundCb = cb
            return () => {
              foundCb = null
            }
          },
        },
        updater: {
          checkForUpdates: async () => {},
          checkInBackground: async () => {},
          setAutomaticChecks: async () => {},
          setCheckInterval: async () => {},
          setFeedURL: async () => {},
          getLastUpdateCheckDate: async () => '2026-11-30T00:00:00Z',
          getUpdateInfo: async () => ({ version: '2.0.0' }),
        },
        iap: {
          isAvailable: async () => true,
          getProducts: async (ids: string[]) => ids.map(id => ({ id, price: '$9.99' })),
          purchase: async (productId: string) => ({ productId, transactionId: 'tx_1' }),
          restorePurchases: async () => ({ restored: 1 }),
          finishTransaction: async () => {},
          getReceiptData: async () => 'base64-receipt',
        },
        log: {
          debug: async (m: string) => logs.push(`debug:${m}`),
          info: async (m: string) => logs.push(`info:${m}`),
          warn: async (m: string) => logs.push(`warn:${m}`),
          error: async (m: string) => logs.push(`error:${m}`),
        },
        tags: {
          get: async () => ['Red', 'Work'],
          set: async () => true,
          clear: async () => true,
        },
        fileAssociations: {
          getDefault: async () => 'dev.craft.editor',
          setDefault: async () => true,
        },
      },
    }

    expect(await focus.getStatus()).toEqual({ focused: true })
    expect(await focus.requestAuthorization()).toBe('authorized')
    expect(await focus.listShortcuts()).toEqual(['Work Mode'])
    expect(await focus.listShortcutsResult()).toEqual({ shortcuts: ['Work Mode'], canList: true })

    expect(await bluetooth.isEnabled()).toBe(true)
    expect(await bluetooth.powerState()).toBe('poweredOn')
    expect(await bluetooth.connectedDevices()).toEqual([{ id: 'dev-1', name: 'AirPods' }])
    const btSeen: string[] = []
    const offBt = bluetooth.onDeviceFound(d => btSeen.push(d.id))
    btCb!({ id: 'ble-99' })
    offBt()
    expect(btSeen).toEqual(['ble-99'])

    await bonjour.browse('_http._tcp')
    const svcSeen: string[] = []
    const offSvc = bonjour.onFound(s => svcSeen.push(s.name ?? ''))
    foundCb!({ name: 'Kitchen Printer' })
    offSvc()
    expect(svcSeen).toEqual(['Kitchen Printer'])

    expect(await updater.getLastUpdateCheckDate()).toBe('2026-11-30T00:00:00Z')
    expect(await updater.getUpdateInfo()).toEqual({ version: '2.0.0' })

    expect(await iap.isAvailable()).toBe(true)
    expect(await iap.getProducts(['pro_monthly'])).toEqual([{ id: 'pro_monthly', price: '$9.99' }])
    expect(await iap.purchase('pro_monthly')).toEqual({ productId: 'pro_monthly', transactionId: 'tx_1' })
    expect(await iap.getReceiptData()).toBe('base64-receipt')

    await nativeLog.info('started')
    await nativeLog.error('oops')
    expect(logs).toEqual(['info:started', 'error:oops'])

    expect(await tags.get('/tmp/doc.pdf')).toEqual(['Red', 'Work'])
    expect(await tags.set('/tmp/doc.pdf', 'Green')).toBe(true)
    expect(await tags.clear('/tmp/doc.pdf')).toBe(true)

    expect(await fileAssociations.getDefault('public.plain-text')).toBe('dev.craft.editor')
    expect(await fileAssociations.setDefault('public.plain-text', 'dev.craft.editor')).toBe(true)
  })
})
