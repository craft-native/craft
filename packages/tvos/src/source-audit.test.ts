import { describe, expect, test } from 'bun:test'
import { resolve } from 'node:path'
import { auditTvosTemplates } from './source-audit'

describe('Craft tvOS template source audit', () => {
  test('contains zero forbidden WebKit or iOS-only symbols', () => {
    const templatesDir = resolve(import.meta.dir, '../templates')
    expect(auditTvosTemplates(templatesDir)).toEqual([])
  })
})
