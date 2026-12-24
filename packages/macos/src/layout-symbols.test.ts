import { expect, test } from 'bun:test'
import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'

const templates = join(import.meta.dir, '../templates')

test('the host keeps every layout function the renderer looks up by name', () => {
  const looked = readdirSync(templates).filter(file => file.endsWith('.swift')).flatMap(file =>
    [...readFileSync(join(templates, file), 'utf8').matchAll(/dlsym\([^\n]*?"(craft_native_\w+)"\)/g)].map(match => match[1]!))
  const kept = [...readFileSync(join(import.meta.dir, 'index.ts'), 'utf8').matchAll(/'-u', '-Xlinker', '_(craft_native_\w+)'/g)].map(match => match[1]!)
  expect(looked).toContain('craft_native_grid_v2')
  expect(looked.filter(name => !kept.includes(name))).toEqual([])
})

test('the native hosts never ask Foundation whether a number is a boolean', () => {
  const sources = [join(templates, 'CraftMacRenderer.swift'), join(templates, 'CraftMacMap.swift'), join(import.meta.dir, '../../ios/templates/CraftVectorTiles.swift'), join(import.meta.dir, '../../ios/templates/CraftVectorMap.swift'), join(import.meta.dir, '../../ios/templates/CraftNativeScreen.swift')]
  for (const source of sources) expect(readFileSync(source, 'utf8')).not.toMatch(/as\? NSNumber, !\([^)]* is Bool\)/)
})
