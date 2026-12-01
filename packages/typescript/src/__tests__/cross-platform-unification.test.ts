import { afterEach, describe, expect, it } from 'bun:test'
import { biometrics, location, network, permissions } from '../api/mobile'

const g = globalThis as Record<string, any>
const origWindow = g.window

afterEach(() => {
  if (origWindow === undefined)
    delete g.window
  else
    g.window = origWindow
})

describe('cross-platform mobile + desktop API unification', () => {
  it('routes biometrics to desktop Touch ID (window.craft.biometric) when mobile biometrics is absent', async () => {
    let reasonSeen = ''
    g.window = {
      craft: {
        biometric: {
          isAvailable: async () => true,
          getBiometryType: async () => 'touchID',
          evaluate: async (reason: string) => {
            reasonSeen = reason
            return { success: true }
          },
        },
      },
    }

    expect(await biometrics.isAvailable()).toBe(true)
    expect(await biometrics.getBiometricType()).toBe('touchId')
    expect(await biometrics.authenticate('Unlock vault')).toBe(true)
    expect(reasonSeen).toBe('Unlock vault')
  })

  it('routes network.getStatus and network.onChange to desktop window.craft.network', async () => {
    let listener: ((detail: any) => void) | null = null
    g.window = {
      craft: {
        network: {
          connectionType: async () => 'wifi',
          onChange: (cb: (detail: any) => void) => {
            listener = cb
            return () => {
              listener = null
            }
          },
        },
      },
    }

    expect(await network.getStatus()).toEqual({ type: 'wifi', isConnected: true })

    const updates: Array<{ type: string, isConnected: boolean }> = []
    const off = network.onChange(s => updates.push(s))
    listener!({ type: 'none' })
    listener!({ type: 'ethernet', isConnected: true })
    off()

    expect(updates).toEqual([
      { type: 'none', isConnected: false },
      { type: 'ethernet', isConnected: true },
    ])
    expect(listener).toBeNull()
  })

  it('routes location.getCurrentPosition and watchPosition/clearWatch to desktop CoreLocation', async () => {
    let watching = false
    let updateCb: ((raw: any) => void) | null = null
    g.window = {
      craft: {
        location: {
          getCurrentLocation: async () => ({ latitude: 37.7749, longitude: -122.4194, accuracy: 5, timestamp: 1000 }),
          startWatching: async () => {
            watching = true
            return true
          },
          stopWatching: async () => {
            watching = false
          },
          onUpdate: (cb: (raw: any) => void) => {
            updateCb = cb
            return () => {
              updateCb = null
            }
          },
        },
      },
    }

    const pos = await location.getCurrentPosition()
    expect(pos.latitude).toBeCloseTo(37.7749)
    expect(pos.longitude).toBeCloseTo(-122.4194)

    const seen: number[] = []
    const watchId = location.watchPosition(loc => seen.push(loc.latitude))
    expect(watching).toBe(true)
    updateCb!({ latitude: 34.05, longitude: -118.25, accuracy: 10 })
    expect(seen).toEqual([34.05])

    location.clearWatch(watchId)
    expect(watching).toBe(false)
    expect(updateCb).toBeNull()
  })

  it('forwards permission name to permissions.openSettings on desktop', async () => {
    let openedName: string | undefined
    g.window = {
      craft: {
        permissions: {
          openSettings: async (name?: string) => {
            openedName = name
          },
        },
      },
    }

    await permissions.openSettings('camera')
    expect(openedName).toBe('camera')
  })
})
