import { cp, mkdir, readdir, readFile, rm, writeFile } from 'node:fs/promises'
import { join, resolve } from 'node:path'

const root = import.meta.dir
const dist = resolve(root, 'dist')

await rm(dist, { recursive: true, force: true })
await mkdir(dist, { recursive: true })

const excludeDsStore = (src: string): boolean => !src.endsWith('.DS_Store')

async function build(
  entrypoints: string[],
  outdir: string,
  options: { target?: 'bun' | 'browser' | 'node'; splitting?: boolean; rootDir?: string; external?: string[] } = {},
): Promise<void> {
  const result = await Bun.build({
    entrypoints: entrypoints.map(entry => resolve(root, entry)),
    outdir: resolve(root, outdir),
    root: options.rootDir ? resolve(root, options.rootDir) : undefined,
    target: options.target ?? 'bun',
    format: 'esm',
    splitting: options.splitting ?? false,
    minify: true,
    sourcemap: 'none',
    external: options.external,
  })
  if (!result.success) {
    for (const log of result.logs) console.error(log)
    throw new Error(`Failed to build ${entrypoints.join(', ')}`)
  }
}

async function rewriteEmittedMobileDeclarations(dir: string): Promise<void> {
  const entries = await readdir(dir, { withFileTypes: true })
  for (const entry of entries) {
    const fullPath = join(dir, entry.name)
    if (entry.isDirectory()) {
      await rewriteEmittedMobileDeclarations(fullPath)
      continue
    }
    if (!entry.name.endsWith('.d.ts')) continue
    const content = await readFile(fullPath, 'utf-8')
    const rewritten = content.replace(/(['"])\.\.\/\.\.\/typescript\/src\//g, '$1../../')
    if (rewritten !== content) {
      await writeFile(fullPath, rewritten, 'utf-8')
    }
  }
}

// Mobile builders are private workspace packages, so the public CLI carries
// their implementation and templates instead of importing unpublished peers.
await build(['../ios/src/index.ts'], 'dist/ios/src')
await build(['../android/src/index.ts'], 'dist/android/src')
await build(['../macos/src/index.ts'], 'dist/macos/src')
await build(['../tvos/src/index.ts'], 'dist/tvos/src')
// scripts/tsc.ts, not `bunx tsc`: PATH is not trustworthy in CI. See that file.
await Bun.$`bun ${resolve(root, 'scripts/tsc.ts')} ${resolve(root, '../ios/src/index.ts')} --declaration --emitDeclarationOnly --module esnext --target esnext --moduleResolution bundler --types bun --skipLibCheck --ignoreConfig --rootDir ${resolve(root, '..')} --outDir ${dist}`
await Bun.$`bun ${resolve(root, 'scripts/tsc.ts')} ${resolve(root, '../android/src/index.ts')} --declaration --emitDeclarationOnly --module esnext --target esnext --moduleResolution bundler --types bun --skipLibCheck --ignoreConfig --rootDir ${resolve(root, '..')} --outDir ${dist}`
await Bun.$`bun ${resolve(root, 'scripts/tsc.ts')} ${resolve(root, '../tvos/src/index.ts')} ${resolve(root, '../tvos/src/assets.d.ts')} --declaration --emitDeclarationOnly --module esnext --target esnext --moduleResolution bundler --types bun --skipLibCheck --ignoreConfig --rootDir ${resolve(root, '..')} --outDir ${dist}`
// Point mobile declarations at dist/*.d.ts directly and remove the leaked dist/typescript tree.
await rewriteEmittedMobileDeclarations(resolve(dist, 'ios/src'))
await rewriteEmittedMobileDeclarations(resolve(dist, 'android/src'))
await rewriteEmittedMobileDeclarations(resolve(dist, 'tvos/src'))
await rm(resolve(dist, 'typescript'), { recursive: true, force: true })

await cp(resolve(root, '../ios/templates'), resolve(dist, 'ios/templates'), { recursive: true, filter: excludeDsStore })
await cp(resolve(root, '../android/templates'), resolve(dist, 'android/templates'), { recursive: true, filter: excludeDsStore })
await Bun.$`bun ${resolve(root, 'scripts/tsc.ts')} ${resolve(root, '../macos/src/index.ts')} --declaration --emitDeclarationOnly --module esnext --target esnext --moduleResolution bundler --types bun --skipLibCheck --ignoreConfig --outDir ${resolve(dist, 'macos/src')}`
await cp(resolve(root, '../macos/templates'), resolve(dist, 'macos/templates'), { recursive: true, filter: excludeDsStore })
await cp(resolve(root, '../tvos/templates'), resolve(dist, 'tvos/templates'), { recursive: true, filter: excludeDsStore })
await cp(resolve(root, '../zig/src/native_layout.zig'), resolve(dist, 'macos/templates/native_layout.zig'))
for (const shared of ['CraftNativeMutation.swift', 'CraftVectorTiles.swift', 'CraftVectorMap.swift'])
  await cp(resolve(root, '../ios/templates', shared), resolve(dist, 'macos/templates', shared))

// Runtime data assets used by packaging, scaffolding, and mobile testing.
await cp(resolve(root, 'assets'), resolve(dist, 'assets'), { recursive: true, filter: excludeDsStore })
await cp(resolve(root, '../../templates/projects'), resolve(dist, 'templates/projects'), { recursive: true, filter: excludeDsStore })
await cp(resolve(root, 'fixtures/media-cache'), resolve(dist, 'testing/media-cache'), { recursive: true, filter: excludeDsStore })

// Bun/Node ESM entrypoints with code splitting so shared modules are emitted once.
await build(
  ['src/index.ts', 'src/package.ts', 'src/updater/index.ts', 'src/security/index.ts', 'src/mobile-testing.ts'],
  'dist',
  { target: 'bun', splitting: true, rootDir: 'src' },
)

// Browser-safe ESM entrypoints with code splitting (zero static node:* imports).
await build(
  [
    'src/mobile.ts',
    'src/browser.ts',
    'src/client.ts',
    'src/bridge/core.ts',
    'src/security/browser.ts',
    'src/api/runtime.ts',
    'src/api/clipboard.ts',
    'src/api/dialog.ts',
    'src/api/tray.ts',
    'src/api/window.ts',
    'src/api/db.ts',
    'src/api/fs.ts',
    'src/api/notifications.ts',
    'src/api/http.ts',
    'src/api/crypto.ts',
    'src/api/viewport.ts',
    'src/api/store.ts',
  ],
  'dist',
  { target: 'browser', splitting: true, rootDir: 'src', external: ['node:*'] },
)

await Bun.$`bun build ${resolve(root, 'src/index.ts')} --outfile ${resolve(dist, 'index.cjs')} --format cjs --target node --minify`
await Bun.$`bun build ${resolve(root, 'bin/cli.ts')} --outfile ${resolve(dist, 'cli.js')} --format esm --target bun --minify`
await Bun.$`chmod +x ${resolve(dist, 'cli.js')}`
