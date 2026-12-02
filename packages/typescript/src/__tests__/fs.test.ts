/**
 * File System API Tests
 *
 * Focused on `validatePath` traversal protection. Actual file I/O is left to
 * integration tests.
 */

import { afterEach, describe, expect, it } from 'bun:test'
import { copy, fs, move, validatePath } from '../api/fs'

const g = globalThis as Record<string, any>
const origWindow = g.window

afterEach(() => {
  if (origWindow === undefined) delete g.window
  else g.window = origWindow
})

describe('fs.validatePath', () => {
  it('accepts ordinary absolute and relative paths', () => {
    expect(() => validatePath('/tmp/foo')).not.toThrow()
    expect(() => validatePath('foo/bar')).not.toThrow()
    expect(() => validatePath('./foo')).not.toThrow()
  })

  it('rejects empty / non-string input', () => {
    expect(() => validatePath('')).toThrow(/non-empty/)
    // @ts-expect-error - intentional bad input
    expect(() => validatePath(undefined)).toThrow()
  })

  it('rejects null bytes', () => {
    expect(() => validatePath('foo\0bar')).toThrow(/null byte/)
  })

  it('rejects raw .. segments anywhere in the path', () => {
    expect(() => validatePath('../etc/passwd')).toThrow(/traversal/)
    expect(() => validatePath('foo/../bar')).toThrow(/traversal/)
    expect(() => validatePath('foo/..')).toThrow(/traversal/)
    expect(() => validatePath('..')).toThrow(/traversal/)
  })

  it('rejects backslash-separated traversal on Windows-style paths', () => {
    expect(() => validatePath('foo\\..\\bar')).toThrow(/traversal/)
  })

  it('rejects URL-encoded traversal', () => {
    expect(() => validatePath('%2e%2e/etc/passwd')).toThrow(/traversal/)
    expect(() => validatePath('foo/%2e%2e/bar')).toThrow(/traversal/)
  })

  it('allows legitimate literal % filenames while rejecting encoded traversal', () => {
    expect(() => validatePath('100% done.txt')).not.toThrow()
    expect(() => validatePath('foo/%ZZ/bar')).not.toThrow()
    expect(() => validatePath('foo/%252e%252e/bar')).toThrow(/traversal/)
    expect(() => validatePath('foo/%00/bar')).toThrow(/null byte/)
  })

  it('does not flag legitimate names that merely contain ".."', () => {
    expect(() => validatePath('a..b/file')).not.toThrow()
    expect(() => validatePath('..hidden')).not.toThrow()
  })

  it('enforces root containment when a root is supplied', () => {
    const root = '/var/app'
    expect(() => validatePath('/var/app/foo', root)).not.toThrow()
    expect(() => validatePath('/etc/passwd', root)).toThrow(/escapes root/)
  })
})

describe('fs wire contract', () => {
  it('unwraps { exists: false } without treating non-null objects as truthy', async () => {
    g.window = {
      craft: {
        invoke: async () => ({ exists: false }),
      },
    }
    expect(await fs.exists('/does/not/exist')).toBe(false)
  })

  it('sends { path, data } for writeFile and { from, to } for copy and move', async () => {
    const calls: Array<{ method: string; params: any }> = []
    g.window = {
      craft: {
        invoke: async (method: string, params: any) => {
          calls.push({ method, params })
          return undefined
        },
      },
    }
    await fs.writeFile('/tmp/a', 'payload')
    await copy('/tmp/a', '/tmp/b')
    await move('/tmp/b', '/tmp/c')
    expect(calls).toEqual([
      { method: 'fs.writeFile', params: { path: '/tmp/a', data: 'payload' } },
      { method: 'fs.copy', params: { from: '/tmp/a', to: '/tmp/b' } },
      { method: 'fs.move', params: { from: '/tmp/b', to: '/tmp/c' } },
    ])
  })
})
