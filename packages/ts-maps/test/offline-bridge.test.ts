import { describe, expect, it } from 'bun:test'
import {
  BRIDGE_NAMESPACE,
  mapEventName,
  type MapBridgeEvent,
  type TypedMapBridgeRequest,
} from '../src/bridge-protocol.js'
import { createFilesystemTileCache } from '../src/offlineRegion.js'
import {
  defaultMapCamera,
  defaultMapConfiguration,
  markerColorHex,
  strokePatternDashes,
} from '../src/types.js'

describe('@craft-native/ts-maps bridge protocol, defaults, and offline cache', () => {
  it('exposes the bridge namespace and formats all map event names', () => {
    expect(BRIDGE_NAMESPACE).toBe('ts_maps')

    const eventTypes: Array<MapBridgeEvent['type']> = [
      'tap',
      'markerTap',
      'regionChanged',
      'cameraChanged',
    ]
    expect(eventTypes.map(mapEventName)).toEqual([
      'map:tap',
      'map:markerTap',
      'map:regionChanged',
      'map:cameraChanged',
    ])

    const req: TypedMapBridgeRequest = {
      method: 'setCamera',
      params: { camera: defaultMapCamera, animated: true },
    }
    expect(req.method).toBe('setCamera')
  })

  it('exposes default camera, configuration, marker colors, and stroke dashes matching Zig core', () => {
    expect(defaultMapCamera).toEqual({
      center: { latitude: 0, longitude: 0 },
      zoom: 15,
      pitch: 0,
      heading: 0,
    })

    expect(defaultMapConfiguration.provider).toBe('ts_maps')
    expect(defaultMapConfiguration.map_type).toBe('standard')
    expect(defaultMapConfiguration.is_scroll_enabled).toBe(true)
    expect(defaultMapConfiguration.is_zoom_enabled).toBe(true)
    expect(defaultMapConfiguration.is_rotate_enabled).toBe(true)
    expect(defaultMapConfiguration.shows_user_location).toBe(false)
    expect(defaultMapConfiguration.min_zoom).toBe(0)
    expect(defaultMapConfiguration.max_zoom).toBe(22)

    expect(markerColorHex.red).toBe('#ff3b30')
    expect(markerColorHex.green).toBe('#34c759')
    expect(markerColorHex.blue).toBe('#007aff')
    expect(markerColorHex.purple).toBe('#af52de')
    expect(markerColorHex.orange).toBe('#ff9500')
    expect(markerColorHex.yellow).toBe('#ffcc00')
    expect(markerColorHex.cyan).toBe('#32ade6')
    expect(markerColorHex.magenta).toBe('#ff2d55')

    expect(strokePatternDashes.solid).toEqual([])
    expect(strokePatternDashes.dashed).toEqual([10, 5])
    expect(strokePatternDashes.dotted).toEqual([2, 2])
    expect(strokePatternDashes.dash_dot).toEqual([10, 5, 2, 5])
  })

  it('creates a standalone TileCache backed by the Craft filesystem adapter', () => {
    const cache = createFilesystemTileCache('/app/tiles', { maxEntries: 64 })
    expect(cache).toBeDefined()
    expect(typeof cache.get).toBe('function')
    expect(typeof cache.put).toBe('function')
    expect(typeof cache.clear).toBe('function')
  })
})
