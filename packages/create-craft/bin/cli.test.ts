import { afterAll, describe, expect, it } from 'bun:test'
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'

const cliPath = resolve(import.meta.dir, 'cli.ts')
const tempDirs: string[] = []

function makeTempDir(): string {
  const dir = mkdtempSync(join(tmpdir(), 'create-craft-test-'))
  tempDirs.push(dir)
  return dir
}

function runCli(args: string[], cwd: string): { exitCode: number; stdout: string; stderr: string } {
  const result = Bun.spawnSync([process.execPath, cliPath, ...args], {
    cwd,
    stdout: 'pipe',
    stderr: 'pipe',
  })
  return {
    exitCode: result.exitCode,
    stdout: result.stdout.toString(),
    stderr: result.stderr.toString(),
  }
}

afterAll(() => {
  for (const dir of tempDirs) {
    rmSync(dir, { recursive: true, force: true })
  }
})

describe('create-craft CLI', () => {
  it('lists all supported starter templates', () => {
    const dir = makeTempDir()
    const res = runCli(['list'], dir)
    expect(res.exitCode).toBe(0)
    expect(res.stdout).toContain('minimal')
    expect(res.stdout).toContain('full-featured')
    expect(res.stdout).toContain('todo-app')
  })

  it('rejects invalid project names without creating files', () => {
    const dir = makeTempDir()
    for (const invalid of ['BadName', '.hidden', '../escape', 'a b', 'foo;rm']) {
      const res = runCli([invalid, '--skip-install'], dir)
      expect(res.exitCode).not.toBe(0)
      expect(`${res.stdout}\n${res.stderr}`).toContain('Invalid project name')
      expect(existsSync(join(dir, invalid))).toBe(false)
    }
    const tooLong = 'a'.repeat(215)
    const longRes = runCli([tooLong, '--skip-install'], dir)
    expect(longRes.exitCode).not.toBe(0)
    expect(`${longRes.stdout}\n${longRes.stderr}`).toContain('214 characters or fewer')
    expect(existsSync(join(dir, tooLong))).toBe(false)
  })

  it('rejects unknown templates without leaving stray directories', () => {
    const dir = makeTempDir()
    const res = runCli(['sample-app', '--template', 'nonexistent', '--skip-install'], dir)
    expect(res.exitCode).not.toBe(0)
    expect(`${res.stdout}\n${res.stderr}`).toContain('Unknown template "nonexistent"')
    expect(existsSync(join(dir, 'sample-app'))).toBe(false)
  })

  it('scaffolds minimal, full-featured, and todo-app templates with strict CSP and least-privilege config', () => {
    for (const template of ['minimal', 'full-featured', 'todo-app'] as const) {
      const dir = makeTempDir()
      const projectName = `demo-${template}`
      const res = runCli([projectName, '--template', template, '--skip-install'], dir)
      expect(res.exitCode, res.stderr).toBe(0)

      const projectDir = join(dir, projectName)
      expect(existsSync(join(projectDir, 'package.json'))).toBe(true)
      expect(existsSync(join(projectDir, 'tsconfig.json'))).toBe(true)
      expect(existsSync(join(projectDir, 'craft.config.ts'))).toBe(true)
      expect(existsSync(join(projectDir, 'index.html'))).toBe(true)
      expect(existsSync(join(projectDir, 'src/index.ts'))).toBe(true)

      const pkg = JSON.parse(readFileSync(join(projectDir, 'package.json'), 'utf8'))
      expect(pkg.name).toBe(projectName)
      expect(pkg.dependencies['craft-native']).toMatch(/^\^\d+\.\d+\.\d+/)

      const configSrc = readFileSync(join(projectDir, 'craft.config.ts'), 'utf8')
      expect(configSrc).toContain('devTools: false')
      expect(configSrc).toContain('capabilities: {}')

      const html = readFileSync(join(projectDir, 'index.html'), 'utf8')
      expect(html).toContain(`default-src 'self'`)
      expect(html).toContain(`object-src 'none'`)
    }
  })
})
