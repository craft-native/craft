import { afterAll, expect, test } from 'bun:test'
import { existsSync, rmSync, writeFileSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { createTempDir, removeAllTempDirs } from '../packages/typescript/src/temp-dir'

// Every scratch directory this file made goes when the file is done (#357).
afterAll(removeAllTempDirs)

const root = resolve(import.meta.dir, '..')
const adapterDir = join(root, 'packages/ts-maps')
const tsc = join(root, 'packages/typescript/scripts/tsc.ts')

// The adapter's public declarations import and re-export `ts-maps`, so a
// consumer that installs only the adapter must get it too (#455). This packs
// the adapter as npm would, installs it on its own outside the workspace, and
// type-checks a consumer that names nothing but the adapter.
//
// As of ts-maps@^0.7.7, all strict declaration defects tracked in #585
// (ProjectionLike, the PMTiles ambient generator, and extensionless relative
// re-exports under moduleResolution: nodenext) are resolved, so a strict
// `skipLibCheck: false` consumer must produce zero diagnostics under both
// `bundler` and `nodenext`.

const consumer = `
import {
  LatLng,
  createMap,
  createMapView,
  latLngToCraftCoord,
  craftCoordToLatLng,
  type Coordinate,
  type MapCamera,
} from '@craft-native/ts-maps'

// Re-exported straight from ts-maps.
const point: LatLng = new LatLng(51.5, -0.12)
void createMap
// The adapter's own surface, in terms of ts-maps' types.
const coord: Coordinate = latLngToCraftCoord(point)
const back: LatLng = craftCoordToLatLng(coord)
const camera: MapCamera | undefined = undefined
void [back, camera, createMapView]

// @ts-expect-error a Craft coordinate's latitude is a number
const wrong: string = coord.latitude
// @ts-expect-error the adapter takes a ts-maps LatLng, not a bare pair
latLngToCraftCoord([51.5, -0.12])
void wrong
`

function run(args: string[], cwd: string): { code: number, output: string } {
  const result = Bun.spawnSync([process.execPath, ...args], { cwd, stdout: 'pipe', stderr: 'pipe' })
  return { code: result.exitCode, output: `${result.stdout}${result.stderr}` }
}

function must(args: string[], cwd: string): void {
  const { code, output } = run(args, cwd)
  if (code !== 0) throw new Error(`${args.join(' ')} failed:\n${output}`)
}

function typeCheck(
  cwd: string,
  entry: string,
  moduleResolution: 'bundler' | 'nodenext',
  skipLibCheck: boolean,
): string[] {
  const module = moduleResolution === 'nodenext' ? 'nodenext' : 'esnext'
  const { output } = run([
    tsc, entry, '--noEmit', '--strict', '--skipLibCheck', String(skipLibCheck),
    '--module', module, '--moduleResolution', moduleResolution, '--target', 'esnext',
    '--lib', 'esnext,dom', '--types', '', '--ignoreConfig',
  ], cwd)
  return output.split('\n').map(line => line.trim()).filter(line => line.includes('error TS'))
}

test('the packed maps adapter type-checks on its own, with ts-maps arriving as its dependency', () => {
  const temp = createTempDir('craft-ts-maps-package-')
  try {
    must(['run', 'build'], adapterDir)
    must(['pm', 'pack', '--filename', join(temp, 'adapter.tgz')], adapterDir)
    writeFileSync(join(temp, 'package.json'), JSON.stringify({
      private: true,
      type: 'module',
      dependencies: { '@craft-native/ts-maps': `file:${join(temp, 'adapter.tgz')}` },
    }))
    must(['install'], temp)
    must(['install', '--frozen-lockfile'], temp)
    // Nothing but the adapter was asked for, so ts-maps is there only because
    // the adapter depends on it.
    expect(existsSync(join(temp, 'node_modules/ts-maps/package.json'))).toBe(true)

    writeFileSync(join(temp, 'consumer.ts'), consumer)

    // Strict check with skipLibCheck: false must report zero diagnostics across
    // both @craft-native/ts-maps and its transitive ts-maps@^0.7.7 declarations
    // under both bundler and nodenext module resolution.
    expect(typeCheck(temp, 'consumer.ts', 'bundler', false)).toEqual([])
    expect(typeCheck(temp, 'consumer.ts', 'bundler', true)).toEqual([])
    expect(typeCheck(temp, 'consumer.ts', 'nodenext', false)).toEqual([])
    expect(typeCheck(temp, 'consumer.ts', 'nodenext', true)).toEqual([])

    // Under strict nodenext, the root entrypoint and every subpath export
    // (`./adapters`, `./types`, `./bridge-protocol`) must pass with zero
    // diagnostics and zero TS2834 relative specifier errors.
    writeFileSync(join(temp, 'nodenext-consumer.mts'), `
import {
  LatLng,
  createMap,
  createMapView,
  type MapCamera,
} from '@craft-native/ts-maps'
import {
  craftCoordToLatLng,
  latLngToCraftCoord,
} from '@craft-native/ts-maps/adapters'
import {
  BRIDGE_NAMESPACE,
  mapEventName,
  type MapBridgeEvent,
  type TypedMapBridgeRequest,
} from '@craft-native/ts-maps/bridge-protocol'
import {
  defaultMapCamera,
  defaultMapConfiguration,
  markerColorHex,
  strokePatternDashes,
  type Coordinate,
} from '@craft-native/ts-maps/types'

const point: LatLng = new LatLng(51.5, -0.12)
const roundTripped: Coordinate = latLngToCraftCoord(point)
const back: LatLng = craftCoordToLatLng(roundTripped)
const camera: MapCamera | undefined = undefined
const ns: 'ts_maps' = BRIDGE_NAMESPACE
const ev: string = mapEventName('markerTap')
const coord: Coordinate = { latitude: 37.7749, longitude: -122.4194 }
const req: TypedMapBridgeRequest = { method: 'deselectAll', params: {} }
const event: MapBridgeEvent = { type: 'tap', coordinate: coord }
void [
  back,
  camera,
  createMap,
  createMapView,
  ns,
  ev,
  req,
  event,
  defaultMapCamera.zoom,
  defaultMapConfiguration.provider,
  markerColorHex.blue,
  strokePatternDashes.dashed,
]

// @ts-expect-error a Craft coordinate's latitude is a number
const wrongLat: string = roundTripped.latitude
void wrongLat
`)
    expect(typeCheck(temp, 'nodenext-consumer.mts', 'nodenext', false)).toEqual([])
  }
  finally {
    rmSync(temp, { recursive: true, force: true })
  }
}, 180_000)
