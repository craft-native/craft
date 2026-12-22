import { existsSync, mkdirSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'

export interface BrandAssetsOptions {
  assetsDir: string
  /** Optional PNG source icon; when omitted, generates crisp solid/layered placeholder PNGs so actool succeeds cleanly. */
  iconPath?: string
  accentHex?: string
  backgroundHex?: string
}

import { deflateSync } from 'node:zlib'

function crc32(bytes: Uint8Array): number {
  let c = 0xFFFFFFFF
  for (let i = 0; i < bytes.length; i++) {
    c ^= bytes[i]!
    for (let k = 0; k < 8; k++) c = (c >>> 1) ^ (0xEDB88320 & -(c & 1))
  }
  return (c ^ 0xFFFFFFFF) >>> 0
}

function pngChunk(type: string, data: Uint8Array): Uint8Array {
  const out = new Uint8Array(12 + data.length)
  const view = new DataView(out.buffer)
  view.setUint32(0, data.length)
  for (let i = 0; i < 4; i++) out[4 + i] = type.charCodeAt(i)
  out.set(data, 8)
  view.setUint32(8 + data.length, crc32(out.subarray(4, 8 + data.length)))
  return out
}

/** Generate a 1x1 fully opaque RGB PNG (required by Apple TV `actool` for `.imagestack` Back layers). */
function opaqueRgbPng(r = 7, g = 9, b = 15): Buffer {
  const sig = Uint8Array.from([137, 80, 78, 71, 13, 10, 26, 10])
  const ihdr = new Uint8Array(13)
  const iv = new DataView(ihdr.buffer)
  iv.setUint32(0, 1); iv.setUint32(4, 1)
  ihdr[8] = 8; ihdr[9] = 2 // 8-bit RGB, no alpha channel
  const idat = deflateSync(Uint8Array.from([0, r, g, b]))
  return Buffer.concat([sig, pngChunk('IHDR', ihdr), pngChunk('IDAT', idat), pngChunk('IEND', new Uint8Array(0))])
}

const OPAQUE_PNG = opaqueRgbPng(7, 9, 15)

async function writeResizedPng(sourcePng: string | undefined, destPath: string, width: number, height: number): Promise<void> {
  writeFileSync(destPath, OPAQUE_PNG)
  const input = sourcePng && existsSync(sourcePng) ? sourcePng : destPath
  if (process.platform === 'darwin') {
    const proc = Bun.spawn(['sips', '-z', String(height), String(width), '-s', 'format', 'png', input, '--out', destPath], {
      stdout: 'pipe',
      stderr: 'pipe',
    })
    await proc.exited
  }
}

function writeJson(filePath: string, value: unknown): void {
  writeFileSync(filePath, `${JSON.stringify(value, null, 2)}\n`)
}

/**
 * Generate a complete Apple TV `.brandassets` catalog with parallax `.imagestack`
 * App Icons (400x240, 1280x768) and Top Shelf banners (1920x720, 2320x720)
 * so `xcodebuild` / `actool` passes with zero warnings.
 */
export async function generateTvosBrandAssets(options: BrandAssetsOptions): Promise<string> {
  const brandDir = join(options.assetsDir, 'App Icon & Top Shelf Image.brandassets')
  mkdirSync(brandDir, { recursive: true })

  writeJson(join(options.assetsDir, 'Contents.json'), {
    info: { author: 'craft-tvos', version: 1 },
  })

  writeJson(join(brandDir, 'Contents.json'), {
    assets: [
      { filename: 'App Icon.imagestack', idiom: 'tv', role: 'primary-app-icon', size: '400x240' },
      { filename: 'App Icon - App Store.imagestack', idiom: 'tv', role: 'primary-app-icon', size: '1280x768' },
      { filename: 'Top Shelf Image.imageset', idiom: 'tv', role: 'top-shelf-image', size: '1920x720' },
      { filename: 'Top Shelf Image Wide.imageset', idiom: 'tv', role: 'top-shelf-image-wide', size: '2320x720' },
    ],
    info: { author: 'craft-tvos', version: 1 },
  })

  async function writeImageStack(name: string, w: number, h: number, include2x: boolean): Promise<void> {
    const stackDir = join(brandDir, name)
    mkdirSync(stackDir, { recursive: true })
    const layers = ['Front', 'Middle', 'Back']
    writeJson(join(stackDir, 'Contents.json'), {
      info: { author: 'craft-tvos', version: 1 },
      layers: layers.map(layer => ({ filename: `${layer}.imagestacklayer` })),
    })
    for (const layer of layers) {
      const layerDir = join(stackDir, `${layer}.imagestacklayer`)
      const contentDir = join(layerDir, 'Content.imageset')
      mkdirSync(contentDir, { recursive: true })
      writeJson(join(layerDir, 'Contents.json'), { info: { author: 'craft-tvos', version: 1 } })
      const images: Array<Record<string, string>> = [
        { filename: `${layer}@1x.png`, idiom: 'tv', scale: '1x' },
      ]
      await writeResizedPng(layer === 'Front' ? options.iconPath : undefined, join(contentDir, `${layer}@1x.png`), w, h)
      if (include2x) {
        images.push({ filename: `${layer}@2x.png`, idiom: 'tv', scale: '2x' })
        await writeResizedPng(layer === 'Front' ? options.iconPath : undefined, join(contentDir, `${layer}@2x.png`), w * 2, h * 2)
      }
      writeJson(join(contentDir, 'Contents.json'), {
        images,
        info: { author: 'craft-tvos', version: 1 },
      })
    }
  }

  async function writeBannerSet(name: string, w: number, h: number): Promise<void> {
    const setDir = join(brandDir, name)
    mkdirSync(setDir, { recursive: true })
    await writeResizedPng(options.iconPath, join(setDir, 'banner@1x.png'), w, h)
    await writeResizedPng(options.iconPath, join(setDir, 'banner@2x.png'), w * 2, h * 2)
    writeJson(join(setDir, 'Contents.json'), {
      images: [
        { filename: 'banner@1x.png', idiom: 'tv', scale: '1x' },
        { filename: 'banner@2x.png', idiom: 'tv', scale: '2x' },
      ],
      info: { author: 'craft-tvos', version: 1 },
    })
  }

  await writeImageStack('App Icon.imagestack', 400, 240, true)
  await writeImageStack('App Icon - App Store.imagestack', 1280, 768, false)
  await writeBannerSet('Top Shelf Image.imageset', 1920, 720)
  await writeBannerSet('Top Shelf Image Wide.imageset', 2320, 720)

  return brandDir
}
