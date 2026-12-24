import { expect, test } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const templates = join(import.meta.dir, '../templates')

test('the native hosts never ask Foundation whether a number is a boolean', () => {
  const sources = [join(templates, 'CraftMacRenderer.swift'), join(templates, 'CraftMacMap.swift'), join(import.meta.dir, '../../ios/templates/CraftNativeScreen.swift')]
  for (const source of sources) expect(readFileSync(source, 'utf8')).not.toMatch(/as\? NSNumber, !\([^)]* is Bool\)/)
})
