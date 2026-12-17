import { expect, test } from 'bun:test'
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { createTempDir, removeTempDir } from '../../typescript/src/temp-dir'
import { installSdkPackages, type SdkInstallAttempt } from './sdk-install'

const image = 'system-images;android-34;default;x86_64'
const truncated = 'Installing system images.\njava.io.IOException: Error reading Zip content from a SeekableByteChannel\n'

function scripted(...attempts: SdkInstallAttempt[]) {
  const calls: string[][] = []
  return { calls, runner: async (packages: string[]) => { calls.push(packages); return attempts[calls.length - 1] ?? { code: 99, output: 'called too often' } } }
}

test('an install that succeeds runs once (#451)', async () => {
  const { calls, runner } = scripted({ code: 0, output: '' })
  expect(await installSdkPackages([image], runner, () => {})).toBe(1)
  expect(calls).toEqual([[image]])
})

test('a download that arrives truncated is retried once, with a warning naming #451', async () => {
  const { calls, runner } = scripted({ code: 1, output: truncated }, { code: 0, output: '' })
  const lines: string[] = []
  expect(await installSdkPackages(['emulator', image], runner, line => lines.push(line))).toBe(2)
  expect(calls).toEqual([['emulator', image], ['emulator', image]])
  expect(lines).toHaveLength(1)
  expect(lines[0]).toStartWith('::warning title=Android SDK download arrived truncated (#451)::')
  expect(lines[0]).toContain('Error reading Zip content')
})

test('a second unreadable download fails, and only one retry is made', async () => {
  const { calls, runner } = scripted({ code: 1, output: truncated }, { code: 1, output: truncated })
  await expect(installSdkPackages([image], runner, () => {})).rejects.toThrow('sdkmanager failed again with exit 1')
  expect(calls).toHaveLength(2)
})

test('any other failure is not retried', async () => {
  const { calls, runner } = scripted({ code: 1, output: "Error: Failed to find package 'system-images;android-34;default;x86_64'" })
  await expect(installSdkPackages([image], runner, () => {})).rejects.toThrow('Failed to find package')
  expect(calls).toHaveLength(1)
})

test('Mobile E2E installs the emulator and its image this way before the emulator action runs', () => {
  const workflow = readFileSync(join(import.meta.dir, '../../../.github/workflows/mobile-e2e.yml'), 'utf8')
  const install = workflow.indexOf(`bun packages/android/scripts/sdk-install.ts emulator '${image}'`)
  const action = workflow.indexOf('uses: reactivecircus/android-emulator-runner@v2')
  expect(install).toBeGreaterThan(-1)
  expect(install).toBeLessThan(action)
  // The action must ask for the same image, or it would download its own.
  const settings = workflow.slice(action, action + 400)
  expect(settings).toContain('api-level: 34')
  expect(settings).toContain('arch: x86_64')
  expect(settings).not.toContain('target:')

  const installBlock = workflow.slice(Math.max(0, install - 250), install + 120)
  expect(installBlock).toContain('CRAFT_ANDROID_SDK_ARTIFACTS: artifacts/mobile-e2e/android-emulator/diagnostics')

  const script = readFileSync(join(import.meta.dir, 'sdk-install.ts'), 'utf8')
  expect(script).toContain("'--verbose'")
  expect(script).toContain('SDKMAN_DEBUG_CACHE')
})

test('sdk-install retains selected package, download URL, and .downloadIntermediates identity on retry and failure (#451)', async () => {
  const dir = createTempDir('craft-sdk-install-artifacts-')
  const previousSummary = process.env.GITHUB_STEP_SUMMARY
  try {
    const sdkRoot = join(dir, 'sdk')
    const artifactsDirectory = join(dir, 'artifacts')
    const summaryPath = join(dir, 'summary.md')
    mkdirSync(join(sdkRoot, '.downloadIntermediates'), { recursive: true })
    writeFileSync(join(sdkRoot, '.downloadIntermediates', 'x86_64-34_r14.zip'), Buffer.from([0x50, 0x4B, 0x03, 0x04, 0x01]))
    process.env.GITHUB_STEP_SUMMARY = summaryPath

    const verboseTruncated = [
      'Info: Preparing "Install Intel x86_64 Atom System Image v.14".',
      'https://dl.google.com/android/repository/sys-img/android/x86_64-34_r14.zip : Direct download',
      'java.io.IOException: Error reading Zip content from a SeekableByteChannel',
    ].join('\n')
    const lines: string[] = []
    const { runner } = scripted({ code: 1, output: verboseTruncated }, { code: 1, output: verboseTruncated })

    await expect(installSdkPackages(['emulator', image], runner, line => lines.push(line), { sdkRoot, artifactsDirectory })).rejects.toThrow('sdkmanager failed again with exit 1')

    expect(lines[0]).toContain('Install Intel x86_64 Atom System Image v.14')
    expect(lines[0]).toContain('https://dl.google.com/android/repository/sys-img/android/x86_64-34_r14.zip')
    const summary = readFileSync(summaryPath, 'utf8')
    expect(summary).toContain('Install Intel x86_64 Atom System Image v.14')
    expect(summary).toContain('https://dl.google.com/android/repository/sys-img/android/x86_64-34_r14.zip')

    const retry = JSON.parse(readFileSync(join(artifactsDirectory, 'android-sdk-download-retry.json'), 'utf8')) as {
      selectedPackages: string[]
      downloadUrls: string[]
      staged: { path: string, looksLike: string }[]
    }
    expect(retry.selectedPackages).toEqual(['Install Intel x86_64 Atom System Image v.14'])
    expect(retry.downloadUrls).toEqual(['https://dl.google.com/android/repository/sys-img/android/x86_64-34_r14.zip'])
    expect(retry.staged[0]!.path).toBe(join('.downloadIntermediates', 'x86_64-34_r14.zip'))
    expect(retry.staged[0]!.looksLike).toBe('zip')

    const provisioning = JSON.parse(readFileSync(join(artifactsDirectory, 'android-sdk-provisioning.json'), 'utf8')) as {
      attempts: { attempt: number, downloadUrls: string[] }[]
      stagedAtFailure: { path: string }[]
    }
    expect(provisioning.attempts.map(entry => entry.attempt)).toEqual([1, 2])
    expect(provisioning.stagedAtFailure).toHaveLength(1)
  }
  finally {
    if (previousSummary === undefined) delete process.env.GITHUB_STEP_SUMMARY
    else process.env.GITHUB_STEP_SUMMARY = previousSummary
    removeTempDir(dir)
  }
})
