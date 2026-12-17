import { cp, mkdtemp, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'

const dist = resolve(import.meta.dir, 'dist')
await rm(dist, { recursive: true, force: true })
const result = await Bun.build({
  entrypoints: ['src/index.ts', 'src/cli.ts'],
  outdir: dist,
  target: 'bun',
  format: 'esm',
})
if (!result.success)
  throw new AggregateError(result.logs, 'Could not build the tvOS package')

// The builder imports the macOS toolchain internally. Only the tvOS
// declarations belong next to the bundled public entrypoint.
const declarations = await mkdtemp(join(tmpdir(), 'craft-tvos-types-'))
try {
  await Bun.$`bun ../typescript/scripts/tsc.ts src/index.ts src/assets.d.ts --declaration --emitDeclarationOnly --module esnext --target esnext --moduleResolution bundler --types bun --skipLibCheck --ignoreConfig --rootDir .. --outDir ${declarations}`
  await cp(join(declarations, 'tvos/src'), dist, { recursive: true })
}
finally {
  await rm(declarations, { recursive: true, force: true })
}
