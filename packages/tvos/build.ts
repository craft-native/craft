import { mkdirSync } from 'node:fs'

mkdirSync('dist', { recursive: true })

await Bun.build({
  entrypoints: ['src/index.ts', 'src/cli.ts'],
  outdir: 'dist',
  target: 'bun',
  format: 'esm',
})
