import { afterAll, expect, test } from 'bun:test'
import { rmSync, writeFileSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { verifyMacosRelease } from './verify-macos-release'
import { createTempDir, removeAllTempDirs } from '../packages/typescript/src/temp-dir'

// Every scratch directory this file made goes when the file is done (#357).
afterAll(removeAllTempDirs)

test.skipIf(process.platform !== 'darwin')('profile removal waits for clearing and wrapper release before completing', () => {
  const temp = createTempDir('craft-profile-removal-')
  try {
    for (const publicOnly of [false, true]) {
      const binary = join(temp, publicOnly ? 'public' : 'ordinary')
      const compiled = Bun.spawnSync(['xcrun', 'clang', '-fobjc-arc', '-fblocks', '-framework', 'WebKit', '-framework', 'Foundation',
        ...(publicOnly ? ['-DCRAFT_PUBLIC_APIS_ONLY=1'] : []), resolve(import.meta.dir, '../packages/zig/test/fixtures/webkit_store_removal.m'), '-o', binary], { stdout: 'pipe', stderr: 'pipe' })
      expect({ code: compiled.exitCode, error: compiled.stderr.toString() }).toEqual({ code: 0, error: '' })
      const result = Bun.spawnSync([binary], { stdout: 'pipe', stderr: 'pipe', timeout: 15000 })
      expect({ code: result.exitCode, error: result.stderr.toString() }).toEqual({ code: 0, error: '' })
      expect(result.stdout.toString()).toContain('profile removal ownership and completion checks passed')
    }
  }
  finally { rmSync(temp, { recursive: true, force: true }) }
}, 35_000)

test.skipIf(process.platform !== 'darwin')('distribution entitlements allow a standalone signed CLI to start', () => {
  const temp = createTempDir('craft-cli-signing-')
  const run = (args: string[]): string => {
    const result = Bun.spawnSync(args, { cwd: temp, stdout: 'pipe', stderr: 'pipe' })
    expect({ exitCode: result.exitCode, signal: result.signalCode, stderr: result.stderr.toString() })
      .toMatchObject({ exitCode: 0 })
    return result.stdout.toString()
  }
  try {
    writeFileSync(join(temp, 'main.c'), '#include <stdio.h>\nint main(void) { puts("craft version 7.8.9"); return 0; }\n')
    const binary = join(temp, 'craft')
    run(['xcrun', 'clang', 'main.c', '-o', binary])
    run(['codesign', '--force', '--sign', '-', '--options', 'runtime', '--entitlements', resolve(import.meta.dir, 'entitlements-distribution.plist'), binary])
    run(['codesign', '--verify', '--deep', '--strict', binary])
    expect(run([binary, '--version']).trim()).toBe('craft version 7.8.9')
    expect(() => verifyMacosRelease(binary, '7.8.9')).not.toThrow()
    expect(() => verifyMacosRelease(binary, '7.8.10')).toThrow('Expected craft version 7.8.10')
  }
  finally {
    rmSync(temp, { recursive: true, force: true })
  }
}, 30_000)
