import { cp, mkdir, rm } from 'node:fs/promises'
import { resolve } from 'node:path'

const root = import.meta.dir
const dist = resolve(root, 'dist')

await rm(dist, { recursive: true, force: true })
await mkdir(dist, { recursive: true })

async function build(
  entrypoints: string[],
  outdir: string,
  options: { target?: 'bun' | 'browser' | 'node'; splitting?: boolean; rootDir?: string } = {},
): Promise<void> {
  const result = await Bun.build({
    entrypoints: entrypoints.map(entry => resolve(root, entry)),
    outdir: resolve(root, outdir),
    root: options.rootDir ? resolve(root, options.rootDir) : undefined,
    target: options.target ?? 'bun',
    format: 'esm',
    splitting: options.splitting ?? false,
    sourcemap: 'none',
  })
  if (!result.success) {
    for (const log of result.logs) console.error(log)
    throw new Error(`Failed to build ${entrypoints.join(', ')}`)
  }
}

// Mobile builders are private workspace packages, so the public CLI carries
// their implementation and templates instead of importing unpublished peers.
await build(['../ios/src/index.ts'], 'dist/ios/src')
await build(['../android/src/index.ts'], 'dist/android/src')
await build(['../macos/src/index.ts'], 'dist/macos/src')
// scripts/tsc.ts, not `bunx tsc`: PATH is not trustworthy in CI. See that file.
await Bun.$`bun ${resolve(root, 'scripts/tsc.ts')} ${resolve(root, '../ios/src/index.ts')} --declaration --emitDeclarationOnly --module esnext --target esnext --moduleResolution bundler --types bun --skipLibCheck --ignoreConfig --rootDir ${resolve(root, '..')} --outDir ${dist}`
await Bun.$`bun ${resolve(root, 'scripts/tsc.ts')} ${resolve(root, '../android/src/index.ts')} --declaration --emitDeclarationOnly --module esnext --target esnext --moduleResolution bundler --types bun --skipLibCheck --ignoreConfig --rootDir ${resolve(root, '..')} --outDir ${dist}`
await cp(resolve(root, '../ios/templates'), resolve(dist, 'ios/templates'), { recursive: true })
await cp(resolve(root, '../android/templates'), resolve(dist, 'android/templates'), { recursive: true })
await Bun.$`bun ${resolve(root, 'scripts/tsc.ts')} ${resolve(root, '../macos/src/index.ts')} --declaration --emitDeclarationOnly --module esnext --target esnext --moduleResolution bundler --types bun --skipLibCheck --ignoreConfig --outDir ${resolve(dist, 'macos/src')}`
await cp(resolve(root, '../macos/templates'), resolve(dist, 'macos/templates'), { recursive: true })
await cp(resolve(root, '../zig/src/native_layout.zig'), resolve(dist, 'macos/templates/native_layout.zig'))
await cp(resolve(root, '../ios/templates/CraftNativeMutation.swift'), resolve(dist, 'macos/templates/CraftNativeMutation.swift'))

// Runtime data assets used by packaging, scaffolding, and mobile testing.
await cp(resolve(root, 'assets'), resolve(dist, 'assets'), { recursive: true })
await cp(resolve(root, '../../templates/projects'), resolve(dist, 'templates/projects'), { recursive: true })
await cp(resolve(root, 'fixtures/media-cache'), resolve(dist, 'testing/media-cache'), { recursive: true })

// Bun/Node ESM entrypoints with code splitting so shared modules are emitted once.
await build(
  ['src/index.ts', 'src/package.ts', 'src/updater/index.ts', 'src/security/index.ts', 'src/mobile-testing.ts'],
  'dist',
  { target: 'bun', splitting: true, rootDir: 'src' },
)

// Browser-safe ESM entrypoints with code splitting (zero node:* imports).
await build(
  ['src/mobile.ts', 'src/browser.ts', 'src/client.ts', 'src/security/browser.ts'],
  'dist',
  { target: 'browser', splitting: true, rootDir: 'src' },
)

await Bun.$`bun build ${resolve(root, 'src/index.ts')} --outfile ${resolve(dist, 'index.cjs')} --format cjs --target node`
await Bun.$`bun build ${resolve(root, 'bin/cli.ts')} --outfile ${resolve(dist, 'cli.js')} --format esm --target bun`
await Bun.$`chmod +x ${resolve(dist, 'cli.js')}`
