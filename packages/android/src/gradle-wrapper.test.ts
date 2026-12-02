import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { describe, expect, test } from 'bun:test'
import { init } from './index'

// Exercise the public builder in a separate process: a missing Gradle must not
// depend on the developer's PATH, or change PATH for another package test.
describe.skipIf(process.platform === 'win32')('Gradle wrapper diagnostics', () => {
  const wrapper = '#!/bin/sh\nprintf "%s\\n" "$1" > build-invocation.txt\n'
  async function fixture(options: { gradle?: string, existingWrapper?: boolean, compile?: boolean, release?: boolean, bundle?: boolean }) {
    const root = mkdtempSync(join(tmpdir(), 'craft-gradle-'))
    // Quoting must survive both the executable and project directory paths.
    const bin = join(root, "tools with spaces '$;()")
    const output = join(root, "app with spaces '$;()")
    try {
      mkdirSync(bin)
      await init({ name: 'Gradle Diagnostics', output, runtimeDir: null })
      if (options.gradle !== undefined) {
        writeFileSync(join(bin, 'gradle'), options.gradle)
        chmodSync(join(bin, 'gradle'), 0o755)
      }
      if (options.existingWrapper) {
        writeFileSync(join(output, 'gradlew'), wrapper)
        chmodSync(join(output, 'gradlew'), 0o755)
      }
      const runner = join(root, 'build.ts')
      writeFileSync(runner, `
import { build } from ${JSON.stringify(new URL('./index.ts', import.meta.url).href)}
import { $ } from 'bun'
try {
  await build(${JSON.stringify({ output, compile: options.compile, release: options.release, bundle: options.bundle, runtimeDir: null })})
  console.log('BUILD_RESULT:' + JSON.stringify({ ok: true }))
} catch (error) {
  console.log('BUILD_RESULT:' + JSON.stringify({ ok: false, message: error.message,
    shellCause: error.cause instanceof $.ShellError, exitCode: error.cause?.exitCode,
    stdout: error.cause?.stdout?.toString(), stderr: error.cause?.stderr?.toString() }))
  process.exitCode = 1
}
`)
      const child = Bun.spawn([process.execPath, runner], {
        env: { ...process.env, PATH: bin }, stdout: 'pipe', stderr: 'pipe',
      })
      const [code, stdout, stderr] = await Promise.all([child.exited, new Response(child.stdout).text(), new Response(child.stderr).text()])
      const line = stdout.split('\n').find(line => line.startsWith('BUILD_RESULT:'))
      expect({ result: Boolean(line), stderr }).toEqual({ result: true, stderr: '' })
      return {
        code, result: JSON.parse(line!.slice('BUILD_RESULT:'.length)),
        wrapperCommand: existsSync(join(output, 'wrapper-invocation.txt')) ? readFileSync(join(output, 'wrapper-invocation.txt'), 'utf8') : null,
        buildCommand: existsSync(join(output, 'build-invocation.txt')) ? readFileSync(join(output, 'build-invocation.txt'), 'utf8') : null,
        output,
      }
    }
    finally { rmSync(root, { recursive: true, force: true }) }
  }

  test('gives installation guidance when no Gradle executable is on PATH', async () => {
    const { code, result, buildCommand } = await fixture({})
    expect(code).toBe(1)
    expect(result.message).toContain('Gradle is unavailable. Install Android Studio or Gradle')
    expect(buildCommand).toBeNull()
  })

  for (const exitCode of [1, 127]) {
    test(`preserves started Gradle's stdout, stderr, command and exit code ${exitCode}`, async () => {
      const stdout = 'Welcome to Gradle 9.9.2!\nEvaluating settings.gradle.kts\n'
      const stderr = 'Plugin [id: org.jetbrains.kotlin.android, version: 2.2.10] was not found\nSearched in: Gradle Central Plugin Repository\n'
      const gradle = `#!/bin/sh
printf '%s\\n' "$1" > wrapper-invocation.txt
printf '%s' '${stdout}'
printf '%s' '${stderr}' >&2
exit ${exitCode}
`
      const actual = await fixture({ gradle })
      expect(actual.code).toBe(1)
      expect(actual.wrapperCommand).toBe('wrapper\n')
      expect(actual.result.message).toContain('gradle wrapper')
      expect(actual.result.message).toContain(`exit code ${exitCode}`)
      expect(actual.result.message).toContain(actual.output)
      expect(actual.result.message).toContain(stdout)
      expect(actual.result.message).toContain(stderr)
      expect(actual.result.message).not.toContain('Gradle is unavailable')
      expect(actual.result).toMatchObject({ shellCause: true, exitCode, stdout, stderr })
      expect(actual.buildCommand).toBeNull()
    })
  }

  test('generates the wrapper then builds using paths with shell metacharacters', async () => {
    const gradle = `#!/bin/sh
printf '%s\\n' "$1" > wrapper-invocation.txt
printf '%s' '${wrapper}' > gradlew
/bin/chmod +x gradlew
`
    const { code, result, wrapperCommand, buildCommand } = await fixture({ gradle })
    expect(code).toBe(0)
    expect(result.ok).toBe(true)
    expect(wrapperCommand).toBe('wrapper\n')
    expect(buildCommand).toBe('assembleDebug\n')
  })

  test('uses an existing wrapper without requiring a system Gradle installation', async () => {
    const { code, result, wrapperCommand, buildCommand } = await fixture({ existingWrapper: true, release: true, bundle: true })
    expect(code).toBe(0)
    expect(result.ok).toBe(true)
    expect(wrapperCommand).toBeNull()
    expect(buildCommand).toBe('bundleRelease\n')
  })

  test('does not look for Gradle when compilation is disabled', async () => {
    const { code, result, wrapperCommand, buildCommand } = await fixture({ compile: false })
    expect(code).toBe(0)
    expect(result.ok).toBe(true)
    expect(wrapperCommand).toBeNull()
    expect(buildCommand).toBeNull()
  })
})
